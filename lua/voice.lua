-- Voice prompting: Alt+Enter toggles mic recording, transcribes locally with
-- whisper.cpp (whisper-cli), and delivers the text without leaving Neovim:
--   terminal mode   -> sent to the terminal job's input (e.g. opencode prompt)
--   normal / insert -> pasted at the cursor
local M = {}

local cfg = {
  key = "<M-CR>", -- Alt+Enter (right Alt + Enter, one-handed)
  key_label = "Alt+Enter",
  whisper = vim.fs.joinpath(vim.env.HOME, ".local/bin/whisper-cli"),
  model = vim.fs.joinpath(vim.env.HOME, ".local/share/whisper/ggml-base.en.bin"),
  max_seconds = 180, -- auto-stop and transcribe after 3 minutes
  threads = 4,
}

local st = { rec = nil, busy = false }

local ui = { timer = nil, win = nil, buf = nil, start_ns = nil }

local function notify(msg, level)
  vim.notify("voice: " .. msg, level or vim.log.levels.INFO)
end

local function pcm_path()
  return vim.fs.joinpath(vim.fn.stdpath("cache"), "voice-prompt.pcm")
end

local function wav_path()
  return vim.fs.joinpath(vim.fn.stdpath("cache"), "voice-prompt.wav")
end

-- arecord writes raw s16le PCM; whisper-cli needs a RIFF/WAVE container.
local function wrap_wav(pcm, wav)
  local f = assert(io.open(pcm, "rb"))
  local data = f:read("*a") or ""
  f:close()
  local n = #data
  if n < 3200 then -- less than 0.1 s of audio
    return false
  end
  local function u16(v)
    return string.char(v % 256, math.floor(v / 256) % 256)
  end
  local function u32(v)
    return string.char(
      v % 256,
      math.floor(v / 256) % 256,
      math.floor(v / 65536) % 256,
      math.floor(v / 16777216) % 256
    )
  end
  local out = assert(io.open(wav, "wb"))
  out:write(
    "RIFF", u32(36 + n), "WAVE",
    "fmt ", u32(16), u16(1), u16(1), u32(16000), u32(32000), u16(2), u16(16),
    "data", u32(n), data
  )
  out:close()
  return true
end

