-- opencode workspace: one persistent terminal session, shown in one of
-- several views (full tab by default, right split, bottom panel, float).
local project = require("project")

local M = {}

local st = {
  buf = nil, -- opencode terminal buffer
  job = nil,
  view = "tab", -- last used view: "tab" | "split" | "bottom" | "float"
  kind = nil, -- currently visible view kind, nil when hidden
  tab = nil, -- opencode tabpage (tab view)
  win = nil, -- opencode window (split/bottom/float view)
  code_tab = nil, -- tab to go back to when leaving the opencode tab
  split_width = nil,
  bottom_height = nil,
}

local valid_views = { tab = true, split = true, bottom = true, float = true }

local function buf_valid()
  return st.buf ~= nil and vim.api.nvim_buf_is_valid(st.buf)
end

local function alive()
  return buf_valid() and st.job ~= nil
end

local function tab_has_opencode()
  if not (st.tab and vim.api.nvim_tabpage_is_valid(st.tab) and buf_valid()) then
    return false
  end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(st.tab)) do
    if vim.api.nvim_win_get_buf(win) == st.buf then
      return true
    end
  end
  return false
end

local function win_has_opencode()
  return st.win ~= nil
    and vim.api.nvim_win_is_valid(st.win)
    and buf_valid()
    and vim.api.nvim_win_get_buf(st.win) == st.buf
end

local function normalize()
  if not buf_valid() then
    st.buf = nil
    st.job = nil
  end
  if st.tab and not tab_has_opencode() then
    -- Tab was closed or repurposed by the user; drop our stale reference.
    if vim.api.nvim_tabpage_is_valid(st.tab) then
      local ok, label = pcall(vim.api.nvim_tabpage_get_var, st.tab, "label")
      if ok and label == "opencode" then
        pcall(vim.api.nvim_tabpage_set_var, st.tab, "label", nil)
      end
    end
    st.tab = nil
  end
  if st.win and not win_has_opencode() then
    st.win = nil
  end
  if st.kind == "tab" and not st.tab then
    st.kind = nil
  elseif st.kind and st.kind ~= "tab" and not win_has_opencode() then
    st.kind = nil
  end
end

local function normal_win_count()
  local count = 0
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_config(win).relative == "" then
      count = count + 1
    end
  end
  return count
end

local function style_win(win)
  local wo = vim.wo[win]
  wo.number = false
  wo.relativenumber = false
  wo.signcolumn = "no"
  wo.foldcolumn = "0"
  wo.list = false
  wo.wrap = false
  wo.cursorline = false
end

local function discard_buffer()
  if buf_valid() then
    pcall(vim.api.nvim_buf_delete, st.buf, { force = true })
  end
  st.buf = nil
  st.job = nil
end

local function ensure_buffer()
  if alive() then
    return st.buf
  end
  if buf_valid() then
    discard_buffer()
  end
  if vim.fn.executable("opencode") == 0 then
    vim.notify("opencode is not installed. Install: npm i -g opencode-ai", vim.log.levels.WARN)
    return nil
  end
  local dir = project.dir()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.b[buf].opencode_root = dir
  st.buf = buf
  return buf
end

