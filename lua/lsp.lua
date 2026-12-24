-- Native LSP setup using vim.lsp.config / vim.lsp.enable (no lspconfig plugin).
local augroup = vim.api.nvim_create_augroup("UserLsp", { clear = true })

vim.g.autoformat = true

local capabilities = vim.lsp.protocol.make_client_capabilities()
if capabilities.textDocument and capabilities.textDocument.completion then
  capabilities.textDocument.completion.completionItem = capabilities.textDocument.completion.completionItem or {}
  capabilities.textDocument.completion.completionItem.snippetSupport = true
end

vim.lsp.config("*", {
  capabilities = capabilities,
})

vim.diagnostic.config({
  virtual_text = {
    spacing = 4,
    source = "if_many",
    prefix = "●",
  },
  signs = true,
  underline = true,
  update_in_insert = false,
  severity_sort = true,
  float = {
    border = "rounded",
    source = true,
  },
  jump = {
    wrap = true,
  },
})

local servers = {
  lua_ls = {
    cmd = { "lua-language-server" },
    filetypes = { "lua" },
    root_markers = { { ".luarc.json", ".luarc.jsonc", ".stylua.toml", "stylua.toml", ".luacheckrc", "selene.toml" }, ".git" },
    settings = {
      Lua = {
        runtime = { version = "LuaJIT" },
        diagnostics = { globals = { "vim" } },
        workspace = { checkThirdParty = false },
        telemetry = { enable = false },
        hint = { enable = true },
        format = { enable = true },
      },
    },
  },
  pyright = {
    cmd = { "pyright-langserver", "--stdio" },
    filetypes = { "python" },
    root_markers = { "pyproject.toml", "setup.py", "setup.cfg", "requirements.txt", "Pipfile", "pyrightconfig.json", ".git" },
    settings = {
      python = {
        analysis = {
          autoSearchPaths = true,
          useLibraryCodeForTypes = true,
          diagnosticMode = "openFilesOnly",
          typeCheckingMode = "basic",
        },
      },
    },
  },
  ts_ls = {
    cmd = { "typescript-language-server", "--stdio" },
    filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
    root_markers = { "tsconfig.json", "jsconfig.json", "package.json", ".git" },
    init_options = {
      hostInfo = "neovim",
    },
  },
  html = {
    cmd = { "vscode-html-language-server", "--stdio" },
    filetypes = { "html" },
    root_markers = { "package.json", ".git" },
  },
  cssls = {
    cmd = { "vscode-css-language-server", "--stdio" },
    filetypes = { "css", "scss", "less" },
    root_markers = { "package.json", ".git" },
  },
  jsonls = {
    cmd = { "vscode-json-language-server", "--stdio" },
    filetypes = { "json", "jsonc" },
    root_markers = { ".git" },
  },
  yamlls = {
    cmd = { "yaml-language-server", "--stdio" },
    filetypes = { "yaml", "yaml.docker-compose", "yaml.github" },
    root_markers = { ".git" },
    settings = {
      yaml = {
        schemaStore = { enable = true, url = "https://www.schemastore.org/api/json/catalog.json" },
        validate = true,
      },
    },
  },
  bashls = {
    cmd = { "bash-language-server", "start" },
    filetypes = { "sh", "bash", "zsh" },
    root_markers = { ".git" },
  },
  clangd = {
    cmd = { "clangd", "--background-index", "--clang-tidy", "--header-insertion=iwyu", "--completion-style=detailed" },
    filetypes = { "c", "cpp", "objc", "objcpp", "cuda" },
    root_markers = { "compile_commands.json", "compile_flags.txt", ".clangd", ".git" },
  },
  gopls = {
    cmd = { "gopls" },
    filetypes = { "go", "gomod", "gowork", "gotmpl" },
    root_markers = { "go.work", "go.mod", ".git" },
    settings = {
      gopls = {
        hints = {
          assignVariableTypes = true,
          compositeLiteralFields = true,
          constantValues = true,
          functionTypeParameters = true,
          parameterNames = true,
          rangeVariableTypes = true,
        },
      },
    },
  },
  rust_analyzer = {
    cmd = { "rust-analyzer" },
    filetypes = { "rust" },
    root_markers = { "Cargo.toml", "rust-project.json", ".git" },
    settings = {
      ["rust-analyzer"] = {
        checkOnSave = true,
        cargo = { allFeatures = true },
      },
    },
  },
  marksman = {
    cmd = { "marksman", "server" },
    filetypes = { "markdown" },
    root_markers = { ".markdownlint.json", ".git" },
  },
}