-- Drop whisper's non-speech annotations for silence/noise, e.g.
-- [BLANK_AUDIO], (dramatic music), and flatten to a single line so a
-- stray newline cannot submit a terminal prompt.
local function clean(text)
  local parts = {}
  for line in (text or ""):gmatch("[^\r\n]+") do
    line = line:gsub("%b[]", ""):gsub("%b()", ""):gsub("%s+", " ")
    line = line:gsub("^%s+", ""):gsub("%s+$", "")
    if line ~= "" then
      parts[#parts + 1] = line
    end
  end
  return table.concat(parts, " ")
end

local function clear_cmdline()
  -- Reset the message line so "transcribing…" does not linger after completion.
  pcall(vim.api.nvim_echo, { { "" } }, false, {})
end

local function clear_cmdline_later(ms)
  vim.defer_fn(clear_cmdline, ms or 0)
end

local function deliver(target, text)
  if target.kind == "term" then
    local ok, info = pcall(vim.api.nvim_get_chan_info, target.chan)
    if ok and info and next(info) ~= nil then
      vim.api.nvim_chan_send(target.chan, text)
      return true
    end
    notify("terminal is gone; transcript dropped", vim.log.levels.WARN)
    return false
  end
  vim.api.nvim_paste(text, true, -1)
  return true
end

local function transcribe(rec)
  local wav = wav_path()
  if not wrap_wav(rec.pcm, wav) then
    st.busy = false
    notify("no audio captured", vim.log.levels.WARN)
    clear_cmdline_later(3000)
    return
  end
  vim.system({
    cfg.whisper,
    "-m", cfg.model,
    "-f", wav,
    "-nt", "-np",
    "-t", tostring(cfg.threads),
  }, { text = true }, function(obj)
    vim.schedule(function()
      st.busy = false
      os.remove(rec.pcm)
      os.remove(wav)
      if obj.code ~= 0 then
        notify("whisper failed: " .. vim.trim(obj.stderr or "unknown error"), vim.log.levels.ERROR)
        clear_cmdline_later(5000)
        return
      end
      local text = clean(obj.stdout)
      if text == "" then
        notify("no speech detected")
        clear_cmdline_later(3000)
        return
      end
      if deliver(rec.target, text) then
        clear_cmdline()
      else
        clear_cmdline_later(3000)
      end
    end)
  end)
end

local function fmt_time(sec)
  return string.format("%02d:%02d", math.floor(sec / 60), math.floor(sec % 60))
end

local function timer_text()
  local elapsed = (vim.uv.hrtime() - ui.start_ns) / 1e9
  return string.format(" REC %s / %s ", fmt_time(elapsed), fmt_time(cfg.max_seconds))
end

local function close_timer()
  if ui.timer then
    ui.timer:stop()
    ui.timer:close()
    ui.timer = nil
  end
  if ui.win and vim.api.nvim_win_is_valid(ui.win) then
    pcall(vim.api.nvim_win_close, ui.win, true)
  end
  ui.win = nil
  ui.buf = nil
end

local function render_timer()
  if not (ui.win and ui.buf and vim.api.nvim_win_is_valid(ui.win) and vim.api.nvim_buf_is_valid(ui.buf)) then
    return
  end
  local text = timer_text()
  vim.api.nvim_buf_set_lines(ui.buf, 0, -1, false, { text })
  pcall(vim.api.nvim_win_set_config, ui.win, {
    relative = "editor",
    anchor = "SE",
    row = vim.o.lines - 2,
    col = vim.o.columns - 1,
    width = vim.fn.strdisplaywidth(text),
    height = 1,
  })
end

local function start_timer()
  close_timer()
  ui.start_ns = vim.uv.hrtime()
  vim.api.nvim_set_hl(0, "VoiceRec", { fg = "#ff5f5f", bold = true })
  local buf = vim.api.nvim_create_buf(false, true)
  local text = timer_text()
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { text })
  local ok, win = pcall(vim.api.nvim_open_win, buf, false, {
    relative = "editor",
    anchor = "SE",
    row = vim.o.lines - 2,
    col = vim.o.columns - 1,
    width = vim.fn.strdisplaywidth(text),
    height = 1,
    style = "minimal",
    focusable = false,
    noautocmd = true,
    zindex = 60,
  })
  if not ok or not win then
    return
  end
  pcall(function()
    vim.wo[win].winhl = "Normal:VoiceRec"
  end)
  ui.buf, ui.win = buf, win
  local timer = vim.uv.new_timer()
  ui.timer = timer
  timer:start(0, 250, vim.schedule_wrap(function()
    if ui.timer ~= timer then
      return
    end
    render_timer()
  end))
end

local function stop()
  local rec = st.rec
  if not rec or rec.stopping then
    return
  end
  rec.stopping = true
  close_timer()
  notify("transcribing…")
  rec.proc:kill("sigterm")
end

local function start(target)
  if vim.fn.executable(cfg.whisper) == 0 then
    notify("whisper-cli not found at " .. cfg.whisper, vim.log.levels.WARN)
    return
  end
  if vim.fn.filereadable(cfg.model) == 0 then
    notify("model not found at " .. cfg.model, vim.log.levels.WARN)
    return
  end
  vim.fn.mkdir(vim.fn.stdpath("cache"), "p")
  local pcm = pcm_path()
  os.remove(pcm)
  local proc
  proc = vim.system({
    "arecord", "-q", "-t", "raw", "-f", "S16_LE", "-r", "16000", "-c", "1",
    "-d", tostring(cfg.max_seconds), pcm,
  }, {}, function()
    vim.schedule(function()
      if not (st.rec and st.rec.proc == proc) then
        return
      end
      local rec = st.rec
      st.rec = nil
      close_timer()
      transcribe(rec)
    end)
  end)
  if not proc or not proc.pid then
    notify("could not start arecord", vim.log.levels.ERROR)
    return
  end
  st.rec = { proc = proc, pcm = pcm, target = target }
  st.busy = true
  start_timer()
  notify("recording… press " .. cfg.key_label .. " to stop (max " .. math.floor(cfg.max_seconds / 60) .. " min)")
end

function M.toggle(target)
  if st.rec then
    stop()
    return
  end
  if st.busy then
    notify("still transcribing…")
    return
  end
  start(target)
end

local function on_key()
  if st.rec then
    stop()
    return
  end
  local mode = vim.api.nvim_get_mode().mode
  if mode == "t" then
    M.toggle({ kind = "term", chan = vim.bo.channel })
  else
    M.toggle({ kind = "buffer" })
  end
end

vim.keymap.set({ "n", "i", "t" }, cfg.key, on_key, { desc = "Voice: toggle recording (whisper)" })

M._clean = clean
return M
