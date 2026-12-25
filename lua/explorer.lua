-- Native file explorer (netrw) as a VSCode-like tree sidebar on the right.
vim.g.netrw_banner = 0
vim.g.netrw_liststyle = 3
vim.g.netrw_browse_split = 0
vim.g.netrw_winsize = 30
vim.g.netrw_altv = 1
vim.g.netrw_preview = 0
vim.g.netrw_sizestyle = "H"
vim.g.netrw_human_sort = 1

local EXPLORER_WIDTH = 34
local project = require("project")

local M = {}

local function is_explorer_buf(buf)
  if vim.bo[buf].filetype == "netrw" then
    return true
  end
  return vim.api.nvim_buf_get_name(buf):match("NetrwTreeListing$") ~= nil
end

local function find_explorer_win()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_get_buf(win)
    if is_explorer_buf(buf) then
      return win
    end
  end
end

local function find_blank_buf(exclude)
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if b ~= exclude
      and vim.api.nvim_buf_is_valid(b)
      and vim.bo[b].buflisted
      and vim.bo[b].buftype == ""
      and vim.api.nvim_buf_get_name(b) == ""
      and not vim.bo[b].modified
    then
      local lines = vim.api.nvim_buf_get_lines(b, 0, -1, false)
      if #lines == 1 and lines[1] == "" then
        return b
      end
    end
  end
end

local function close_explorer(win)
  if #vim.api.nvim_tabpage_list_wins(0) > 1 then
    vim.api.nvim_win_close(win, true)
    return
  end

  -- Do not quit Neovim when the explorer is the only window.
  local buf = vim.api.nvim_win_get_buf(win)
  local blank = find_blank_buf(buf)
  if blank then
    vim.api.nvim_win_set_buf(win, blank)
  else
    vim.cmd("enew")
  end
  if vim.api.nvim_buf_is_valid(buf) then
    pcall(vim.api.nvim_buf_delete, buf, { force = true })
  end
end

local function open_explorer()
  if find_explorer_win() then
    return
  end

  -- :Lexplore! opens netrw on the right-hand side as a full-height sidebar.
  -- Always pass the resolved project directory, never rely on an unrelated cwd.
  local dir = project.dir()
  vim.cmd("Lexplore! " .. vim.fn.fnameescape(dir))
  local win = find_explorer_win()
  if not win then
    return
  end

  vim.api.nvim_set_current_win(win)
  pcall(vim.api.nvim_win_set_width, win, EXPLORER_WIDTH)
  vim.wo[win].winfixwidth = true
end

-- Not open -> open and focus.
-- Open and focused -> close.
-- Open but not focused -> focus it.
function M.toggle()
  local win = find_explorer_win()
  if not win then
    open_explorer()
    return
  end

  if vim.api.nvim_get_current_win() == win then
    close_explorer(win)
  else
    vim.api.nvim_set_current_win(win)
  end
end

function M.focus()
  local win = find_explorer_win()
  if win then
    vim.api.nvim_set_current_win(win)
  else
    open_explorer()
  end
end

vim.api.nvim_create_user_command("Explorer", M.toggle, { desc = "Toggle file explorer" })

vim.keymap.set("n", "<leader>e", M.toggle, { desc = "Toggle file explorer" })
vim.keymap.set("n", "<leader>E", M.focus, { desc = "Focus file explorer" })

vim.api.nvim_create_autocmd("FileType", {
  pattern = "netrw",
  desc = "Configure netrw explorer window",
  callback = function(ev)
    vim.bo[ev.buf].buflisted = false
    vim.wo.number = false
    vim.wo.relativenumber = false
    vim.wo.signcolumn = "no"
    vim.wo.cursorline = false
    vim.wo.foldcolumn = "0"
    vim.wo.list = false
    vim.wo.winfixwidth = true
    vim.keymap.set("n", "<leader>e", M.toggle, { buffer = ev.buf, desc = "Toggle file explorer" })
  end,
})

return M
