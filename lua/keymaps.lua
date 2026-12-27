local map = vim.keymap.set

-- Original starter keymaps
map("n", "<leader>w", "<cmd>write<cr>", { desc = "Save file" })
map("n", "<leader>q", "<cmd>quit<cr>", { desc = "Quit window" })
map("n", "<esc>", "<cmd>nohlsearch<cr>", { desc = "Clear search highlight" })

-- VSCode-like save/quit shortcuts (insert <C-s> is native signature help)
map({ "n", "v" }, "<C-s>", "<cmd>write<cr>", { desc = "Save file" })
map("n", "<leader>Q", "<cmd>qa<cr>", { desc = "Quit Neovim" })
map("n", "<leader>R", "<cmd>restart!<cr>", { desc = "Restart Neovim (fresh process)" })

-- Diagnostics
map("n", "<leader>cd", function()
  vim.diagnostic.open_float({ border = "rounded", scope = "line" })
end, { desc = "Show line diagnostics" })

-- Buffers (native ]b / [b also work)
map("n", "<leader>bn", "<cmd>bnext<cr>", { desc = "Next buffer" })
map("n", "<leader>bp", "<cmd>bprevious<cr>", { desc = "Previous buffer" })
map("n", "<leader>bd", "<cmd>bdelete<cr>", { desc = "Delete buffer" })

-- Splits and window navigation
map("n", "<C-h>", "<C-w>h", { desc = "Focus window left" })
map("n", "<C-j>", "<C-w>j", { desc = "Focus window below" })
map("n", "<C-k>", "<C-w>k", { desc = "Focus window above" })
map("n", "<C-l>", "<C-w>l", { desc = "Focus window right" })
map("n", "<C-\\>", "<cmd>vsplit<cr>", { desc = "Split vertically" })
map("n", "<leader>sh", "<cmd>split<cr>", { desc = "Split horizontally" })
map("n", "<leader>sv", "<cmd>vsplit<cr>", { desc = "Split vertically" })
map("n", "<leader>sx", "<cmd>close<cr>", { desc = "Close split" })
map("n", "<leader>se", "<C-w>=", { desc = "Equalize splits" })

-- Smart Tab for completion, snippets, and indentation
map("i", "<Tab>", function()
  if vim.fn.pumvisible() == 1 then
    return "<C-n>"
  end
  if vim.snippet.active({ direction = 1 }) then
    return "<Cmd>lua vim.snippet.jump(1)<CR>"
  end
  return "<Tab>"
end, { expr = true, silent = true, replace_keycodes = true, desc = "Next completion / snippet / indent" })

map("i", "<S-Tab>", function()
  if vim.fn.pumvisible() == 1 then
    return "<C-p>"
  end
  if vim.snippet.active({ direction = -1 }) then
    return "<Cmd>lua vim.snippet.jump(-1)<CR>"
  end
  return "<S-Tab>"
end, { expr = true, silent = true, replace_keycodes = true, desc = "Previous completion / snippet / outdent" })

map("i", "<CR>", function()
  if vim.fn.pumvisible() == 1 and vim.fn.complete_info().selected ~= -1 then
    return "<C-y>"
  end
  return "<CR>"
end, { expr = true, silent = true, replace_keycodes = true, desc = "Accept completion or newline" })

map("i", "<C-space>", function()
  vim.lsp.completion.get()
end, { desc = "Trigger LSP completion" })

-- Native terminal integration (stateful so it never collides with the
-- opencode terminal split; remembers height across hide/show)
local term = { buf = nil, win = nil, height = 12 }

local function toggle_terminal()
  if term.win and vim.api.nvim_win_is_valid(term.win) then
    if vim.api.nvim_get_current_win() ~= term.win then
      vim.api.nvim_set_current_win(term.win)
      return vim.cmd("startinsert")
    end
    term.height = vim.api.nvim_win_get_height(term.win)
    if #vim.api.nvim_tabpage_list_wins(0) == 1 then
      -- Cannot hide the last window: show an empty buffer in its place.
      vim.cmd("enew")
    else
      vim.api.nvim_win_hide(term.win)
    end
    term.win = nil
    return
  end

  if term.buf and not vim.api.nvim_buf_is_valid(term.buf) then
    term.buf = nil
  end

  vim.cmd("botright " .. term.height .. "split")
  term.win = vim.api.nvim_get_current_win()
  vim.wo[term.win].winfixheight = true
  if term.buf then
    vim.api.nvim_win_set_buf(term.win, term.buf)
  else
    vim.cmd("terminal")
    term.buf = vim.api.nvim_get_current_buf()
    vim.bo[term.buf].buflisted = false
    vim.keymap.set("n", "q", toggle_terminal, { buffer = term.buf, desc = "Hide terminal" })
  end
  vim.cmd("startinsert")
end

local function leave_terminal()
  local ok, voice = pcall(require, "voice")
  if ok and voice.cancel and voice.cancel() then
    return
  end
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<C-\\><C-n>", true, false, true), "n", false)
end

map("n", "<leader>tt", toggle_terminal, { desc = "Toggle terminal" })
map("t", "<Esc>", leave_terminal, { desc = "Leave terminal mode" })
map("t", "<C-o>", "<C-\\><C-n>", { desc = "Leave terminal mode" })

vim.api.nvim_create_autocmd("TermOpen", {
  desc = "Configure terminal buffers",
  callback = function(ev)
    vim.bo[ev.buf].buflisted = false
    vim.keymap.set("t", "<Esc>", leave_terminal, { buffer = ev.buf, desc = "Leave terminal mode" })
    vim.keymap.set("t", "<C-o>", "<C-\\><C-n>", { buffer = ev.buf, desc = "Leave terminal mode" })
  end,
})
