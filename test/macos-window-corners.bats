#!/usr/bin/env bats
# Checks the preview and typed defaults write for the window-corner override.

# shellcheck disable=SC2154

# @description Replace preferences and platform detection so tests cannot alter the host.
setup() {
  PROJECT_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." && pwd)"
  CORNERS="${PROJECT_ROOT}/scripts/scripts/macos-window-corners.sh"
  APPEARANCE="${PROJECT_ROOT}/scripts/scripts/macos-appearance.sh"
  BIN_DIR="${BATS_TEST_TMPDIR}/bin"
  export DEFAULTS_CALLS="${BATS_TEST_TMPDIR}/defaults.calls"
  mkdir -p "${BIN_DIR}"
  cat > "${BIN_DIR}/uname" << 'STUB'
#!/bin/sh
printf '%s\n' "${UNAME_SYSTEM:-Darwin}"
STUB
  cat > "${BIN_DIR}/defaults" << 'STUB'
#!/bin/sh
if [ "$1" = read ]; then
  exit 1
fi
printf '%s\n' "$*" >> "${DEFAULTS_CALLS}"
if [ "${DEFAULTS_EXIT_STATUS:-0}" -ne 0 ]; then
  echo 'fixture: preferences could not be written' >&2
  exit "${DEFAULTS_EXIT_STATUS}"
fi
STUB
  chmod +x "${BIN_DIR}/uname" "${BIN_DIR}/defaults"
  export PATH="${BIN_DIR}:/usr/bin:/bin"
}

function window_corners_writes_only_the_requested_global_float { #@test
  run bash "${CORNERS}"

  [ "${status}" -eq 0 ]
  [ "$(cat "${DEFAULTS_CALLS}")" = 'write -g NSConvolutionOverride1 -float 4' ]
  [[ "${output}" == *"Reopen applications"* ]]
}

function window_corners_preview_does_not_write_preferences { #@test
  run bash "${CORNERS}" --dry-run

  [ "${status}" -eq 0 ]
  [ "${output}" = '[DRY] defaults write -g NSConvolutionOverride1 -float 4' ]
  [ ! -e "${DEFAULTS_CALLS}" ]
}

function window_corners_rejects_invalid_arguments_without_writing { #@test
  run bash "${CORNERS}" --unknown

  [ "${status}" -eq 2 ]
  [ ! -e "${DEFAULTS_CALLS}" ]

  run bash "${CORNERS}" --dry-run extra

  [ "${status}" -eq 2 ]
  [ ! -e "${DEFAULTS_CALLS}" ]
}

function window_corners_help_works_before_the_platform_check { #@test
  export UNAME_SYSTEM=Linux

  run bash "${CORNERS}" --help

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Usage: macos-window-corners.sh"* ]]
  [ ! -e "${DEFAULTS_CALLS}" ]
}

function window_corners_rejects_other_platforms_without_writing { #@test
  export UNAME_SYSTEM=Linux

  run bash "${CORNERS}"

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"macOS-only"* ]]
  [ ! -e "${DEFAULTS_CALLS}" ]
}

function window_corners_propagates_preference_write_failures { #@test
  export DEFAULTS_EXIT_STATUS=7

  run bash "${CORNERS}"

  [ "${status}" -eq 7 ]
  [[ "${output}" == *"fixture: preferences could not be written"* ]]
  [[ "${output}" != *"Window corner override set"* ]]
}

function appearance_profile_previews_window_corners_without_writing { #@test
  run bash "${APPEARANCE}" --dry-run --no-restart

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"[DRY] defaults write -g NSConvolutionOverride1 -float 4"* ]]
  [ ! -e "${DEFAULTS_CALLS}" ]
}

function appearance_profile_applies_window_corners_once { #@test
  run bash "${APPEARANCE}" --no-restart

  [ "${status}" -eq 0 ]
  [ "$(grep -Fxc 'write -g NSConvolutionOverride1 -float 4' "${DEFAULTS_CALLS}")" -eq 1 ]
}
