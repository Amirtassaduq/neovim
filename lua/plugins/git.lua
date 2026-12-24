local ok, gitsigns = pcall(require, "gitsigns")
if not ok then
  return
end

gitsigns.setup({
  signs = {
    add = { text = "▎" },
    change = { text = "▎" },
    delete = { text = "▸" },
    topdelete = { text = "▴" },
    changedelete = { text = "▎" },
    untracked = { text = "▎" },
  },
  signcolumn = true,
  current_line_blame = false,
  preview_config = { border = "rounded" },
  on_attach = function(bufnr)
    local function map(mode, lhs, rhs, desc)
      vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = desc })
    end

    map("n", "]c", function()
      if vim.wo.diff then
        vim.cmd("normal! ]c")
      else
        gitsigns.nav_hunk("next")
      end
    end, "Next git hunk")

    map("n", "[c", function()
      if vim.wo.diff then
        vim.cmd("normal! [c")
      else
        gitsigns.nav_hunk("prev")
      end
    end, "Previous git hunk")

    map("n", "<leader>hs", gitsigns.stage_hunk, "Stage hunk")
    map("n", "<leader>hr", gitsigns.reset_hunk, "Reset hunk")
    map("v", "<leader>hs", function()
      gitsigns.stage_hunk({ vim.fn.line("."), vim.fn.line("v") })
    end, "Stage selected lines")
    map("v", "<leader>hr", function()
      gitsigns.reset_hunk({ vim.fn.line("."), vim.fn.line("v") })
    end, "Reset selected lines")
    map("n", "<leader>hS", gitsigns.stage_buffer, "Stage buffer")
    map("n", "<leader>hR", gitsigns.reset_buffer, "Reset buffer")
    map("n", "<leader>hu", gitsigns.undo_stage_hunk, "Undo stage hunk")
    map("n", "<leader>hp", gitsigns.preview_hunk, "Preview hunk")
    map("n", "<leader>hb", function()
      gitsigns.toggle_current_line_blame()
    end, "Toggle git line blame")
    map("n", "<leader>hd", gitsigns.diffthis, "Diff current file")
    map("n", "<leader>hD", function()
      gitsigns.diffthis("~")
    end, "Diff against last commit")
    map("n", "<leader>hq", function()
      gitsigns.setqflist("all")
    end, "List hunks in quickfix")
  end,
})