local enabled = {}
for name, cfg in pairs(servers) do
  vim.lsp.config(name, cfg)
  local cmd = cfg.cmd and cfg.cmd[1]
  if not cmd or vim.fn.executable(cmd) == 1 then
    enabled[#enabled + 1] = name
  end
end
if #enabled > 0 then
  vim.lsp.enable(enabled)
end

vim.api.nvim_create_autocmd("LspAttach", {
  group = augroup,
  desc = "Configure LSP features and buffer keymaps",
  callback = function(ev)
    local client = vim.lsp.get_client_by_id(ev.data.client_id)
    if not client then
      return
    end
    local bufnr = ev.buf

    if client:supports_method("textDocument/completion", bufnr) then
      local provider = client.server_capabilities.completionProvider
      if provider then
        local chars = {}
        for _, c in ipairs(provider.triggerCharacters or {}) do
          chars[c] = true
        end
        for c in ("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"):gmatch(".") do
          chars[c] = true
        end
        provider.triggerCharacters = vim.tbl_keys(chars)
      end
      vim.lsp.completion.enable(true, client.id, bufnr, { autotrigger = true })
    end

    if client:supports_method("textDocument/inlayHint", bufnr) then
      vim.lsp.inlay_hint.enable(true, { bufnr = bufnr })
    end

    if client:supports_method("textDocument/codeLens", bufnr) then
      vim.lsp.codelens.enable(true, { bufnr = bufnr })
    end

    local function map(mode, lhs, rhs, desc)
      vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = desc })
    end

    map("n", "gd", vim.lsp.buf.definition, "Go to definition")
    map("n", "gD", vim.lsp.buf.declaration, "Go to declaration")
    map("n", "<leader>ca", vim.lsp.buf.code_action, "Code action")
    map("v", "<leader>ca", vim.lsp.buf.code_action, "Code action")
    map("n", "<leader>rn", vim.lsp.buf.rename, "Rename symbol")
    map("n", "<leader>cf", function()
      vim.lsp.buf.format({ async = true })
    end, "Format buffer")
    map("n", "<leader>ci", function()
      local enabled_hints = vim.lsp.inlay_hint.is_enabled({ bufnr = bufnr })
      vim.lsp.inlay_hint.enable(not enabled_hints, { bufnr = bufnr })
    end, "Toggle inlay hints")
    map("n", "<leader>cl", vim.lsp.codelens.run, "Run code lens")
    map("n", "<leader>cs", vim.lsp.buf.signature_help, "Signature help")
  end,
})

vim.keymap.set("n", "<leader>cR", "<cmd>lsp restart<cr>", { desc = "Restart LSP clients" })
vim.keymap.set("n", "<leader>uf", function()
  vim.g.autoformat = not vim.g.autoformat
  vim.notify("Format on save: " .. (vim.g.autoformat and "on" or "off"))
end, { desc = "Toggle format on save" })

-- Format on save when an attached server supports it and the buffer is small enough.
vim.api.nvim_create_autocmd("BufWritePre", {
  group = augroup,
  desc = "Auto-format with LSP on save",
  callback = function(ev)
    if not vim.g.autoformat then
      return
    end
    if vim.bo[ev.buf].buftype ~= "" then
      return
    end
    if vim.api.nvim_buf_line_count(ev.buf) > 10000 then
      return
    end
    for _, client in ipairs(vim.lsp.get_clients({ bufnr = ev.buf })) do
      if client:supports_method("textDocument/formatting", ev.buf) then
        pcall(vim.lsp.buf.format, { bufnr = ev.buf, async = false, timeout_ms = 2000 })
        return
      end
    end
  end,
})
