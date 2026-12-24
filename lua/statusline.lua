-- Native statusline and tabline (no statusline/bufferline plugin needed).
local project = require("project")
local M = {}

-- Number of changed files in the current git repository (staged, unstaged,
-- untracked). Updated asynchronously so it never blocks the statusline.
local git_count = {
  current = nil,
  counts = {},
  pending = {},
}

local function git_root()
  local ok, dir = pcall(project.dir)
  if not ok or type(dir) ~= "string" or dir == "" then
    return nil
  end
  return vim.fs.root(dir, ".git")
end

local function refresh_git_count()
  if vim.fn.executable("git") == 0 then
    git_count.current = nil
    return
  end

  local root = git_root()
  if not root then
    git_count.current = nil
    git_count.counts = {}
    return
  end

  git_count.current = root
  if git_count.pending[root] then
    return
  end

  git_count.pending[root] = true
  vim.system(
    { "git", "-C", root, "status", "--porcelain=v1", "--untracked-files=all" },
    { text = true },
    function(res)
      vim.schedule(function()
        git_count.pending[root] = nil
        if res.code == 0 then
          local count = 0
          for _, line in ipairs(vim.split(res.stdout or "", "\n", { plain = true })) do
            if line ~= "" then
              count = count + 1
            end
          end
          if git_count.counts[root] ~= count then
            git_count.counts[root] = count
            pcall(vim.cmd, "redrawstatus")
          end
        else
          git_count.counts[root] = nil
          pcall(vim.cmd, "redrawstatus")
        end
      end)
    end
  )
end

vim.api.nvim_create_autocmd(
  { "BufEnter", "BufWritePost", "FocusGained", "FileChangedShellPost", "DirChanged", "TermLeave", "VimResume" },
  {
    group = vim.api.nvim_create_augroup("UserGitCount", { clear = true }),
    callback = function()
      vim.schedule(refresh_git_count)
    end,
  }
)

local git_timer = assert(vim.uv.new_timer())
git_timer:start(2000, 2000, vim.schedule_wrap(refresh_git_count))
vim.schedule(refresh_git_count)

local function esc(s)
  return (tostring(s):gsub("%%", "%%%%"))
end

local mode_map = {
  n = { "NORMAL", "IdeaModeNormal" },
  i = { "INSERT", "IdeaModeInsert" },
  v = { "VISUAL", "IdeaModeVisual" },
  V = { "V-LINE", "IdeaModeVisual" },
  ["\22"] = { "V-BLOCK", "IdeaModeVisual" },
  c = { "COMMAND", "IdeaModeCommand" },
  s = { "SELECT", "IdeaModeVisual" },
  S = { "S-LINE", "IdeaModeVisual" },
  t = { "TERMINAL", "IdeaModeTerminal" },
  R = { "REPLACE", "IdeaModeReplace" },
}

-- Catppuccin Mocha palette; fallback colors still work with other themes.
vim.api.nvim_set_hl(0, "IdeaModeNormal", { fg = "#1e1e2e", bg = "#89b4fa", bold = true })
vim.api.nvim_set_hl(0, "IdeaModeInsert", { fg = "#1e1e2e", bg = "#a6e3a1", bold = true })
vim.api.nvim_set_hl(0, "IdeaModeVisual", { fg = "#1e1e2e", bg = "#cba6f7", bold = true })
vim.api.nvim_set_hl(0, "IdeaModeReplace", { fg = "#1e1e2e", bg = "#f38ba8", bold = true })
vim.api.nvim_set_hl(0, "IdeaModeCommand", { fg = "#1e1e2e", bg = "#f9e2af", bold = true })
vim.api.nvim_set_hl(0, "IdeaModeTerminal", { fg = "#1e1e2e", bg = "#94e2d5", bold = true })
vim.api.nvim_set_hl(0, "IdeaStatusFile", { fg = "#cdd6f4", bg = "#313244", bold = true })
vim.api.nvim_set_hl(0, "IdeaStatusInactive", { fg = "#a6adc8", bg = "#313244" })
vim.api.nvim_set_hl(0, "IdeaStatusInfo", { fg = "#a6adc8", bg = "#181825" })
vim.api.nvim_set_hl(0, "IdeaStatusBranch", { fg = "#a6e3a1", bg = "#181825" })
vim.api.nvim_set_hl(0, "IdeaStatusError", { fg = "#f38ba8", bg = "#181825", bold = true })
vim.api.nvim_set_hl(0, "IdeaStatusWarn", { fg = "#f9e2af", bg = "#181825", bold = true })
vim.api.nvim_set_hl(0, "IdeaStatusDiagInfo", { fg = "#89b4fa", bg = "#181825", bold = true })
vim.api.nvim_set_hl(0, "IdeaStatusHint", { fg = "#94e2d5", bg = "#181825", bold = true })
vim.api.nvim_set_hl(0, "IdeaTabActive", { fg = "#cdd6f4", bg = "#313244", bold = true })
vim.api.nvim_set_hl(0, "IdeaTabInactive", { fg = "#6c7086", bg = "#181825" })
vim.api.nvim_set_hl(0, "IdeaTabFill", { fg = "#6c7086", bg = "#181825" })

