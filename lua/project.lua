-- Project/working directory helpers shared by the explorer and opencode.
-- Keeps tools rooted in the project instead of an unrelated (or "/") cwd.
local M = {}

local function is_dir(path)
  return type(path) == "string" and path ~= "" and vim.fn.isdirectory(path) == 1
end

local function normalize_dir(path)
  local dir = vim.fs.normalize(path)
  local trimmed = dir:gsub("/+$", "")
  if trimmed == "" then
    return "/"
  end
  return trimmed
end

--- Directory for the current project / buffer.
---@return string
function M.dir()
  local buf = vim.api.nvim_get_current_buf()
  local ft = vim.bo[buf].filetype
  local name = vim.api.nvim_buf_get_name(buf)

  -- Buffer explicitly tagged by opencode (its terminal buffer)
  local opencode_root = vim.b[buf].opencode_root
  if is_dir(opencode_root) then
    return normalize_dir(opencode_root)
  end

  -- netrw tree listing or a directory buffer
  if ft == "netrw" then
    local cur = vim.b[buf].netrw_curdir
    if is_dir(cur) then
      return normalize_dir(cur)
    end
    if name:match("NetrwTreeListing$") then
      local dir = vim.fs.dirname(name)
      if is_dir(dir) then
        return normalize_dir(dir)
      end
    end
  end
  if ft == "directory" and is_dir(normalize_dir(name)) then
    return normalize_dir(name)
  end

  -- Regular file: nearest git root, else its directory
  if vim.bo[buf].buftype == "" and name ~= "" then
    local path = vim.fn.fnamemodify(name, ":p")
    local dir = vim.fs.dirname(path)
    if is_dir(dir) then
      local root = vim.fs.root(dir, ".git")
      if is_dir(root) then
        return normalize_dir(root)
      end
      return normalize_dir(dir)
    end
  end

  local cwd = normalize_dir(vim.fn.getcwd())
  if cwd ~= "/" then
    return cwd
  end
  local home = normalize_dir(vim.fn.expand("~"))
  if is_dir(home) then
    return home
  end
  return cwd
end

-- `nvim <dir>`: cd into the directory argument so :pwd, explorer, opencode and
-- pickers all agree on the project. Also normalize an unrelated "/" launcher cwd.
vim.api.nvim_create_autocmd("VimEnter", {
  group = vim.api.nvim_create_augroup("UserProject", { clear = true }),
  callback = function()
    if vim.fn.argc() == 1 then
      local arg = vim.fn.argv(0)
      if vim.fn.isdirectory(arg) == 1 then
        pcall(vim.fn.chdir, vim.fn.fnamemodify(arg, ":p"))
      end
    end
    if vim.fn.getcwd() == "/" then
      local dir = M.dir()
      if dir ~= "/" then
        pcall(vim.fn.chdir, dir)
      end
    end
  end,
})

return M
