-- Per-directory workspace sessions (VSCode-style).
-- Launching Neovim in a directory (`nvim`, `nvim .`, `nvim <dir>`) restores
-- the last layout/buffers for that directory, or opens a blank buffer the
-- first time. No automatic netrw/full-tab directory listing on startup.
local M = {}

local state = {
  workspace = false,
  dir = nil,
}

local function normalize_dir(path)
  local dir = vim.fn.fnamemodify(path, ":p"):gsub("/+$", "")
  return dir == "" and "/" or dir
end

local function sessions_dir()
  local dir = vim.fs.joinpath(vim.fn.stdpath("state"), "sessions")
  vim.fn.mkdir(dir, "p")
  return dir
end

local function session_file(dir)
  local hash = vim.fn.sha256(dir):sub(1, 24)
  return vim.fs.joinpath(sessions_dir(), hash .. ".vim")
end

local function session_project_dir(sfile)
  local ok, lines = pcall(vim.fn.readfile, sfile, "", 20)
  if not ok then
    return nil
  end
  for _, line in ipairs(lines) do
    local raw = line:match("^cd%s+(.+)$")
    if raw then
      local dir = normalize_dir(vim.fn.expand(raw))
      if vim.fn.isdirectory(dir) == 1 then
        return dir
      end
      return nil
    end
  end
  return nil
end

local function is_excluded_project(dir)
  local home = normalize_dir(vim.fn.expand("~"))
  return dir == home or dir == "/" or dir == "/tmp" or vim.startswith(dir, "/tmp/")
end

--- Recent projects with saved workspace sessions, newest first.
---@return { dir: string, sfile: string, mtime: integer }[]
function M.recent_projects()
  local projects, seen = {}, {}
  local ok, files = pcall(vim.fn.globpath, sessions_dir(), "*.vim", false, true)
  if not ok then
    return projects
  end
  for _, sfile in ipairs(files) do
    local dir = session_project_dir(sfile)
    if dir and not seen[dir] and not is_excluded_project(dir) then
      seen[dir] = true
      table.insert(projects, {
        dir = dir,
        sfile = sfile,
        mtime = vim.fn.getftime(sfile),
      })
    end
  end
  table.sort(projects, function(a, b)
    if a.mtime ~= b.mtime then
      return a.mtime > b.mtime
    end
    return a.dir < b.dir
  end)
  return projects
end

local function parse_args()
  local files, dirs = {}, {}
  for i = 0, vim.fn.argc() - 1 do
    local arg = vim.fn.argv(i)
    local path = vim.fn.fnamemodify(arg, ":p")
    if vim.fn.isdirectory(path) == 1 then
      table.insert(dirs, normalize_dir(path))
    else
      table.insert(files, arg)
    end
  end
  return files, dirs
end

