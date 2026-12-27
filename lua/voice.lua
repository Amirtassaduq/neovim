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
  transcribe_timeout_ms = 300000,
}

local st = { rec = nil, busy = false, job = nil }

local ui = { timer = nil, win = nil, buf = nil, start_ns = nil }

local notify_gen = 0

local function clean_message(msg)
  msg = tostring(msg or ""):gsub("[%z\1-\31\127]", " ")
  msg = vim.trim(msg:gsub("%s+", " "))
  if vim.fn.strchars(msg) > 160 then
    msg = vim.fn.strcharpart(msg, 0, 157) .. "..."
  end
  return msg
end

local function notify(msg, level)
  notify_gen = notify_gen + 1
  local text = "voice: " .. clean_message(msg)
  -- _truncate keeps long/error notifications from triggering Neovim's
  -- "Press ENTER" hit-enter prompt, especially while in Terminal mode.
  local ok = pcall(vim.notify, text, level or vim.log.levels.INFO, { _truncate = true })
  if not ok then
    pcall(vim.api.nvim_echo, { { text } }, false, {})
  end
  return notify_gen
end

local function pcm_path()
  return vim.fs.joinpath(vim.fn.stdpath("cache"), "voice-prompt.pcm")
end

local function wav_path()
  return vim.fs.joinpath(vim.fn.stdpath("cache"), "voice-prompt.wav")
end

-- arecord writes raw s16le PCM; whisper-cli needs a RIFF/WAVE container.
-- Never throws: missing/empty recordings are normal error paths.
local function wrap_wav(pcm, wav)
  local f, ferr = io.open(pcm, "rb")
  if not f then
    return false, "no audio captured" .. (ferr and (" (" .. tostring(ferr) .. ")") or "")
  end
  local data, rerr = f:read("*a")
  f:close()
  if not data then
    return false, "could not read recording" .. (rerr and (": " .. tostring(rerr)) or "")
  end
  local n = #data
  if n < 3200 then -- less than 0.1 s of audio
    return false, "no audio captured"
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
  local out, oerr = io.open(wav, "wb")
  if not out then
    return false, "could not write audio file" .. (oerr and (": " .. tostring(oerr)) or "")
  end
  local ok, werr = pcall(function()
    out:write(
      "RIFF", u32(36 + n), "WAVE",
      "fmt ", u32(16), u16(1), u16(1), u32(16000), u32(32000), u16(2), u16(16),
      "data", u32(n), data
    )
  end)
  out:close()
  if not ok then
    return false, "could not write audio file: " .. tostring(werr)
  end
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

local function clear_cmdline(gen)
  if gen ~= nil and gen ~= notify_gen then
    return
  end
  -- Reset the message line so "transcribing…" does not linger after completion.
  pcall(vim.api.nvim_echo, { { "" } }, false, {})
end

local function clear_cmdline_later(ms, gen)
  vim.defer_fn(function()
    clear_cmdline(gen)
  end, ms or 0)
end

-- Returns "sent", "copied", or false plus a short reason. Never throws.
local function deliver(target, text)
  if target.kind == "term" then
    -- Opencode switches sessions inside one terminal TUI process; the channel
    -- stays the same, so guard against typing the transcript into the wrong
    -- session when the selected session changed during recording/transcription.
    if target.buf
      and vim.api.nvim_buf_is_valid(target.buf)
      and type(target.term_title) == "string"
      and target.term_title:match("^OC | ") ~= nil
    then
      local current_title = vim.b[target.buf].term_title
      if type(current_title) ~= "string" or current_title ~= target.term_title then
        local ok, err = pcall(vim.fn.setreg, "+", text)
        if ok then
          return "copied"
        end
        return false, "session changed and clipboard copy failed: " .. tostring(err)
      end
    end

    local ok, info = pcall(vim.api.nvim_get_chan_info, target.chan)
    if not (ok and info and next(info) ~= nil) then
      return false, "terminal is gone; transcript dropped"
    end
    local sent, err = pcall(vim.api.nvim_chan_send, target.chan, text)
    if not sent then
      return false, "could not send transcript: " .. tostring(err)
    end
    return "sent"
  end
  local ok, err = pcall(vim.api.nvim_paste, text, true, -1)
  if not ok then
    return false, "could not paste transcript: " .. tostring(err)
  end
  return "sent"