local function tail_lines(buf)
  local lines = vim.tbl_filter(function(line)
    return line:match("%S") ~= nil
  end, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
  return table.concat(vim.list_slice(lines, math.max(1, #lines - 4)), "\n")
end

local function close_opencode_tab()
  local tab = st.tab
  if not (tab and vim.api.nvim_tabpage_is_valid(tab)) then
    st.tab = nil
    return
  end

  local tabnr = vim.api.nvim_tabpage_get_number(tab)
  if #vim.api.nvim_list_tabpages() > 1 then
    local was_current = vim.api.nvim_get_current_tabpage() == tab
    if was_current and st.code_tab and vim.api.nvim_tabpage_is_valid(st.code_tab) and st.code_tab ~= tab then
      vim.api.nvim_set_current_tabpage(st.code_tab)
    end
    if vim.api.nvim_tabpage_is_valid(tab) then
      pcall(vim.cmd.tabclose, vim.api.nvim_tabpage_get_number(tab))
    end
  else
    -- Only one tab: replace the opencode buffer in its window with a fresh one.
    local wins = vim.api.nvim_tabpage_list_wins(tab)
    local win = wins[1]
    if win and vim.api.nvim_win_is_valid(win) then
      if buf_valid() and vim.api.nvim_win_get_buf(win) == st.buf then
        vim.api.nvim_win_call(win, function()
          vim.cmd("enew")
        end)
      end
    end
  end
  st.tab = nil
end

local function hide_window_view()
  local win = st.win
  if win and vim.api.nvim_win_is_valid(win) then
    if vim.api.nvim_win_get_config(win).relative ~= "" then
      pcall(vim.api.nvim_win_close, win, true)
    elseif normal_win_count() > 1 then
      pcall(vim.api.nvim_win_hide, win)
    else
      -- Only normal window left: show a fresh buffer in its place, keep job alive hidden.
      vim.api.nvim_win_call(win, function()
        vim.cmd("enew")
      end)
    end
  end
  st.win = nil
end

local function capture_size()
  if not win_has_opencode() then
    return
  end
  if st.kind == "split" then
    st.split_width = vim.api.nvim_win_get_width(st.win)
  elseif st.kind == "bottom" then
    st.bottom_height = vim.api.nvim_win_get_height(st.win)
  end
end

local function cleanup_views_and_buffer()
  if st.tab and vim.api.nvim_tabpage_is_valid(st.tab) then
    close_opencode_tab()
  end
  if st.win and vim.api.nvim_win_is_valid(st.win) then
    if vim.api.nvim_win_get_config(st.win).relative ~= "" then
      pcall(vim.api.nvim_win_close, st.win, true)
    elseif normal_win_count() > 1 then
      pcall(vim.api.nvim_win_close, st.win, true)
    else
      vim.api.nvim_win_call(st.win, function()
        vim.cmd("enew")
      end)
    end
  end
  st.tab, st.win, st.kind = nil, nil, nil
  local buf = st.buf
  st.buf, st.job = nil, nil
  if buf and vim.api.nvim_buf_is_valid(buf) then
    pcall(vim.api.nvim_buf_delete, buf, { force = true })
  end
end

local function ensure_job()
  if st.job ~= nil then
    return true
  end
  if not buf_valid() then
    return false
  end
  if vim.fn.executable("opencode") == 0 then
    vim.notify("opencode is not installed. Install: npm i -g opencode-ai", vim.log.levels.WARN)
    return false
  end

  -- jobstart({ term = true }) reuses the current empty buffer.
  if vim.api.nvim_get_current_buf() ~= st.buf then
    vim.api.nvim_win_set_buf(0, st.buf)
  end

  local dir = vim.b[st.buf].opencode_root or project.dir()
  local ok, job = pcall(vim.fn.jobstart, { "opencode" }, {
    term = true,
    cwd = dir,
    on_exit = function(job_id, code)
      vim.schedule(function()
        if st.job ~= job_id then
          return
        end
        local exiting = vim.v.exiting ~= vim.NIL
        local message = nil
        if code ~= 0 and code ~= -1 and not exiting and buf_valid() then
          message = "opencode exited (code " .. code .. "):\n" .. tail_lines(st.buf)
        end
        if not exiting then
          cleanup_views_and_buffer()
        else
          st.buf, st.job, st.tab, st.win, st.kind = nil, nil, nil, nil, nil
        end
        if message then
          vim.notify(message, vim.log.levels.WARN)
        end
      end)
    end,
  })
  if not ok or job <= 0 then
    vim.notify(
      "Failed to start opencode: " .. (ok and ("jobstart returned " .. tostring(job)) or tostring(job)),
      vim.log.levels.ERROR
    )
    return false
  end
  st.job = job
  vim.b[st.buf].opencode_root = dir
  -- Esc goes straight to opencode (interrupt generation) instead of leaving
  -- Terminal mode; use <C-o> to leave Terminal mode here. When voice is
  -- recording/transcribing, Esc cancels voice instead.
  vim.keymap.set("t", "<Esc>", function()
    local ok, voice = pcall(require, "voice")
    if ok and voice.cancel and voice.cancel() then
      return
    end
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "n", false)
  end, { buffer = st.buf, nowait = true, desc = "Send Esc to opencode (cancels voice first)" })
  return true
end

local function remove_new_window(win)
  if not (win and vim.api.nvim_win_is_valid(win)) then
    return
  end
  if normal_win_count() > 1 then
    pcall(vim.api.nvim_win_close, win, true)
  else
    vim.api.nvim_win_call(win, function()
      vim.cmd("enew")
    end)
  end
end

local function open_tab_view()
  local buf = ensure_buffer()
  if not buf then
    return
  end

  st.code_tab = vim.api.nvim_get_current_tabpage()
  vim.cmd("$tabnew")
  local tab = vim.api.nvim_get_current_tabpage()
  local win = vim.api.nvim_get_current_win()
  local empty = vim.api.nvim_get_current_buf()

  st.tab = tab
  vim.t.label = "opencode"
  vim.api.nvim_win_set_buf(win, buf)
  style_win(win)
  if empty ~= buf and vim.api.nvim_buf_is_valid(empty) then
    pcall(vim.api.nvim_buf_delete, empty, { force = true })
  end

  if not ensure_job() then
    st.tab = nil
    local code_tab = st.code_tab
    if #vim.api.nvim_list_tabpages() > 1 then
      if code_tab and vim.api.nvim_tabpage_is_valid(code_tab) and code_tab ~= tab then
        vim.api.nvim_set_current_tabpage(code_tab)
      end
      if vim.api.nvim_tabpage_is_valid(tab) then
        pcall(vim.cmd.tabclose, vim.api.nvim_tabpage_get_number(tab))
      end
    else
      remove_new_window(win)
    end
    discard_buffer()
    st.kind, st.win = nil, nil
    return
  end

  st.win = nil
  st.kind = "tab"
  st.view = "tab"
  vim.cmd("startinsert")
end

local function open_split_view()
  local buf = ensure_buffer()
  if not buf then
    return
  end
  local width = st.split_width or math.floor(vim.o.columns * 0.35)
  width = math.max(20, math.min(width, math.max(20, vim.o.columns - 10)))
  vim.cmd("botright vertical " .. width .. "split")
  local win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(win, buf)
  style_win(win)
  vim.wo[win].winfixwidth = true

  if not ensure_job() then
    remove_new_window(win)
    discard_buffer()
    st.kind, st.win = nil, nil
    return
  end
  st.win = win
  st.kind = "split"
  st.view = "split"
  vim.cmd("startinsert")
end

local function open_bottom_view()
  local buf = ensure_buffer()
  if not buf then
    return
  end
  local height = st.bottom_height or math.max(8, math.floor(vim.o.lines * 0.3))
  height = math.max(5, math.min(height, math.max(5, vim.o.lines - 5)))
  vim.cmd("botright " .. height .. "split")
  local win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(win, buf)
  style_win(win)
  vim.wo[win].winfixheight = true

  if not ensure_job() then
    remove_new_window(win)
    discard_buffer()
    st.kind, st.win = nil, nil
    return
  end
  st.win = win
  st.kind = "bottom"
  st.view = "bottom"
  vim.cmd("startinsert")
end

local function open_float_view()
  local buf = ensure_buffer()
  if not buf then
    return
  end
  local w = math.max(20, math.floor(vim.o.columns * 0.85))
  local h = math.max(8, math.floor((vim.o.lines - 2) * 0.85))
  local col = math.max(0, math.floor((vim.o.columns - w) / 2))
  local row = math.max(0, math.floor((vim.o.lines - 2 - h) / 2))
  local ok, win = pcall(vim.api.nvim_open_win, buf, true, {
    relative = "editor",
    width = w,
    height = h,
    col = col,
    row = row,
    border = "rounded",
    title = " opencode ",
    title_pos = "center",
  })
  if not ok or not win then
    discard_buffer()
    vim.notify("Failed to open opencode window: " .. tostring(win), vim.log.levels.ERROR)
    return
  end
  style_win(win)

  if not ensure_job() then
    pcall(vim.api.nvim_win_close, win, true)
    discard_buffer()
    st.kind, st.win = nil, nil
    return
  end
  st.win = win
  st.kind = "float"
  st.view = "float"
  vim.cmd("startinsert")
end

local function open_view(view)
  if view == "split" then
    open_split_view()
  elseif view == "bottom" then
    open_bottom_view()
  elseif view == "float" then
    open_float_view()
  else
    open_tab_view()
  end
end

local function is_visible(view)
  if view == "tab" then
    return tab_has_opencode()
  end
  return win_has_opencode() and st.kind == view
end

local function is_focused(view)
  if view == "tab" then
    return tab_has_opencode() and vim.api.nvim_get_current_tabpage() == st.tab
  end
  return win_has_opencode() and st.kind == view and vim.api.nvim_get_current_win() == st.win
end

local function leave_tab()
  if not tab_has_opencode() or vim.api.nvim_get_current_tabpage() ~= st.tab then
    return
  end
  if st.code_tab and vim.api.nvim_tabpage_is_valid(st.code_tab) and st.code_tab ~= st.tab then
    vim.api.nvim_set_current_tabpage(st.code_tab)
    return
  end
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    if tab ~= st.tab then
      st.code_tab = tab
      vim.api.nvim_set_current_tabpage(tab)
      return
    end
  end
  -- Only the opencode tab exists: give the user a fresh code tab.
  vim.cmd("tabnew")
  st.code_tab = vim.api.nvim_get_current_tabpage()
end

local function leave_current()
  if st.kind == "tab" then
    leave_tab()
    return
  end
  capture_size()
  hide_window_view()
  st.kind = nil
end

local function focus_existing(view)
  if view == "tab" then
    if not tab_has_opencode() then
      return false
    end
    vim.api.nvim_set_current_tabpage(st.tab)
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(st.tab)) do
      if vim.api.nvim_win_get_buf(win) == st.buf then
        vim.api.nvim_set_current_win(win)
        break
      end
    end
  elseif win_has_opencode() and st.kind == view then
    vim.api.nvim_set_current_win(st.win)
  else
    return false
  end
  st.view = view
  vim.cmd("startinsert")
  return true
end

local function detach_all_views()
  capture_size()
  if st.tab and vim.api.nvim_tabpage_is_valid(st.tab) then
    close_opencode_tab()
  end
  if st.win and vim.api.nvim_win_is_valid(st.win) then
    hide_window_view()
  end
  st.kind = nil
end

local function toggle_view(view)
  normalize()
  view = view or st.view or "tab"
  if not valid_views[view] then
    view = "tab"
  end

  if not alive() then
    detach_all_views()
    open_view(view)
    return
  end

  if is_visible(view) then
    if is_focused(view) then
      leave_current()
    else
      focus_existing(view)
    end
    return
  end

  detach_all_views()
  open_view(view)
end

M.toggle = function()
  toggle_view(nil)
end
M.tab = function()
  toggle_view("tab")
end
M.split = function()
  toggle_view("split")
end
M.bottom = function()
  toggle_view("bottom")
end
M.float = function()
  toggle_view("float")
end
M.close = function()
  if st.buf and vim.api.nvim_buf_is_valid(st.buf) then
    cleanup_views_and_buffer()
  end
end
M.detach = detach_all_views

vim.api.nvim_create_user_command("Opencode", function(opts)
  local arg = opts.args ~= "" and opts.args or nil
  if arg and not valid_views[arg] then
    vim.notify("Usage: :Opencode [tab|split|bottom|float]", vim.log.levels.WARN)
    return
  end
  toggle_view(arg)
end, {
  nargs = "?",
  complete = function()
    return { "tab", "split", "bottom", "float" }
  end,
  desc = "Toggle opencode [tab|split|bottom|float]",
})

local map = vim.keymap.set
map("n", "<leader>ao", M.toggle, { desc = "Toggle opencode (last view; first open = tab)" })
map({ "n", "t" }, "<A-o>", M.toggle, { desc = "Toggle opencode" })
map("n", "<leader>at", M.tab, { desc = "opencode full tab" })
map("n", "<leader>av", M.split, { desc = "opencode right split (35%)" })
map("n", "<leader>ab", M.bottom, { desc = "opencode bottom panel" })
map("n", "<leader>af", M.float, { desc = "opencode floating window" })

return M
