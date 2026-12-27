# Neovim IDE config

A VSCode-like IDE setup that keeps Neovim's modal editing and uses Neovim 0.13's
native features wherever possible.

## What's inside

- **Options:** `lua/options.lua` (UI, indentation, search, clipboard, native
  Catppuccin colorscheme, yank highlight, cursor restore, resize autocommands)
- **Sessions:** `lua/session.lua` (per-directory workspace restore on startup;
  first launch shows a blank buffer instead of netrw, later launches restore
  last open buffers/layout; launching with no arguments from `~` or `/` shows a
  recent-projects picker built from saved sessions; `Esc` closes the picker
  and leaves a blank buffer)
- **Keymaps:** `lua/keymaps.lua` (global IDE keymaps, smart Tab/Enter completion,
  native terminal toggle)
- **Agent:** `lua/agent.lua` + `lua/opencode.lua` (auto-reload of files
  edited on disk, copy `path:line` references, opencode workspace views:
  full tab / right split / bottom panel / float)
- **LSP:** `lua/lsp.lua` (native `vim.lsp.config` / `vim.lsp.enable`, native
  completion via `vim.lsp.completion`, diagnostics, inlay hints, code lens,
  format-on-save toggle)
- **Explorer:** `lua/explorer.lua` (native netrw tree sidebar on the right; toggle/focus behavior)
- **Statusline/tabline:** `lua/statusline.lua` (native `statusline`/`tabline`,
  buffer tabs, diagnostics, git branch, LSP clients, file info)
- **Plugins:** declared in `lua/plugins/init.lua` and managed by native
  `vim.pack`:
  - `fzf-lua` (existing plugin; fuzzy files/buffers/grep/git/diagnostics)
  - `gitsigns.nvim` (git gutter, hunk actions, blame)
  - `nvim-treesitter` main branch (parser/query installation; highlighting and
    folding use native `vim.treesitter`)

## System integration (kitty + desktop launcher)

External terminal/desktop setup lives in this repo and can be re-applied after
a fresh install (or just click/run the executable scripts from a file manager):

- `kitty/kitty.conf` — kitty terminal preferences (`Fira Code` 11pt, no
  ligatures, hidden window decorations; install the Fira Code font if needed)
- `kitty/setup-kitty.sh` — creates/updates:
  - `~/.config/kitty/kitty.conf`
  - `~/.local/share/applications/kitty.desktop` (kitty launcher in the dash)
- `scripts/setup-system-integration.sh` — runs the kitty setup, then creates:
  - `~/.local/share/applications/nvim_nvim.desktop`, which makes the Neovim
    dash/application icon launch inside kitty (`Terminal=false`,
    `Exec=<kitty> <nvim> %F`)

Run kitty-only setup:

```sh
./kitty/setup-kitty.sh
```

Or set up kitty + the Neovim dash launcher in one go:

```sh
./scripts/setup-system-integration.sh
```

The scripts auto-detect `kitty` and `nvim` (including `/snap/bin/nvim`),
respect `XDG_CONFIG_HOME` / `XDG_DATA_HOME`, refresh the desktop database,
and are idempotent: unchanged files stay untouched, differing files are backed
up as `*.bak.YYYYMMDD-HHMMSS` before being replaced.

## Keymaps

Leader is `Space`.

### Files, search, buffers, terminal

| Key | Action |
| --- | --- |
| `<leader>w` / `<C-s>` | Save (normal/visual; insert `<C-s>` remains native signature help) |
| `<leader>q` | Quit window |
| `<leader>Q` | Quit Neovim |
| `<Esc>` | Clear search highlight |
| `<leader>e` / `<leader>E` | Right sidebar explorer: opens if closed, focuses if unfocused, closes if focused / focus explorer |
| `<leader><leader>` or `<C-p>` | Find files |
| `<leader>ff` | Find files |
| `<leader>fg` or `<leader>/` | Live grep |
| `<leader>fw` | Grep word under cursor |
| `<leader>fb` | Find buffers |
| `<leader>fr` | Recent files |
| `<leader>fl` | Search lines in current buffer |
| `<leader>fq` | Quickfix list |
| `<leader>fh` / `<leader>fk` / `<leader>fc` | Help tags / keymaps / commands |
| `<leader>bn` / `<leader>bp` / `<leader>bd` | Next / previous / delete buffer |
| `]b` / `[b` | Native next / previous buffer |
| `<leader>tt` | Toggle terminal (native `:terminal`) |
| `<Esc>` or `<C-o>` in terminal | Leave terminal mode |

### Agent (opencode)

Files edited by opencode reload automatically when Neovim regains focus and
once a second in Normal mode. One opencode session is kept alive across views;
the first open uses the full tab. Explorer and opencode use the project
directory (git root / current file directory / cwd) instead of an unrelated cwd.