end

local function transcribe(rec, rec_err)
  local wav = wav_path()
  local ok, wav_ok, wrap_err = pcall(wrap_wav, rec.pcm, wav)
  if not ok or not wav_ok then
    st.busy = false
    pcall(os.remove, rec.pcm)
    pcall(os.remove, wav)
    local msg
    if not ok then
      msg = "could not prepare audio: " .. tostring(wav_ok)
    elseif rec_err and rec_err ~= "" then
      msg = "recording failed: " .. rec_err
    else
      msg = wrap_err or "no audio captured"
    end
    local gen = notify(msg, vim.log.levels.WARN)
    clear_cmdline_later(5000, gen)
    return
  end

  local job
  local function finish(obj)
    st.busy = false
    pcall(os.remove, rec.pcm)
    pcall(os.remove, wav)
    if job.cancelled then
      return
    end
    if not obj or obj.code ~= 0 then
      local detail = ""
      if obj then
        detail = obj.stderr or ""
        if detail == "" then
          detail = obj.stdout or ""
        end
      end
      detail = clean_message(detail)
      if detail == "" then
        detail = obj and ("exit code " .. tostring(obj.code)) or "failed to start whisper-cli"
      end
      local gen = notify("whisper failed: " .. detail, vim.log.levels.ERROR)
      clear_cmdline_later(5000, gen)
      return
    end
    local text = clean(obj.stdout)
    if text == "" then
      local gen = notify("no speech detected")
      clear_cmdline_later(3000, gen)
      return
    end
    local dok, status, derr = pcall(deliver, rec.target, text)
    if dok and status == "sent" then
      clear_cmdline()
    elseif dok and status == "copied" then
      local gen = notify("opencode session changed; transcript copied to clipboard", vim.log.levels.WARN)
      clear_cmdline_later(5000, gen)
    else
      local detail = (not dok and tostring(status)) or derr or "delivery failed"
      local gen = notify("transcript not delivered: " .. detail, vim.log.levels.WARN)
      clear_cmdline_later(3000, gen)
    end
  end

  job = { pcm = rec.pcm, cancelled = false, done = false, exited = false }
  st.job = job
  local ok_spawn, proc = pcall(vim.system, {
    cfg.whisper,
    "-m", cfg.model,
    "-f", wav,
    "-nt", "-np",
    "-t", tostring(cfg.threads),
  }, {
    text = true,
    timeout = cfg.transcribe_timeout_ms,
  }, function(obj)
    vim.schedule(function()
      job.exited = true
      if job.cancelled or st.job ~= job then
        pcall(os.remove, rec.pcm)
        pcall(os.remove, wav)
        return
      end
      st.job = nil
      job.done = true
      local fok, ferr = pcall(finish, obj)
      if not fok then
        st.busy = false
        pcall(os.remove, rec.pcm)
        pcall(os.remove, wav)
        local gen = notify("transcription error: " .. tostring(ferr), vim.log.levels.ERROR)
        clear_cmdline_later(5000, gen)
      end
    end)
  end)
  if not ok_spawn then
    if st.job == job then
      st.job = nil
    end
    job.done = true
    st.busy = false
    pcall(os.remove, rec.pcm)
    pcall(os.remove, wav)
    local gen = notify("could not start whisper: " .. tostring(proc), vim.log.levels.ERROR)
    clear_cmdline_later(5000, gen)
    return
  end
  job.proc = proc
end

local function fmt_time(sec)
  return string.format("%02d:%02d", math.floor(sec / 60), math.floor(sec % 60))
end

local function timer_text()
  local elapsed = (vim.uv.hrtime() - ui.start_ns) / 1e9
  return string.format(" REC %s / %s ", fmt_time(elapsed), fmt_time(cfg.max_seconds))
end

local function close_timer()
  local timer = ui.timer
  ui.timer = nil
  if timer then
    pcall(timer.stop, timer)
    pcall(timer.close, timer)
  end
  local win, buf = ui.win, ui.buf
  ui.win, ui.buf = nil, nil
  if win and vim.api.nvim_win_is_valid(win) then
    pcall(vim.api.nvim_win_close, win, true)
  end
  if buf and vim.api.nvim_buf_is_valid(buf) then
    pcall(vim.api.nvim_buf_delete, buf, { force = true })
  end
