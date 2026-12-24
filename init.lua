-- Put local helper tools and language servers (inside Neovim's data dir) on PATH.
local site = vim.fs.joinpath(vim.fn.stdpath("data"), "site")
local bin_dirs = {
  vim.fs.joinpath(site, "bin"),
  vim.fs.joinpath(site, "lsp", "lua-language-server", "bin"),
  vim.fs.joinpath(site, "lsp", "node_modules", ".bin"),
}
for i = #bin_dirs, 1, -1 do
  if vim.fn.isdirectory(bin_dirs[i]) == 1 then
    vim.env.PATH = bin_dirs[i] .. ":" .. vim.env.PATH
  end
end

require("options")
require("project")
require("session")
require("plugins")
require("explorer")
require("statusline")
require("plugins.picker")
require("plugins.git")
require("plugins.treesitter")
require("lsp")
require("keymaps")
require("agent")
require("opencode")
require("voice")
require("plugins.whichkey")
