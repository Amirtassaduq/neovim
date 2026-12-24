local ok, wk = pcall(require, "which-key")
if not ok then
  return
end

wk.setup({
  preset = "classic",
  delay = 200,
  win = {
    border = "rounded",
  },
  spec = {
    { "<leader>f", group = "Find" },
    { "<leader>g", group = "Git" },
    { "<leader>h", group = "Git hunks" },
    { "<leader>c", group = "Code / LSP" },
    { "<leader>b", group = "Buffers" },
    { "<leader>s", group = "Splits" },
    { "<leader>t", group = "Terminal" },
    { "<leader>u", group = "Toggles" },
    { "<leader>a", group = "Agent" },
    { "<leader>y", group = "Copy reference" },
  },
})