local function is_dir_buffer(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  return vim.fn.isdirectory(name) == 1
    or vim.bo[buf].filetype == "directory"
    or vim.bo[buf].filetype == "netrw"
    or vim.b[buf].nvim_dir ~= nil
end

local function is_blank_buffer(buf)
  return vim.api.nvim_buf_is_valid(buf)
    and vim.bo[buf].buflisted
    and vim.bo[buf].buftype == ""
    and vim.api.nvim_buf_get_name(buf) == ""
    and not vim.bo[buf].modified
    and vim.api.nvim_buf_line_count(buf) == 1
    and vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == ""
end

-- mksession writes `enew` for every window showing an unnamed empty buffer.
-- On restore, each `enew` creates a separate empty buffer, so splitting an
-- empty buffer (or restoring/quit cycling) multiplies [No Name] buffers.
-- Keep a single shared blank buffer and point all windows that showed another
-- blank buffer at it.
local function dedupe_blank_buffers()
  local blanks = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if is_blank_buffer(buf) then
      table.insert(blanks, buf)
    end
  end
  if #blanks < 2 then
    return
  end

  local keep = nil
  local current = vim.api.nvim_get_current_buf()
  if is_blank_buffer(current) then
    keep = current
  end
  if not keep then
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      local buf = vim.api.nvim_win_get_buf(win)
      if is_blank_buffer(buf) then
        keep = buf
        break
      end
    end
  end
  keep = keep or blanks[1]

  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
      local buf = vim.api.nvim_win_get_buf(win)
      if buf ~= keep and is_blank_buffer(buf) then
        pcall(vim.api.nvim_win_set_buf, win, keep)
      end
    end
  end

  for _, buf in ipairs(blanks) do
    if buf ~= keep and vim.api.nvim_buf_is_valid(buf) then
      pcall(vim.api.nvim_buf_delete, buf, { force = true })
    end
  end
end

-- Extra blank-only tabs are artifacts of restoring a session that saved the
-- opencode tab (whose scratch terminal buffer is not restored). Collapse them
-- to a single blank tab, preferring the current tab.
local function collapse_blank_tabs()
  local blank_tabs = {}
  local current_tab = vim.api.nvim_get_current_tabpage()
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    local wins = vim.api.nvim_tabpage_list_wins(tab)
    if #wins == 1 and vim.api.nvim_win_get_config(wins[1]).relative == "" then
      local buf = vim.api.nvim_win_get_buf(wins[1])
      if is_blank_buffer(buf) then
        table.insert(blank_tabs, tab)
      end
    end
  end
  if #blank_tabs <= 1 then
    return
  end

  local keep = nil
  for _, tab in ipairs(blank_tabs) do
    if tab == current_tab then
      keep = tab
      break
    end
  end
  keep = keep or blank_tabs[1]

  for _, tab in ipairs(blank_tabs) do
    if tab ~= keep and vim.api.nvim_tabpage_is_valid(tab) and #vim.api.nvim_list_tabpages() > 1 then
      pcall(vim.cmd.tabclose, vim.api.nvim_tabpage_get_number(tab))
    end
  end
end

local function blank_out()
  vim.cmd("silent! argdelete *")
  local old = vim.api.nvim_get_current_buf()
  if not is_dir_buffer(old) then
    local lines = vim.api.nvim_buf_get_lines(old, 0, 1, false)
    if vim.api.nvim_buf_get_name(old) ~= "" or vim.bo[old].buftype ~= ""
      or vim.api.nvim_buf_line_count(old) > 1 or lines[1] ~= "" then
      return
    end
  end
  vim.cmd("enew")
  local cur = vim.api.nvim_get_current_buf()
  if old ~= cur and vim.api.nvim_buf_is_valid(old) then
    pcall(vim.api.nvim_buf_delete, old, { force = true })
  end
end

local function close_netrw_windows()
  local wins = {}
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    local tab_wins = vim.api.nvim_tabpage_list_wins(tab)
    for _, win in ipairs(tab_wins) do
      local buf = vim.api.nvim_win_get_buf(win)
      local name = vim.api.nvim_buf_get_name(buf)
      if vim.bo[buf].filetype == "netrw" or name:match("NetrwTreeListing$") then
        table.insert(wins, { win = win, tab = tab, count = #tab_wins })
      end
    end
  end
  for _, item in ipairs(wins) do
    if vim.api.nvim_win_is_valid(item.win) then
      if item.count > 1 then
        pcall(vim.api.nvim_win_close, item.win, true)
      else
        vim.api.nvim_win_call(item.win, function()
          vim.cmd("enew")
        end)
      end
    end
  end
end

local function restore_workspace(dir, sfile)
  pcall(vim.fn.chdir, dir)
  state.workspace = true
  state.dir = dir

  blank_out()

  sfile = sfile or session_file(dir)
  if vim.fn.filereadable(sfile) == 1 then
    local ok, err = pcall(vim.cmd, "silent! source " .. vim.fn.fnameescape(sfile))
    if not ok then
      vim.notify("Failed to restore session: " .. tostring(err), vim.log.levels.WARN)
    end
  end
  dedupe_blank_buffers()
  collapse_blank_tabs()
end

local function pick_project()
  local ok, fzf = pcall(require, "fzf-lua")
  if not ok then
    return false
  end
  local projects = M.recent_projects()
  if #projects == 0 then
    return false
  end

  local lines, by_line = {}, {}
  for _, project in ipairs(projects) do
    local line = string.format("%s  %s", project.dir, os.date("%Y-%m-%d %H:%M", project.mtime))
    table.insert(lines, line)
    by_line[line] = project
  end

  local call_ok, err = pcall(fzf.fzf_exec, lines, {
    prompt = "Projects> ",
    no_hide = true,
    winopts = {
      height = 0.5,
      width = 0.7,
      title = " Recent projects ",
    },
    actions = {
      ["default"] = function(selected)
        local project = selected[1] and by_line[selected[1]]
        if project then
          restore_workspace(project.dir, project.sfile)
        end
      end,
    },
  })
  if not call_ok then
    vim.notify("Project picker failed: " .. tostring(err), vim.log.levels.WARN)
    return false
  end
  return true
end

vim.o.sessionoptions = "blank,buffers,curdir,folds,help,localoptions,tabpages,winsize,slash"

vim.api.nvim_create_autocmd("VimEnter", {
  group = vim.api.nvim_create_augroup("UserSession", { clear = true }),
  desc = "Restore workspace session or start with a blank buffer",
  callback = function()
    local files, dirs = parse_args()
    if #files > 0 then
      -- Explicit file arguments: normal Neovim file opening, no session restore.
      return
    end

    if #dirs > 0 then
      pcall(vim.fn.chdir, dirs[1])
    else
      local cwd = normalize_dir(vim.fn.getcwd())
      local home = normalize_dir(vim.fn.expand("~"))
      if (cwd == home or cwd == "/") and pick_project() then
        return
      end
    end

    restore_workspace(normalize_dir(vim.fn.getcwd()))
  end,
})

vim.api.nvim_create_autocmd("VimLeavePre", {
  group = vim.api.nvim_create_augroup("UserSession", { clear = false }),
  desc = "Save workspace session",
  callback = function()
    if not state.workspace or not state.dir or vim.v.vim_did_enter == 0 then
      return
    end
    -- Do not save opencode's transient tab/split as a blank code tab.
    pcall(function()
      require("opencode").detach()
    end)
    close_netrw_windows()
    dedupe_blank_buffers()
    collapse_blank_tabs()
    local sfile = session_file(state.dir)
    vim.fn.mkdir(vim.fn.fnamemodify(sfile, ":h"), "p")
    local ok, err = pcall(vim.cmd, "mksession! " .. vim.fn.fnameescape(sfile))
    if not ok then
      vim.notify("Failed to save session: " .. tostring(err), vim.log.levels.WARN)
    end
  end,
})

return M