end

local function render_timer()
  if not (ui.win and ui.buf and vim.api.nvim_win_is_valid(ui.win) and vim.api.nvim_buf_is_valid(ui.buf)) then
    return
  end
  local text = timer_text()
  if not pcall(vim.api.nvim_buf_set_lines, ui.buf, 0, -1, false, { text }) then
    return
  end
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
  pcall(vim.api.nvim_set_hl, 0, "VoiceRec", { fg = "#ff5f5f", bold = true })
  local buf = vim.api.nvim_create_buf(false, true)
  if not buf then
    return
  end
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
    pcall(vim.api.nvim_buf_delete, buf, { force = true })
    return
  end
  pcall(function()
    vim.wo[win].winhl = "Normal:VoiceRec"
  end)
  ui.buf, ui.win = buf, win
  local timer = vim.uv.new_timer()
  if not timer then
    return
  end
  ui.timer = timer
  local started = pcall(timer.start, timer, 0, 250, vim.schedule_wrap(function()
    if ui.timer ~= timer then
      return
    end
    pcall(render_timer)
  end))
  if not started then
    ui.timer = nil
    pcall(timer.close, timer)
  end
end

local function arecord_error(obj, stopping)
  if stopping or not obj then
    return nil
  end
  if obj.code == 0 or obj.signal == 15 or obj.signal == 2 then
    return nil
  end
  local detail = clean_message(obj.stderr or obj.stdout or "")
  if detail == "" then
    return "arecord exited (" .. tostring(obj.code or obj.signal) .. ")"
  end
  return detail
end

local function transcribe_safe(rec, err)
  local ok, ferr = pcall(transcribe, rec, err)
  if not ok then
    st.busy = false
    pcall(os.remove, rec.pcm)
    pcall(os.remove, wav_path())
    local gen = notify("transcription error: " .. tostring(ferr), vim.log.levels.ERROR)
    clear_cmdline_later(5000, gen)
  end
end

local function finish_recording(rec, obj)
  if rec.finalized then
    return
  end
  rec.finalized = true
  if st.rec == rec then
    st.rec = nil
  end
  pcall(close_timer)
  transcribe_safe(rec, arecord_error(obj, rec.stopping))
end

local function stop()
  local rec = st.rec
  if not rec or rec.stopping then
    return
  end
  rec.stopping = true
  pcall(close_timer)
  notify("transcribing…")
  -- Usually pcall is only needed because arecord may already have exited;
  -- its on_exit callback still handles the file. The fallback below recovers
  -- if the process ignores SIGTERM or the callback never arrives.
  pcall(rec.proc.kill, rec.proc, "sigterm")
  local function force_finish()
    if st.rec ~= rec or rec.finalized then
      return
    end
    pcall(rec.proc.kill, rec.proc, "sigkill")
    vim.defer_fn(function()
      if st.rec == rec and not rec.finalized then
        local ok, ferr = pcall(finish_recording, rec, { code = 124, stderr = "recorder did not stop" })
        if not ok then
          rec.finalized = true
          if st.rec == rec then
            st.rec = nil
          end
          st.busy = false
          pcall(close_timer)
          local gen = notify("recording error: " .. tostring(ferr), vim.log.levels.ERROR)
          clear_cmdline_later(5000, gen)
        end
      end
    end, 500)
  end
  vim.defer_fn(force_finish, 1000)
end

