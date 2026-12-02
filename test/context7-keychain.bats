#!/usr/bin/env bats
# Tests credential consent, helper installation and rotation with fakes and a disposable home.

# shellcheck disable=SC2154

# @description Create a temporary checkout and a fake Keychain helper that checks its input.
setup() {
  load "test_helper/common.bash"
  setup_installer_fixture
  unset CONTEXT7_ENV_FILE
  export KEYCHAIN_CALLS="${TEST_HOME}/keychain.calls"
  export BUILT_HELPER="${TEST_HOME}/helper.stub"
  export COMPILER_CALLS="${TEST_HOME}/swiftc.calls"
  export EXPECTED_KEY="ctx7sk-test-fixture"
  HELPER="${HOME}/.local/bin/m-config-keychain"
  local source_file
  source_file="$(script_path m-config-keychain.swift)"
  mkdir -p "${source_file%/*}" "${HELPER%/*}" "${TEST_HOME}/bin"
  touch "${source_file}"
  cat > "${BUILT_HELPER}" << 'STUB'
#!/bin/bash
printf '%s\n' "$*" >> "${KEYCHAIN_CALLS}"
case "$*" in
  'has context7') exit "${HAS_STATUS:-3}" ;;
  'store context7')
    value="$(cat)"
    [[ "${value}" == "${EXPECTED_KEY}" && -z "${context7_secret+x}" ]] || exit 19
    if [[ "${STORE_STATUS:-0}" -ne 0 ]]; then
      echo 'fixture: Keychain is locked' >&2
      exit "${STORE_STATUS}"
    fi
    ;;
  *) exit 18 ;;
esac
STUB
  cat > "${TEST_HOME}/bin/swiftc" << 'STUB'
#!/bin/bash
printf '%s\n' "$*" >> "${COMPILER_CALLS}"
[[ "$1" == -O && "$2" == -o && -f "$4" ]] || exit 20
cp "${BUILT_HELPER}" "$3"
chmod +x "$3"
exit "${SWIFTC_STATUS:-0}"
STUB
  chmod +x "${TEST_HOME}/bin/swiftc" "${BUILT_HELPER}"
  export PATH="${TEST_HOME}/bin:/usr/bin:/bin"
}

# @description Seed an installed helper with the checksum for the fixture source.
seed_current_keychain_helper() {
  cp "${BUILT_HELPER}" "${HELPER}"
  local fingerprint
  fingerprint="$(/usr/bin/shasum -a 256 < "$(script_path m-config-keychain.swift)")"
  printf '%s\n' "${fingerprint%% *}" > "${HELPER}.sha256"
}

function context7_builds_helper_and_sends_the_hidden_key_only_over_stdin { #@test
  export context7_secret="old inherited value"
  local input="${TEST_HOME}/input"
  printf 'y\n%s\n' "${EXPECTED_KEY}" > "${input}"

  run bash -x -c 'source "$1"; setup_context7_api_key' _ "${INSTALLER}" < "${input}"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Context7 API key saved in macOS Keychain."* ]]
  [[ "${output}" != *"${EXPECTED_KEY}"* ]]
  [ -x "${HELPER}" ]
  [ "$(cat "${KEYCHAIN_CALLS}")" = $'has context7\nstore context7' ]
  [ ! -f "${HOME}/.config/m-config/context7.env" ]
}

function context7_decline_skips_build_and_existing_keys_require_rotation_consent { #@test
  run setup_context7_api_key <<< n

  [ "${status}" -eq 0 ]
  [ ! -e "${COMPILER_CALLS}" ]
  [ ! -e "${KEYCHAIN_CALLS}" ]
  seed_current_keychain_helper
  export HAS_STATUS=0
  run setup_context7_api_key <<< $'y\nn'

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Keeping the existing Context7 Keychain item."* ]]
  [ "$(cat "${KEYCHAIN_CALLS}")" = "has context7" ]
  [ ! -e "${COMPILER_CALLS}" ]
}

