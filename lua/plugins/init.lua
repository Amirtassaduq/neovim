local ok, err = pcall(vim.pack.add, {
  { src = "https://github.com/ibhagwan/fzf-lua" },
  { src = "https://github.com/lewis6991/gitsigns.nvim" },
  { src = "https://github.com/nvim-treesitter/nvim-treesitter", version = "main" },
  { src = "https://github.com/folke/which-key.nvim" },
}, { confirm = false })

if not ok then
  vim.notify("vim.pack.add failed: " .. tostring(err), vim.log.levels.ERROR)
end
