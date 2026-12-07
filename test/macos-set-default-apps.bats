#!/usr/bin/env bats
# Checks the public command for native app associations without changing the current Mac.

# shellcheck disable=SC2154

# Resolves the public command and isolates the Swift stub.
setup() {
  PROJECT_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." && pwd)"
  SET_DEFAULTS="${PROJECT_ROOT}/scripts/scripts/macos-set-default-apps.sh"
  BIN_DIR="${BATS_TEST_TMPDIR}/bin"
  mkdir -p "${BIN_DIR}"
}

function default_apps_dry_run_lists_the_native_associations { #@test
  if ! command -v swift > /dev/null 2>&1; then
    skip "Swift is unavailable"
  fi

  run bash "${SET_DEFAULTS}" --dry-run

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"HTTP, HTTPS and HTML → Safari"* ]]
  [[ "${output}" == *"XHTML → Safari"* ]]
  [[ "${output}" == *"PDF → Preview"* ]]
  [[ "${output}" == *"Unix executables → Rex Script Launcher (software.m.dotfiles.rex-script-launcher)"* ]]
  local extension
  for extension in command sh zsh bash fish tool; do
    [[ "${output}" == *".${extension} → Rex Script Launcher (software.m.dotfiles.rex-script-launcher)"* ]]
  done
}

function default_apps_wrapper_propagates_swift_errors { #@test
  cat > "${BIN_DIR}/swift" << 'STUB'
#!/bin/bash
printf '%s\n' "$1"
echo 'PDF: could not set Preview' >&2
exit 7
STUB
  chmod +x "${BIN_DIR}/swift"

  PATH="${BIN_DIR}:${PATH}" run bash "${SET_DEFAULTS}"

  [ "${status}" -eq 7 ]
  [[ "${output}" == *"/macos-set-default-apps.swift"* ]]
  [[ "${output}" == *"PDF: could not set Preview"* ]]
}