function context7_rotates_an_existing_key_after_confirmation { #@test
  seed_current_keychain_helper
  export HAS_STATUS=0
  run setup_context7_api_key <<< $'y\ny\n'"${EXPECTED_KEY}"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Replace the Context7 API key already in Keychain?"* ]]
  [ "$(cat "${KEYCHAIN_CALLS}")" = $'has context7\nstore context7' ]
  [ ! -e "${COMPILER_CALLS}" ]
}

function context7_rejects_invalid_keys_without_printing_or_storing_them { #@test
  seed_current_keychain_helper
  run bash -c 'source "$1"; setup_context7_api_key <<< "$2"; echo CONTINUED; report_install_result' _ "${INSTALLER}" $'y\ninvalid-fixture'

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"Invalid Context7 API key format"* ]]
  [[ "${output}" == *"CONTINUED"* ]]
  [[ "${output}" != *"invalid-fixture"* ]]
  [ "$(cat "${KEYCHAIN_CALLS}")" = "has context7" ]
}

function keychain_store_failure_is_reported_without_exposing_the_key { #@test
  seed_current_keychain_helper
  export STORE_STATUS=1
  local input="${TEST_HOME}/input"
  printf 'y\n%s\n' "${EXPECTED_KEY}" > "${input}"
  run bash -c 'source "$1"; setup_context7_api_key; echo CONTINUED; report_install_result' _ "${INSTALLER}" < "${input}"

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"fixture: Keychain is locked"* ]]
  [[ "${output}" == *"Failed: Context7 Keychain setup"* ]]
  [[ "${output}" == *"CONTINUED"* ]]
  [[ "${output}" != *"${EXPECTED_KEY}"* ]]
}

function context7_does_not_execute_the_legacy_env_file { #@test
  seed_current_keychain_helper
  local legacy="${HOME}/.config/m-config/context7.env"
  mkdir -p "${legacy%/*}"
  printf '%s\n' "touch \"\$HOME/legacy-was-executed\"" > "${legacy}"
  run setup_context7_api_key <<< $'y\n'"${EXPECTED_KEY}"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Found a legacy Context7 credential file"* ]]
  [ -f "${legacy}" ]
  [ ! -e "${HOME}/legacy-was-executed" ]
}

function failed_compilation_leaves_no_helper_and_reports_the_failure { #@test
  export SWIFTC_STATUS=7
  run bash -c 'source "$1"; setup_context7_api_key <<< y; report_install_result' _ "${INSTALLER}"

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"Failed: Context7 Keychain setup"* ]]
  [ ! -e "${HELPER}" ]
  [ ! -e "${KEYCHAIN_CALLS}" ]
  [ -z "$(find "${HELPER%/*}" -mindepth 1 -print)" ]
}

function updated_keychain_source_rebuilds_the_helper_once { #@test
  seed_current_keychain_helper
  local source_file
  source_file="$(script_path m-config-keychain.swift)"
  printf '// fixture update\n' > "${source_file}"
  export HAS_STATUS=0

  run setup_context7_api_key <<< $'y\nn'
  [ "${status}" -eq 0 ]
  [ -s "${COMPILER_CALLS}" ]
  [ "$(wc -l < "${COMPILER_CALLS}" | tr -d ' ')" = 1 ]

  run setup_context7_api_key <<< $'y\nn'
  [ "${status}" -eq 0 ]
  [ "$(wc -l < "${COMPILER_CALLS}" | tr -d ' ')" = 1 ]
}

function failed_keychain_rebuild_preserves_the_working_executable { #@test
  seed_current_keychain_helper
  local source_file
  source_file="$(script_path m-config-keychain.swift)"
  printf '// fixture update\n' > "${source_file}"
  export SWIFTC_STATUS=7

  run install_api_keychain_helper "${source_file}" "${HELPER}"

  [ "${status}" -eq 7 ]
  diff -u "${BUILT_HELPER}" "${HELPER}"
}
