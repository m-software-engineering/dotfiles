#!/bin/bash
# Starts Context7 with a Keychain credential scoped to the MCP consumer.
set -euo pipefail

keychain_helper="${HOME}/.local/bin/m-config-keychain"
if [[ ! -x "${keychain_helper}" ]]; then
  printf 'Context7: run the dotfiles installer to set up the macOS Keychain helper.\n' >&2
  exit 1
fi

# GUI clients may inherit a smaller PATH than a login shell. Run from the
# user's home so the launching project's Node and npm settings do not apply.
export PATH="${PATH}:${HOME}/.local/bin:/opt/homebrew/bin:/usr/local/bin"
cd -- "${HOME}"
if command -v npx > /dev/null 2>&1; then
  runner=(npx)
elif command -v mise > /dev/null 2>&1; then
  runner=(mise exec -- npx)
else
  printf 'Context7: install Node.js and npx, or enable Node.js LTS via mise in the dotfiles installer.\n' >&2
  exit 1
fi

# Resolve and install the pinned npm package before fetching the credential.
unset CONTEXT7_API_KEY
# npm reconstructs a shell command, so expand the helper path inside that shell.
export M_CONFIG_KEYCHAIN_HELPER="${keychain_helper}"
exec "${runner[@]}" --yes --ignore-scripts --package=@upstash/context7-mcp@4.9.2 \
  --call "exec \"\$M_CONFIG_KEYCHAIN_HELPER\" run context7 CONTEXT7_API_KEY context7-mcp --transport stdio"
