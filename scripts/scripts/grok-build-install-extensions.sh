#!/usr/bin/env bash
# Applies the Grok Build extension inventory through the shared editor synchronizer.
set -euo pipefail

DOTFILES_DIR="${DOTFILES_DIR:-$HOME/dotfiles}"
EXTENSIONS_FILE="${EXTENSIONS_FILE:-$DOTFILES_DIR/grok-build/grok-build-extensions.txt}"

# The renamed desktop app retains the Cursor CLI for compatibility.
if command -v grok-build > /dev/null 2>&1; then
  editor_cli=grok-build
elif command -v cursor > /dev/null 2>&1; then
  editor_cli=cursor
else
  printf 'Grok Build desktop CLI not found. Install grok-build-app and open a new terminal.\n' >&2
  exit 1
fi

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
EDITOR_CLI="${editor_cli}" EDITOR_NAME="Grok Build" EXTENSIONS_FILE="${EXTENSIONS_FILE}" \
  bash "${script_dir}/vscodium-install-extensions.sh"
