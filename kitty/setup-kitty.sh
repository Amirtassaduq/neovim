#!/usr/bin/env bash
# Install kitty's configuration and desktop launcher from this repo:
#   - ~/.config/kitty/kitty.conf (from kitty/kitty.conf)
#   - ~/.local/share/applications/kitty.desktop (so kitty appears in the dash)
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
KITTY_DESKTOP="$APPS_DIR/kitty.desktop"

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
  printf 'Error: kitty config missing: %s\n' "$KITTY_CONF_SRC" >&2
  exit 1
fi

KITTY_BIN="$(find_bin kitty /usr/local/bin/kitty /usr/bin/kitty /snap/bin/kitty || true)"
if [[ -z "$KITTY_BIN" ]]; then
  printf 'Error: kitty executable not found in PATH or standard locations.\n' >&2
  exit 1
fi

# 1. Kitty configuration
install_if_changed "$KITTY_CONF_SRC" "$KITTY_CONF_DST"

# 2. Dash / application launcher for kitty
TMP_DESKTOP="$(mktemp)"
trap 'rm -f -- "$TMP_DESKTOP"' EXIT
cat > "$TMP_DESKTOP" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=kitty
GenericName=Terminal emulator
Comment=Fast, feature-rich, GPU based terminal
TryExec=$KITTY_BIN
StartupNotify=true
Exec=$(quote_exec_arg "$KITTY_BIN")
Icon=kitty
Categories=System;TerminalEmulator;
X-TerminalArgExec=--
X-TerminalArgTitle=--title
X-TerminalArgAppId=--class
X-TerminalArgDir=--working-directory
X-TerminalArgHold=--hold
EOF
chmod 0644 "$TMP_DESKTOP"
install_if_changed "$TMP_DESKTOP" "$KITTY_DESKTOP"

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$APPS_DIR" >/dev/null 2>&1 || true
  printf 'Updated desktop database: %s\n' "$APPS_DIR"
fi

printf '\nDone.\n'
printf '  kitty:    %s\n' "$KITTY_BIN"
printf '  config:   %s\n' "$KITTY_CONF_DST"
printf '  launcher: %s\n' "$KITTY_DESKTOP"
