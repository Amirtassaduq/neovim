local ok, ts = pcall(require, "nvim-treesitter")
if not ok then
  return
end

local install_dir = vim.fs.joinpath(vim.fn.stdpath("data"), "site")
ts.setup({ install_dir = install_dir })

local parsers = {
  "lua",
  "vim",
  "vimdoc",
  "query",
  "markdown",
  "markdown_inline",
  "c",
  "cpp",
  "python",
  "javascript",
  "typescript",
  "tsx",
  "json",
  "yaml",
  "toml",
  "bash",
  "html",
  "css",
  "rust",
  "go",
  "java",
  "diff",
}

local installed = {}
for _, lang in ipairs(ts.get_installed("parsers") or {}) do
  installed[lang] = true
end

local missing = {}
for _, lang in ipairs(parsers) do
  if not installed[lang] then
    missing[#missing + 1] = lang
  end
end

if #missing > 0 and vim.fn.executable("tree-sitter") == 1 then
  vim.schedule(function()
    local ok_install, err = pcall(ts.install, missing)
    if not ok_install then
      vim.notify("Treesitter parser install failed: " .. tostring(err), vim.log.levels.WARN)
    end
  end)
end

-- Use Neovim's native Treesitter highlighting and folding.
local augroup = vim.api.nvim_create_augroup("UserTreesitter", { clear = true })

vim.api.nvim_create_autocmd("FileType", {
  group = augroup,
  desc = "Start native Treesitter highlighting and folding",
  callback = function(ev)
    local filetype = vim.bo[ev.buf].filetype
    if filetype == "" then
      return
    end

    local lang = vim.treesitter.language.get_lang(filetype) or filetype
    local ok_add, loaded = pcall(vim.treesitter.language.add, lang)
    if not ok_add or not loaded then
      return
    end

    pcall(vim.treesitter.start, ev.buf, lang)

    vim.opt_local.foldmethod = "expr"
    vim.opt_local.foldexpr = "v:lua.vim.treesitter.foldexpr()"
    vim.opt_local.foldlevel = 99
  end,
})