local function git_branch(buf)
  local head = vim.b[buf].gitsigns_head
  if type(head) == "string" and head ~= "" then
    return head
  end
  return ""
end

function M.render()
  local win = tonumber(vim.g.statusline_winid) or 0
  if win == 0 or not vim.api.nvim_win_is_valid(win) then
    win = vim.api.nvim_get_current_win()
  end
  local buf = vim.api.nvim_win_get_buf(win)
  local active = win == vim.api.nvim_get_current_win()

  local mode_text = ""
  if active then
    local mode = vim.api.nvim_get_mode().mode
    local m = mode_map[mode] or mode_map[mode:sub(1, 1)] or { mode:upper(), "IdeaModeNormal" }
    mode_text = string.format("%%#%s# %s ", m[2], m[1])
  end

  local name = vim.api.nvim_buf_get_name(buf)
  local filename = name == "" and "[No Name]" or vim.fn.fnamemodify(name, ":t")
  if vim.b[buf].opencode_root then
    filename = "opencode"
  elseif vim.bo[buf].filetype == "netrw" then
    filename = "Explorer"
  end
  local modified = vim.bo[buf].modified and " ●" or ""
  local readonly = vim.bo[buf].readonly and " [RO]" or ""

  local file_hl = active and "IdeaStatusFile" or "IdeaStatusInactive"
  local left = string.format(
    "%s%%#%s# %s%s%s ",
    mode_text,
    file_hl,
    esc(filename),
    modified,
    readonly
  )

  local counts = vim.diagnostic.count(buf)
  local err = counts[vim.diagnostic.severity.ERROR] or 0
  local warn = counts[vim.diagnostic.severity.WARN] or 0
  local info = counts[vim.diagnostic.severity.INFO] or 0
  local hint = counts[vim.diagnostic.severity.HINT] or 0
  if err > 0 then
    left = left .. string.format("%%#IdeaStatusError# E %d ", err)
  end
  if warn > 0 then
    left = left .. string.format("%%#IdeaStatusWarn# W %d ", warn)
  end
  if info > 0 then
    left = left .. string.format("%%#IdeaStatusDiagInfo# I %d ", info)
  end
  if hint > 0 then
    left = left .. string.format("%%#IdeaStatusHint# H %d ", hint)
  end

  local right_parts = {}
  local branch = git_branch(buf)
  if branch ~= "" then
    right_parts[#right_parts + 1] = string.format("%%#IdeaStatusBranch#  %s ", esc(branch))
  end

  local changed = git_count.current and git_count.counts[git_count.current] or 0
  if changed > 0 then
    right_parts[#right_parts + 1] = string.format("%%#IdeaStatusWarn#  %d changed ", changed)
  end

  local lsp_names = {}
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
    lsp_names[#lsp_names + 1] = client.name
  end
  if #lsp_names > 0 then
    right_parts[#right_parts + 1] = string.format("%%#IdeaStatusInfo#  LSP: %s ", esc(table.concat(lsp_names, ",")))
  end

  local ft = vim.bo[buf].filetype
  if ft == "" then
    ft = "text"
  end
  local enc = vim.bo[buf].fileencoding
  if enc == "" then
    enc = vim.o.encoding
  end
  local fmt = vim.bo[buf].fileformat
  right_parts[#right_parts + 1] = string.format(
    "%%#IdeaStatusInfo#  %s  %s  %s  %%l:%%c  %%p%%%% ",
    esc(ft),
    esc(enc),
    esc(fmt)
  )

  return left .. "%=" .. table.concat(right_parts)
end

function M.tabline()
  local parts = { "%#IdeaTabFill#" }
  local tabpages = vim.api.nvim_list_tabpages()

  if #tabpages > 1 then
    local current_tab = vim.api.nvim_get_current_tabpage()
    for i, tab in ipairs(tabpages) do
      local ok, label = pcall(vim.api.nvim_tabpage_get_var, tab, "label")
      if not ok or type(label) ~= "string" or label == "" then
        label = i == 1 and "Code" or ("Code " .. i)
      end
      local hl = tab == current_tab and "IdeaTabActive" or "IdeaTabInactive"
      parts[#parts + 1] = string.format("%%#%s# %%%dT %s %%T%%#IdeaTabFill# ", hl, i, esc(label))
    end
    parts[#parts + 1] = " "
  end

  local current = vim.api.nvim_get_current_buf()

  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buflisted and vim.bo[buf].buftype == "" then
      local active = buf == current
      local hl = active and "IdeaTabActive" or "IdeaTabInactive"
      local name = vim.api.nvim_buf_get_name(buf)
      local label = name == "" and "[No Name]" or vim.fn.fnamemodify(name, ":t")
      local modified = vim.bo[buf].modified and " ●" or ""
      parts[#parts + 1] = string.format("%%#%s# %s%s %%#IdeaTabFill# ", hl, esc(label), modified)
    end
  end

  return table.concat(parts)
end

_G.IdeaStatusline = M.render
_G.IdeaTabline = M.tabline

vim.o.statusline = "%!v:lua.IdeaStatusline()"
vim.o.tabline = "%!v:lua.IdeaTabline()"

return M
