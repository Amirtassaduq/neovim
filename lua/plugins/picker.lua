local ok, fzf = pcall(require, "fzf-lua")
if not ok then
  return
end

fzf.setup({
  ui_select = {},
  defaults = {
    formatter = "path.filename_first",
  },
  winopts = {
    height = 0.85,
    width = 0.85,
  },
})

local map = vim.keymap.set
local function picker(lhs, fn, desc)
  map("n", lhs, fn, { desc = desc })
end

-- Files and buffers
picker("<leader><leader>", fzf.files, "Find files")
picker("<C-p>", fzf.files, "Quick open files")
picker("<leader>ff", fzf.files, "Find files")
picker("<leader>fb", fzf.buffers, "Find buffers")
picker("<leader>fr", fzf.oldfiles, "Recent files")
picker("<leader>fl", fzf.blines, "Search lines in buffer")
picker("<leader>fq", fzf.quickfix, "Quickfix list")

-- Search
picker("<leader>/", fzf.live_grep, "Live grep")
picker("<leader>fg", fzf.live_grep, "Live grep")
picker("<leader>fw", fzf.grep_cword, "Grep word under cursor")

-- Neovim / help
picker("<leader>fh", fzf.help_tags, "Help tags")
picker("<leader>fk", fzf.keymaps, "Keymaps")
picker("<leader>fc", fzf.commands, "Commands")

-- Language server
picker("<leader>fd", fzf.diagnostics_document, "Document diagnostics")
picker("<leader>fD", fzf.diagnostics_workspace, "Workspace diagnostics")
picker("<leader>fs", fzf.lsp_document_symbols, "Document symbols")
picker("<leader>fS", fzf.lsp_workspace_symbols, "Workspace symbols")
picker("<leader>fR", fzf.lsp_references, "References")

-- Git
picker("<leader>gg", fzf.git_status, "Git status")
picker("<leader>gC", fzf.git_commits, "Git commits")
picker("<leader>gB", fzf.git_branches, "Git branches")
