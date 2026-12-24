vim.g.mapleader = " "
vim.g.maplocalleader = " "

local opt = vim.opt

-- UI
opt.number = true
opt.relativenumber = true
opt.signcolumn = "yes"
opt.cursorline = true
opt.termguicolors = true
opt.background = "dark"
opt.laststatus = 3
opt.showtabline = 2
opt.showmode = false
opt.cmdheight = 1
opt.winborder = "rounded"
opt.pumheight = 12
opt.pumwidth = 30
opt.mouse = "a"
opt.splitright = true
opt.splitbelow = true

-- Indentation and editing
opt.expandtab = true
opt.shiftwidth = 2
opt.tabstop = 2
opt.softtabstop = 2
opt.smartindent = true
opt.autoindent = true
opt.wrap = false
opt.scrolloff = 8
opt.sidescrolloff = 8
opt.undofile = true
opt.swapfile = false
opt.updatetime = 250
opt.timeoutlen = 300
opt.hidden = true
opt.confirm = true
opt.inccommand = "nosplit"
opt.completeopt = { "menuone", "noselect", "popup" }
opt.shortmess:append("c")
opt.diffopt:append("linematch:60")

-- Search
opt.ignorecase = true
opt.smartcase = true
opt.incsearch = true
opt.hlsearch = true

-- Files and clipboard
opt.fileencoding = "utf-8"
opt.autoread = true
opt.clipboard = "unnamedplus"

-- Use Neovim's bundled colorscheme (available since Nvim 0.13).
pcall(vim.cmd.colorscheme, "catppuccin")

-- Native quality-of-life autocommands
local augroup = vim.api.nvim_create_augroup("UserOptions", { clear = true })

vim.api.nvim_create_autocmd("TextYankPost", {
  group = augroup,
  desc = "Highlight yanked text",
  callback = function()
    vim.hl.on_yank({ timeout = 150 })
  end,
})

vim.api.nvim_create_autocmd("BufReadPost", {
  group = augroup,
  desc = "Restore last cursor position",
  callback = function()
    if vim.bo.buftype ~= "" then
      return
    end
    local mark = vim.api.nvim_buf_get_mark(0, '"')
    local lcount = vim.api.nvim_buf_line_count(0)
    if mark[1] > 0 and mark[1] <= lcount then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})

vim.api.nvim_create_autocmd("VimResized", {
  group = augroup,
  desc = "Equalize splits after resizing",
  callback = function()
    vim.cmd("tabdo wincmd =")
  end,
})
