#!/usr/bin/env bats
# Protects separate consent and the single refresh for macOS preference profiles.

# shellcheck disable=SC2154

# @description Simulate the five canonical profiles in a checkout whose path contains spaces.
setup() {
  load "test_helper/common.bash"
  setup_installer_fixture
  TARGET_DIR="${TEST_HOME}/dotfiles with spaces"
  export DOTFILES_DIR="${TARGET_DIR}"
  export PROFILE_CALLS="${TEST_HOME}/profiles.calls"
  export REFRESH_CALLS="${TEST_HOME}/refresh.calls"
  unset FAIL_PROFILE
  SCRIPT_DIR="${TARGET_DIR}/scripts/scripts"
  mkdir -p "${SCRIPT_DIR}"
  cat > "${SCRIPT_DIR}/macos-refresh-ui.sh" << 'STUB'
#!/bin/bash
printf 'refresh\n' >> "$REFRESH_CALLS"
STUB
  PROFILES=(appearance workspace trackpad typing documents)
  local profile
  for profile in "${PROFILES[@]}"; do
    cat > "${SCRIPT_DIR}/macos-${profile}.sh" << 'STUB'
#!/bin/sh
printf '%s|%s\n' "${0##*/}" "${DOTFILES_DIR}" >> "${PROFILE_CALLS}"
if [ "${FAIL_PROFILE:-}" = "${0##*/}" ]; then
  echo 'fixture: profile write failed' >&2
  exit 7
fi
STUB
  done
}

function missing_separated_profiles_never_fall_back_to_the_combined_legacy_script { #@test
  local profile
  for profile in "${PROFILES[@]}"; do
    mv "${SCRIPT_DIR}/macos-${profile}.sh" "${SCRIPT_DIR}/macos-${profile}.disabled"
  done
  cat > "${SCRIPT_DIR}/macos-performance-beauty.sh" << 'STUB'
#!/bin/sh
printf 'legacy profile ran\n' >> "${PROFILE_CALLS}"
STUB

  run setup_macos_preferences <<< y

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Update ${TARGET_DIR} to use the separated preference profiles"* ]]
  [[ "${output}" != *"[y/N]"* ]]
  [ ! -e "${PROFILE_CALLS}" ]
}

function every_preference_group_can_be_declined_without_changes { #@test
  run bash -c 'source "$1"; setup_macos_preferences <<< "$2"; report_install_result' _ "${INSTALLER}" $'n\nn\nn\nn\nn'

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Skipping macOS appearance."* ]]
  [[ "${output}" == *"Skipping macOS workspace behavior."* ]]
  [[ "${output}" == *"Skipping macOS trackpad behavior."* ]]
  [[ "${output}" == *"Skipping macOS typing behavior."* ]]
  [[ "${output}" == *"Skipping macOS files and screenshots."* ]]
  [[ "${output}" == *"no failed steps"* ]]
  [ ! -e "${PROFILE_CALLS}" ]
  [ ! -e "${REFRESH_CALLS}" ]
}

function accepting_appearance_does_not_authorize_other_preference_groups { #@test
  run setup_macos_preferences <<< $'y\nn\nn\nn\nn'

  [ "${status}" -eq 0 ]
  [ "$(cat "${PROFILE_CALLS}")" = "macos-appearance.sh|${TARGET_DIR}" ]
  [[ "${output}" == *"Apply macOS appearance only (dark mode, colors and visual layout)? [y/N]"* ]]
}

function behavior_groups_can_be_applied_while_skipping_appearance { #@test
  run setup_macos_preferences <<< $'n\nn\ny\nn\ny'

  [ "${status}" -eq 0 ]
  [ "$(cat "${PROFILE_CALLS}")" = "$(printf 'macos-trackpad.sh|%s\nmacos-documents.sh|%s' "${TARGET_DIR}" "${TARGET_DIR}")" ]
}

function accepted_profiles_run_in_order_and_receive_the_selected_checkout { #@test
  run setup_macos_preferences <<< $'y\ny\ny\ny\ny'

  [ "${status}" -eq 0 ]
  local profile
  local expected=""
  for profile in "${PROFILES[@]}"; do
    expected="${expected}macos-${profile}.sh|${TARGET_DIR}"$'\n'
  done
  [ "$(cat "${PROFILE_CALLS}")" = "${expected%$'\n'}" ]
  [ "$(cat "${REFRESH_CALLS}")" = refresh ]
}

function one_failed_group_is_reported_while_later_groups_continue { #@test
  export FAIL_PROFILE=macos-appearance.sh

  run bash -c 'source "$1"; setup_macos_preferences <<< "$2"; printf "NEXT_STEP_RAN\n"; report_install_result' _ "${INSTALLER}" $'y\ny\ny\ny\ny'

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"fixture: profile write failed"* ]]
  [[ "${output}" == *"NEXT_STEP_RAN"* ]]
  [[ "${output}" == *"Failed: macOS appearance"* ]]
  [[ "${output}" == *"Setup finished with failed steps."* ]]
  [[ "${output}" != *"Failed: macOS workspace behavior"* ]]
  [ "$(wc -l < "${PROFILE_CALLS}" | tr -d ' ')" -eq 5 ]
}
