#!/usr/bin/env bats
# Protects the desktop CLI selection and prompt around Grok Build extensions.

# shellcheck disable=SC2154

# @description Isolate the optional desktop-theme extension step from real editor installations.
setup() {
  load "test_helper/common.bash"
  setup_installer_fixture
  export GROK_EXTENSION_CALLS="${HOME}/grok.calls"
  SCRIPT_DIR="${TARGET_DIR}/scripts/scripts"
  mkdir -p "${SCRIPT_DIR}"
  cat > "${SCRIPT_DIR}/grok-build-install-extensions.sh" << 'STUB'
#!/bin/sh
printf '%s\n' "${DOTFILES_DIR}" >> "${GROK_EXTENSION_CALLS}"
exit "${GROK_EXTENSION_STATUS:-0}"
STUB
}

function grok_theme_step_skips_older_dotfiles_without_the_script { #@test
  rm "${SCRIPT_DIR}/grok-build-install-extensions.sh"

  run install_grok_build_extensions

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"extension installer not found"* ]]
  [ ! -e "${GROK_EXTENSION_CALLS}" ]
}

function grok_theme_step_can_be_declined { #@test
  run install_grok_build_extensions <<< n

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Skipping Grok Build theme extensions."* ]]
  [ ! -e "${GROK_EXTENSION_CALLS}" ]
}

function grok_theme_step_forwards_the_selected_dotfiles_checkout { #@test
  run install_grok_build_extensions <<< y

  [ "${status}" -eq 0 ]
  [ "$(cat "${GROK_EXTENSION_CALLS}")" = "${TARGET_DIR}" ]
}

function grok_theme_step_failure_is_reported_and_allows_later_steps { #@test
  export GROK_EXTENSION_STATUS=7

  run bash -c 'source "$1"; install_grok_build_extensions <<< y; printf "CONTINUED\n"; report_install_result' _ "${INSTALLER}"

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"CONTINUED"* ]]
  [[ "${output}" == *"Failed: Grok Build theme extensions"* ]]
  [[ "${output}" == *"Setup finished with failed steps."* ]]
}
