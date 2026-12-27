#!/usr/bin/env bash
# Install Neovim's external desktop integration:
#   1. ~/.config/kitty/kitty.conf (from scripts/kitty.conf in this repo)
#   2. ~/.local/share/applications/nvim_nvim.desktop so the dash/application
#      launcher opens Neovim inside kitty instead of gnome-terminal.
#
# Safe to re-run: unchanged files are left alone, and differing files are
# backed up before being replaced. Works without root for the current user.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
KITTY_CONF_SRC="$SCRIPT_DIR/kitty.conf"

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
KITTY_CONF_DST="$CONFIG_HOME/kitty/kitty.conf"
APPS_DIR="$DATA_HOME/applications"
NVIM_DESKTOP="$APPS_DIR/nvim_nvim.desktop"

find_bin() {
  local name="$1"
  shift
  local path
  if path="$(type -P "$name" 2>/dev/null)" && [[ -n "$path" ]]; then
    printf '%s\n' "$path"
    return 0
  fi
  for path in "$@"; do
    if [[ -x "$path" ]]; then
      printf '%s\n' "$path"
      return 0
    fi
  done
  return 1
}

quote_exec_arg() {
  local arg="$1"
  if [[ "$arg" =~ [[:space:]] ]]; then
    arg="${arg//\\/\\\\}"
    arg="${arg//\"/\\\"}"
    printf '"%s"' "$arg"
  else
    printf '%s' "$arg"
  fi
}

backup_file() {
  local dst="$1"
  local backup="${dst}.bak.$(date +%Y%m%d-%H%M%S)"
  cp -a -- "$dst" "$backup"
  printf 'Backed up: %s\n' "$backup"
}

install_if_changed() {
  local src="$1"
  local dst="$2"
  mkdir -p -- "$(dirname -- "$dst")"
  if [[ -f "$dst" ]] && cmp -s -- "$src" "$dst"; then
    printf 'Unchanged: %s\n' "$dst"
    return 0
  fi
  if [[ -e "$dst" && ! -f "$dst" ]]; then
    printf 'Error: %s exists but is not a regular file\n' "$dst" >&2
    return 1
  fi
  if [[ -f "$dst" ]]; then
    backup_file "$dst"
  fi
  install -m 0644 -- "$src" "$dst"
  printf 'Installed: %s\n' "$dst"
}

if [[ ! -f "$KITTY_CONF_SRC" ]]; then
  printf 'Error: kitty config template missing: %s\n' "$KITTY_CONF_SRC" >&2
  exit 1
fi

KITTY_BIN="$(find_bin kitty /usr/local/bin/kitty /usr/bin/kitty /snap/bin/kitty || true)"
if [[ -z "$KITTY_BIN" ]]; then
  printf 'Error: kitty executable not found in PATH or standard locations.\n' >&2
  exit 1
fi

NVIM_BIN="$(find_bin nvim /snap/bin/nvim /usr/local/bin/nvim /usr/bin/nvim || true)"
if [[ -z "$NVIM_BIN" ]]; then
  printf 'Error: nvim executable not found in PATH or standard locations.\n' >&2
  exit 1
fi

ICON="nvim"
for candidate in \
  /snap/nvim/current/usr/share/icons/hicolor/128x128/apps/nvim.png \
  "$HOME"/snap/nvim/current/usr/share/icons/hicolor/128x128/apps/nvim.png \
  /usr/share/icons/hicolor/128x128/apps/nvim.png \
  /usr/share/pixmaps/nvim.png; do
  if [[ -f "$candidate" ]]; then
    ICON="$candidate"
    break
  fi
done

# 1. Kitty configuration
install_if_changed "$KITTY_CONF_SRC" "$KITTY_CONF_DST"

# 2. Dash / application launcher for Neovim inside kitty
TMP_DESKTOP="$(mktemp)"
trap 'rm -f -- "$TMP_DESKTOP"' EXIT
cat > "$TMP_DESKTOP" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=Neovim
GenericName=Text Editor
Comment=Edit text files
Exec=$(quote_exec_arg "$KITTY_BIN") $(quote_exec_arg "$NVIM_BIN") %F
TryExec=$NVIM_BIN
Icon=$ICON
Terminal=false
Categories=Utility;TextEditor;
Keywords=Text;editor;nvim;
MimeType=text/english;text/plain;text/x-makefile;text/x-c++hdr;text/x-c++src;text/x-chdr;text/x-csrc;text/x-java;text/x-moc;text/x-pascal;text/x-tcl;text/x-tex;application/x-shellscript;text/x-c;text/x-c++;
StartupNotify=true
StartupWMClass=kitty
EOF
chmod 0644 "$TMP_DESKTOP"
install_if_changed "$TMP_DESKTOP" "$NVIM_DESKTOP"

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$APPS_DIR" >/dev/null 2>&1 || true
  printf 'Updated desktop database: %s\n' "$APPS_DIR"
fi

printf '\nDone.\n'
printf '  kitty:  %s\n' "$KITTY_BIN"
printf '  nvim:   %s\n' "$NVIM_BIN"
printf '  config: %s\n' "$KITTY_CONF_DST"
printf '  launcher: %s\n' "$NVIM_DESKTOP"
