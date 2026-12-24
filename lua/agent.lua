-- Agent workflow helpers:
-- auto-reload files edited outside Neovim and copy file:line references
-- for pasting into prompts. opencode itself lives in lua/opencode.lua.
local map = vim.keymap.set

-- 1. Reload files changed on disk, even while Neovim is not focused.
--    Unmodified buffers reload silently; unsaved edits keep Neovim's prompt.
vim.o.autoread = true

local group = vim.api.nvim_create_augroup("UserAgent", { clear = true })

vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter", "CursorHold", "TermLeave", "TermClose" }, {
  group = group,
  callback = function()
    if vim.fn.getcmdwintype() == "" then
      vim.cmd("checktime")
    end
  end,
})

vim.api.nvim_create_autocmd("FileChangedShellPost", {
  group = group,
  callback = function(ev)
    vim.notify("Reloaded (changed on disk): " .. vim.fn.fnamemodify(ev.file, ":."), vim.log.levels.INFO)
  end,
})

-- Poll once a second in Normal mode so edits show up without refocusing.
local timer = assert(vim.uv.new_timer())
timer:start(1000, 1000, vim.schedule_wrap(function()
  if vim.api.nvim_get_mode().mode == "n" and vim.fn.getcmdwintype() == "" then
    pcall(vim.cmd.checktime)
  end
end))

-- 2. Copy a reference to paste into the agent's prompt: path:line or path:start-end.
local function copy_ref(text)
  vim.fn.setreg("+", text)
  vim.notify("Copied: " .. text)
end

map("n", "<leader>yr", function()
  copy_ref(vim.fn.expand("%:.") .. ":" .. vim.fn.line("."))
end, { desc = "Copy file:line reference" })

map("v", "<leader>yr", function()
  local a, b = vim.fn.line("v"), vim.fn.line(".")
  if a > b then
    a, b = b, a
  end
  vim.cmd("normal! \27") -- leave visual mode
  copy_ref(vim.fn.expand("%:.") .. ":" .. a .. "-" .. b)
end, { desc = "Copy file:range reference" })

map("n", "<leader>yf", function()
  copy_ref(vim.fn.expand("%:."))
end, { desc = "Copy file path" })

return { _reload_timer = timer }
