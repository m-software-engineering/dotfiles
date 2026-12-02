#!/usr/bin/env bats
# Tests Chrome inventory and restore behavior without launching the browser.

# shellcheck disable=SC2154

# Isolates browser profiles, manifests and any attempted app launch.
setup() {
  PROJECT_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." && pwd)"
  export HOME="${BATS_TEST_TMPDIR}/home"
  export DOTFILES_DIR="${BATS_TEST_TMPDIR}/dotfiles"
  export OPEN_CALLS="${BATS_TEST_TMPDIR}/open.calls"
  unset BROWSER_PROFILE_ROOT CHROME_PROFILE_ROOT URLS_FILE
  MANIFEST_DIR="${DOTFILES_DIR}/browser/browser/chrome"
  BIN_DIR="${BATS_TEST_TMPDIR}/bin"
  EXT_ID="abcdefghijklmnopabcdefghijklmnop"
  EXT_URL="https://chromewebstore.google.com/detail/${EXT_ID}"
  mkdir -p "${MANIFEST_DIR}" "${BIN_DIR}" "${HOME}"
  cat > "${BIN_DIR}/open" << 'STUB'
#!/bin/bash
printf '%s\n' "$@" >> "${OPEN_CALLS}"
exit "${OPEN_STATUS:-0}"
STUB
  chmod +x "${BIN_DIR}/open"
}

function export_reads_and_deduplicates_chrome_profiles { #@test
  local profiles="${HOME}/Library/Application Support/Google/Chrome"
  mkdir -p "${profiles}/Default/Extensions/${EXT_ID}" \
    "${profiles}/Profile 2/Extensions/${EXT_ID}" \
    "${profiles}/Default/Extensions/invalid"

  run bash "${PROJECT_ROOT}/scripts/scripts/browser-export-extensions.sh"

  [ "${status}" -eq 0 ]
  [ "$(sed -n '2,$p' "${MANIFEST_DIR}/extensions-ids.txt")" = "${EXT_ID}" ]
  [ "$(sed -n '2,$p' "${MANIFEST_DIR}/extensions-urls.txt")" = "${EXT_URL}" ]
}

function restore_opens_the_generated_urls_only_in_chrome { #@test
  printf '# saved extensions\r\n\r\n%s' "${EXT_URL}" > "${MANIFEST_DIR}/extensions-urls.txt"

  PATH="${BIN_DIR}:${PATH}" run bash "${PROJECT_ROOT}/scripts/scripts/browser-install-extensions.sh" <<< "yes"

  [ "${status}" -eq 0 ]
  [ "$(cat "${OPEN_CALLS}")" = "$(printf '%s\n' -b com.google.Chrome "${EXT_URL}")" ]
}

function restore_uses_the_legacy_manifest_and_reports_chrome_launch_failure { #@test
  printf '%s\n' "${EXT_URL}" > "${DOTFILES_DIR}/browser/extensions-urls.txt"
  export OPEN_STATUS=2

  PATH="${BIN_DIR}:${PATH}" run bash "${PROJECT_ROOT}/scripts/scripts/browser-install-extensions.sh" <<< "y"

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"Check that Chrome is installed."* ]]
  [ "$(cat "${OPEN_CALLS}")" = "$(printf '%s\n' -b com.google.Chrome "${EXT_URL}")" ]
}

function restore_rejects_non_store_urls_without_opening_them { #@test
  printf '%s\n' 'https://example.invalid/' > "${MANIFEST_DIR}/extensions-urls.txt"

  PATH="${BIN_DIR}:${PATH}" run bash "${PROJECT_ROOT}/scripts/scripts/browser-install-extensions.sh" <<< "y"

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"Invalid Chrome Web Store URL"* ]]
  [ ! -e "${OPEN_CALLS}" ]
}