local function start(target)
  if vim.fn.executable(cfg.whisper) == 0 then
    local gen = notify("whisper-cli not found at " .. cfg.whisper, vim.log.levels.WARN)
    clear_cmdline_later(5000, gen)
    return
  end
  if vim.fn.executable("arecord") == 0 then
    local gen = notify("arecord not found", vim.log.levels.ERROR)
    clear_cmdline_later(5000, gen)
    return
  end
  if vim.fn.filereadable(cfg.model) == 0 then
    local gen = notify("model not found at " .. cfg.model, vim.log.levels.WARN)
    clear_cmdline_later(5000, gen)
    return
  end
  pcall(vim.fn.mkdir, vim.fn.stdpath("cache"), "p")
  local pcm = pcm_path()
  pcall(os.remove, pcm)

  local rec = { pcm = pcm, target = target, stopping = false, finalized = false }
  local ok, proc = pcall(vim.system, {
    "arecord", "-q", "-t", "raw", "-f", "S16_LE", "-r", "16000", "-c", "1",
    "-d", tostring(cfg.max_seconds), pcm,
  }, {}, function(obj)
    vim.schedule(function()
      rec.exited = true
      if st.rec ~= rec or rec.finalized then
        return
      end
      local fok, ferr = pcall(finish_recording, rec, obj)
      if not fok then
        rec.finalized = true
        if st.rec == rec then
          st.rec = nil
        end
        st.busy = false
        pcall(close_timer)
        local gen = notify("recording error: " .. tostring(ferr), vim.log.levels.ERROR)
        clear_cmdline_later(5000, gen)
      end
    end)
  end)
  if not ok or not proc or not proc.pid then
    local detail = (not ok and tostring(proc)) or "could not start arecord"
    local gen = notify(detail, vim.log.levels.ERROR)
    clear_cmdline_later(5000, gen)
    return
  end
  rec.proc = proc
  st.rec = rec
  st.busy = true
  pcall(start_timer)
  notify("recording… press " .. cfg.key_label .. " to stop (max " .. math.floor(cfg.max_seconds / 60) .. " min)")
end

local function current_target()
  local buf = vim.api.nvim_get_current_buf()
  local chan = vim.bo[buf].channel
  if vim.bo[buf].buftype == "terminal" and type(chan) == "number" and chan > 0 then
    local term_title = vim.b[buf].term_title
    return {
      kind = "term",
      chan = chan,
      buf = buf,
      term_title = type(term_title) == "string" and term_title or "",
    }
  end
  return { kind = "buffer", buf = buf }
end

-- Stop the active recording or transcription and discard everything captured.
-- Returns true when there was something to cancel.
function M.cancel()
  local rec = st.rec
  if rec then
    rec.cancelled = true
    rec.finalized = true
    st.rec = nil
    st.busy = false
    pcall(close_timer)
    local proc = rec.proc
    if proc then
      pcall(proc.kill, proc, "sigterm")
      vim.defer_fn(function()
        if not rec.exited then
          pcall(proc.kill, proc, "sigkill")
        end
        pcall(os.remove, rec.pcm)
        pcall(os.remove, wav_path())
      end, 500)
    end
    pcall(os.remove, rec.pcm)
    pcall(os.remove, wav_path())
    local gen = notify("recording cancelled")
    clear_cmdline_later(3000, gen)
    return true
  end

  local job = st.job
  if job and not job.done then
    job.cancelled = true
    job.done = true
    st.job = nil
    st.busy = false
    local proc = job.proc
    if proc then
      pcall(proc.kill, proc, "sigterm")
      vim.defer_fn(function()
        if not job.exited then
          pcall(proc.kill, proc, "sigkill")
        end
        pcall(os.remove, job.pcm)
        pcall(os.remove, wav_path())
      end, 500)
    end
    pcall(os.remove, job.pcm)
    pcall(os.remove, wav_path())
    local gen = notify("transcription cancelled")
    clear_cmdline_later(3000, gen)
    return true
  end
  return false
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
  start(target or current_target())
end

local function on_key()
  local ok, err = pcall(M.toggle, current_target())
  if not ok then
    local gen = notify("error: " .. tostring(err), vim.log.levels.ERROR)
    clear_cmdline_later(5000, gen)
  end
end

vim.keymap.set(
  { "n", "i", "t" },
  cfg.key,
  on_key,
  { desc = "Voice: toggle recording (whisper)", silent = true, nowait = true }
)

-- Esc cancels an active recording/transcription without changing mode.
-- When voice is idle the normal Esc behavior is preserved.
vim.keymap.set({ "n", "i" }, "<Esc>", function()
  if M.cancel() then
    return ""
  end
  if vim.api.nvim_get_mode().mode == "n" then
    return "<cmd>nohlsearch<cr>"
  end
  return "<Esc>"
end, { expr = true, silent = true, desc = "Voice: cancel if active" })

M._clean = clean
return M
