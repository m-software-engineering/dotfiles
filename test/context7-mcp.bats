#!/usr/bin/env bats
# Verifies that the launcher resolves packages before a credential reaches the consumer.

# shellcheck disable=SC2154

# @description Simulate npm's shell and the Keychain helper in a home path containing spaces.
setup() {
  local project_root
  project_root="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." && pwd)"
  CONTEXT7_LAUNCHER="${project_root}/scripts/scripts/context7-mcp.sh"
  export HOME="${BATS_TEST_TMPDIR}/home with spaces"
  export MCP_CALLS="${BATS_TEST_TMPDIR}/mcp.calls"
  mkdir -p "${HOME}/.local/bin"
  # The launcher can find this fake npx even if HOME's bin directory is not on PATH.
  cat > "${HOME}/.local/bin/npx" << 'STUB'
#!/bin/bash
set -euo pipefail
[[ "$PWD" == "$HOME" && -z "${CONTEXT7_API_KEY+x}" ]] || exit 20
[[ "$1" == --yes && "$2" == --ignore-scripts ]] || exit 21
[[ "$3" == --package=@upstash/context7-mcp@* && "$4" == --call && "$#" -eq 5 ]] || exit 22
exec /bin/sh -c "$5"
STUB
  cat > "${HOME}/.local/bin/m-config-keychain" << 'STUB'
#!/bin/bash
printf '%s\n' "$*" >> "${MCP_CALLS}"
if [[ "${MISSING_KEY:-0}" -eq 1 ]]; then
  echo 'API key is missing. Run the dotfiles installer to configure it.' >&2
  exit 3
fi
[[ -z "${CONTEXT7_API_KEY+x}" ]] || exit 23
STUB
  chmod +x "${HOME}/.local/bin/npx" "${HOME}/.local/bin/m-config-keychain"
  export PATH=/usr/bin:/bin
}

function context7_resolves_package_without_inherited_key_then_requests_keychain { #@test
  export CONTEXT7_API_KEY="stale-fixture"

  run /bin/bash "${CONTEXT7_LAUNCHER}"

  [ "${status}" -eq 0 ]
  [ -z "${output}" ]
  [ "$(cat "${MCP_CALLS}")" = "run context7 CONTEXT7_API_KEY context7-mcp --transport stdio" ]
  [ "${CONTEXT7_API_KEY}" = "stale-fixture" ]
}

function missing_keychain_item_is_reported_without_using_inherited_credentials { #@test
  export MISSING_KEY=1 CONTEXT7_API_KEY="stale-fixture"

  run /bin/bash "${CONTEXT7_LAUNCHER}"

  [ "${status}" -eq 3 ]
  [[ "${output}" == *"API key is missing"* ]]
  [[ "${output}" != *"stale-fixture"* ]]
}

function missing_helper_fails_before_resolving_the_package { #@test
  mv "${HOME}/.local/bin/m-config-keychain" "${HOME}/.local/bin/helper.disabled"

  run /bin/bash "${CONTEXT7_LAUNCHER}"

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"set up the macOS Keychain helper"* ]]
  [ ! -e "${MCP_CALLS}" ]
}