| Key | Action |
| --- | --- |
| `<leader>ao` / `Alt+o` | Toggle opencode in its last-used view (first open: full tab) |
| `<leader>at` | opencode in its own full tab |
| `<leader>av` | opencode in a 35% right split |
| `<leader>ab` | opencode in the bottom panel |
| `<leader>af` | opencode in a centered floating window |
| `<leader>yr` | Copy `path:line` reference (Visual: `path:start-end`) |
| `<leader>yf` | Copy current file path |

`<Esc>` goes to opencode, `<C-o>` leaves Terminal mode. The `:Opencode`
command accepts `tab`, `split`, `bottom`, or `float` (no argument toggles the
last view).

### Windows and splits

| Key | Action |
| --- | --- |
| `<C-h>` `<C-j>` `<C-k>` `<C-l>` | Focus window left/down/up/right |
| `<C-w>...` | Native window commands still work |
| `<C-\>` or `<leader>sv` | Vertical split |
| `<leader>sh` | Horizontal split |
| `<leader>sx` / `<leader>se` | Close split / equalize splits |

### Code / LSP

Buffer-local once a language server attaches:

| Key | Action |
| --- | --- |
| `gd` / `gD` | Go to definition / declaration |
| `K` | Hover docs (native default) |
| `gra` / `<leader>ca` | Code action (normal/visual) |
| `grn` / `grr` / `gri` / `grt` | Native rename / references / implementation / type definition |
| `<leader>rn` | Rename symbol |
| `<leader>cf` | Format buffer |
| `<leader>cd` | Show diagnostics for current line |
| `[d` / `]d` | Native previous / next diagnostic |
| `<leader>ci` | Toggle inlay hints |
| `<leader>cl` / `<leader>cs` | Run code lens / signature help |
| `<leader>cR` | Restart LSP clients |
| `<leader>uf` | Toggle format on save |
| `<leader>fs` / `<leader>fS` / `<leader>fR` | Document symbols / workspace symbols / references |
| `<leader>fd` / `<leader>fD` | Document / workspace diagnostics picker |
| `<leader>fD` | Workspace diagnostics |
| `gc` | Native comment toggle |
| `Tab` / `S-Tab` / `Enter` / `<C-space>` | Completion select/accept/trigger; snippet jump; indent |

### Git

| Key | Action |
| --- | --- |
| `]c` / `[c` | Next / previous hunk |
| `<leader>hs` / `<leader>hr` | Stage / reset hunk (visual mode stages/resets selection) |
| `<leader>hS` / `<leader>hR` | Stage / reset buffer |
| `<leader>hu` / `<leader>hp` | Undo stage hunk / preview hunk |
| `<leader>hb` | Toggle current-line blame |
| `<leader>hd` / `<leader>hD` | Diff file / diff against last commit |
| `<leader>hq` | List hunks in quickfix |
| `<leader>gg` | Git status picker |
| `<leader>gC` | Git commits picker |
| `<leader>gB` | Git branches picker |

## Language servers

Configured natively in `lua/lsp.lua` and enabled automatically when their
executable is found:

- `lua_ls` (`lua-language-server`)
- `pyright` (`pyright-langserver`)
- `ts_ls` (`typescript-language-server`)
- `html`, `cssls`, `jsonls` (`vscode-*-language-server`)
- `yamlls` (`yaml-language-server`)
- `bashls` (`bash-language-server`)
- `clangd`, `gopls`, `rust_analyzer`, `marksman` (enable once installed)

Already installed under `~/.local/share/nvim/site/lsp`:

- `lua-language-server` 3.19.4
- Node LSPs via local npm prefix: `pyright`, `typescript-language-server`,
  `typescript`, `vscode-langservers-extracted`, `bash-language-server`,
  `yaml-language-server`

Install any remaining system servers with your package manager, e.g.:

```sh
# Debian/Ubuntu examples
sudo apt install clangd golang-go rust-analyzer
# or
npm install -g pyright typescript typescript-language-server vscode-langservers-extracted bash-language-server yaml-language-server
```

Helper tools installed under `~/.local/share/nvim/site/bin`:

- `fzf` 0.76.0 (for fzf-lua)
- `rg` 16.0.0 (ripgrep, used by fzf-lua live grep)
- `tree-sitter` 0.27.3 (CLI used by nvim-treesitter to build parsers)
- Treesitter parsers installed in `~/.local/share/nvim/site/parser`:
  `lua`, `vim`, `vimdoc`, `query`, `markdown`, `markdown_inline`, `c`, `cpp`,
  `python`, `javascript`, `typescript`, `tsx`, `json`, `yaml`, `toml`, `bash`,
  `html`, `css`, `rust`, `go`, `java`, `diff`

## Useful commands

- `:checkhealth` / `:checkhealth vim.lsp` — diagnostics
- `:lsp restart [name]` — restart language server(s)
- `:Explorer` — toggle file explorer
- `:packupdate` — update plugins managed by `vim.pack`
- `:TSInstall <lang>` / `:TSUpdate` — manage Treesitter parsers
- `:Gitsigns` commands available (e.g. `:Gitsigns preview_hunk`)
