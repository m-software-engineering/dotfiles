#!/usr/bin/env bats
# Checks the five preference profiles and their shared preview behavior.

# shellcheck disable=SC2154

# @description Isolate preferences, platform detection, and UI refreshes from the host.
setup() {
  PROJECT_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." && pwd)"
  BIN_DIR="${BATS_TEST_TMPDIR}/bin"
  export DEFAULTS_CALLS="${BATS_TEST_TMPDIR}/defaults.calls"
  export RESTART_CALLS="${BATS_TEST_TMPDIR}/restart.calls"
  mkdir -p "${BIN_DIR}"
  cat > "${BIN_DIR}/defaults" << 'STUB'
#!/bin/sh
if [ "$1" = read ]; then
  [ "${DEFAULTS_KEY_EXISTS:-0}" = 1 ]
  exit "$?"
fi
printf '%s\n' "$*" >> "${DEFAULTS_CALLS}"
if [ "${DEFAULTS_EXIT_STATUS:-0}" != 0 ]; then
  echo 'fixture: cannot write preferences' >&2
  exit "${DEFAULTS_EXIT_STATUS}"
fi
STUB
  cat > "${BIN_DIR}/uname" << 'STUB'
#!/bin/sh
printf '%s\n' "${UNAME_SYSTEM:-Darwin}"
STUB
  cat > "${BIN_DIR}/killall" << 'STUB'
#!/bin/sh
printf '%s\n' "$*" >> "${RESTART_CALLS}"
STUB
  chmod +x "${BIN_DIR}/defaults" "${BIN_DIR}/uname" "${BIN_DIR}/killall"
  export PATH="${BIN_DIR}:/usr/bin:/bin"
  PROFILES=(appearance workspace trackpad typing documents)
}

# @description Execute a profile through its public entry point with the isolated commands.
# @arg $1 string Profile name without the macos- prefix or .sh suffix.
# @arg $@ string Additional CLI options.
run_profile() {
  local profile="$1"
  shift
  run /bin/bash "${PROJECT_ROOT}/scripts/scripts/macos-${profile}.sh" "$@"
}

function appearance_keeps_gruvbox_colors_and_scale_with_default_animations_and_corners { #@test
  run_profile appearance --no-restart

  [ "${status}" -eq 0 ]
  grep -Fxq 'write NSGlobalDomain AppleInterfaceStyle -string Dark' "${DEFAULTS_CALLS}"
  grep -Fxq 'write NSGlobalDomain AppleInterfaceStyleSwitchesAutomatically -bool false' "${DEFAULTS_CALLS}"
  grep -Fxq 'write NSGlobalDomain AppleAccentColor -int 0' "${DEFAULTS_CALLS}"
  grep -Fxq 'write NSGlobalDomain AppleHighlightColor -string 0.984314 0.286275 0.203922 Red' "${DEFAULTS_CALLS}"
  grep -Fxq 'write com.apple.dock largesize -int 128' "${DEFAULTS_CALLS}"
  grep -Fxq 'write com.apple.dock mineffect -string scale' "${DEFAULTS_CALLS}"
  run grep -Eq 'NSConvolutionOverride1|NSAutomaticWindowAnimationsEnabled|NSWindowResizeTime|autohide-time-modifier|expose-animation-duration' "${DEFAULTS_CALLS}"
  [ "${status}" -eq 1 ]
  run grep -Eq 'Trackpad|NSAutomaticCapitalizationEnabled|NSAutomaticPeriodSubstitutionEnabled|NSDocumentSave|FXDefaultSearchScope|GloballyEnabled|AppleWindowTabbingMode' "${DEFAULTS_CALLS}"
  [ "${status}" -eq 1 ]
  [ ! -e "${RESTART_CALLS}" ]
}

function appearance_preserves_finder_display_preferences { #@test
  run_profile appearance --no-restart

  [ "${status}" -eq 0 ]
  grep -Fxq 'write com.apple.finder FXPreferredViewStyle -string icnv' "${DEFAULTS_CALLS}"
  grep -Fxq 'write NSGlobalDomain AppleShowAllExtensions -bool true' "${DEFAULTS_CALLS}"
  grep -Fxq 'write com.apple.finder ShowPathbar -bool true' "${DEFAULTS_CALLS}"
  grep -Fxq 'write com.apple.finder ShowStatusBar -bool true' "${DEFAULTS_CALLS}"
  grep -Fxq 'write NSGlobalDomain AppleShowScrollBars -string WhenScrolling' "${DEFAULTS_CALLS}"
}

function workspace_configures_tabs_search_dock_and_stage_manager_without_themes { #@test
  run_profile workspace --no-restart

  [ "${status}" -eq 0 ]
  grep -Fxq 'write com.apple.finder FXDefaultSearchScope -string SCcf' "${DEFAULTS_CALLS}"
  grep -Fxq 'write com.apple.finder FXEnableExtensionChangeWarning -bool false' "${DEFAULTS_CALLS}"
  grep -Fxq 'write NSGlobalDomain AppleWindowTabbingMode -string always' "${DEFAULTS_CALLS}"
  grep -Fxq 'write com.apple.finder FinderNewWindowsInTabs -bool true' "${DEFAULTS_CALLS}"
  grep -Fxq 'write com.apple.WindowManager GloballyEnabled -bool false' "${DEFAULTS_CALLS}"
  grep -Fxq 'write com.apple.dock autohide -bool true' "${DEFAULTS_CALLS}"
  run grep -Eq 'AppleInterfaceStyle|AppleAccentColor|AppleHighlightColor|Trackpad|NSDocumentSave' "${DEFAULTS_CALLS}"
  [ "${status}" -eq 1 ]
}

function trackpad_keeps_gestures_for_both_device_domains { #@test
  run_profile trackpad

  [ "${status}" -eq 0 ]
  grep -Fxq 'write com.apple.AppleMultitouchTrackpad TrackpadThreeFingerDrag -int 1' "${DEFAULTS_CALLS}"
  grep -Fxq 'write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadThreeFingerDrag -int 1' "${DEFAULTS_CALLS}"
  grep -Fxq 'write NSGlobalDomain com.apple.swipescrolldirection -bool true' "${DEFAULTS_CALLS}"
  grep -Fxq 'write NSGlobalDomain com.apple.trackpad.forceClick -bool false' "${DEFAULTS_CALLS}"
  grep -Fxq 'write NSGlobalDomain com.apple.trackpad.scaling -float 1.5' "${DEFAULTS_CALLS}"
  [ "$(wc -l < "${DEFAULTS_CALLS}" | tr -d ' ')" -eq 39 ]
  [ ! -e "${RESTART_CALLS}" ]
}

function typing_changes_only_capitalization_and_double_space_periods { #@test
  run_profile typing

  [ "${status}" -eq 0 ]
  [ "$(cat "${DEFAULTS_CALLS}")" = $'write NSGlobalDomain NSAutomaticCapitalizationEnabled -bool true\nwrite NSGlobalDomain NSAutomaticPeriodSubstitutionEnabled -bool true' ]
  [ ! -e "${RESTART_CALLS}" ]
}

function documents_preserves_local_saves_metadata_and_screenshot_output { #@test
  export DEFAULTS_KEY_EXISTS=1
  run_profile documents

  [ "${status}" -eq 0 ]
  grep -Fxq 'write NSGlobalDomain NSDocumentSaveNewDocumentsToCloud -bool false' "${DEFAULTS_CALLS}"
  grep -Fxq 'write com.apple.desktopservices DSDontWriteNetworkStores -bool true' "${DEFAULTS_CALLS}"
  grep -Fxq 'write com.apple.desktopservices DSDontWriteUSBStores -bool true' "${DEFAULTS_CALLS}"
  grep -Fxq 'write com.apple.screencapture type -string png' "${DEFAULTS_CALLS}"
  grep -Fxq 'write com.apple.screencapture disable-shadow -bool false' "${DEFAULTS_CALLS}"
  grep -Fxq 'delete com.apple.screencapture location' "${DEFAULTS_CALLS}"
  [ "$(wc -l < "${DEFAULTS_CALLS}" | tr -d ' ')" -eq 6 ]
  [ ! -e "${RESTART_CALLS}" ]
}

function documents_handles_a_missing_optional_screenshot_location { #@test
  run_profile documents

  [ "${status}" -eq 0 ]
  run grep -Fq 'delete com.apple.screencapture location' "${DEFAULTS_CALLS}"
  [ "${status}" -eq 1 ]
}

function every_profile_supports_preview_without_writes_or_restarts { #@test
  local profile
  for profile in "${PROFILES[@]}"; do
    run_profile "${profile}" --dry-run
    [ "${status}" -eq 0 ]
    [[ "${output}" == *"[DRY] defaults write"* ]]
  done
  [ ! -e "${DEFAULTS_CALLS}" ]
  [ ! -e "${RESTART_CALLS}" ]
}

function every_profile_validates_arguments_and_platform_before_writing { #@test
  local profile
  export UNAME_SYSTEM=Linux
  for profile in "${PROFILES[@]}"; do
    run_profile "${profile}" --help
    [ "${status}" -eq 0 ]
    [[ "${output}" == *"Usage: macos-${profile}.sh"* ]]
    run_profile "${profile}" --unknown
    [ "${status}" -eq 2 ]
    run_profile "${profile}"
    [ "${status}" -eq 1 ]
    [[ "${output}" == *"macOS-only"* ]]
  done
  [ ! -e "${DEFAULTS_CALLS}" ]
  [ ! -e "${RESTART_CALLS}" ]
}

function preference_failures_stop_each_profile_before_refreshing_ui { #@test
  local profile
  export DEFAULTS_EXIT_STATUS=7
  for profile in "${PROFILES[@]}"; do
    run_profile "${profile}"
    [ "${status}" -eq 7 ]
    [[ "${output}" == *"fixture: cannot write preferences"* ]]
    [[ "${output}" != *".sh complete."* ]]
  done
  [ ! -e "${RESTART_CALLS}" ]
}

function combined_profiles_preserve_every_preference_from_the_previous_profile_once { #@test
  local profile
  export DEFAULTS_KEY_EXISTS=1
  for profile in "${PROFILES[@]}"; do
    run_profile "${profile}" --no-restart
    [ "${status}" -eq 0 ]
  done
  run env LC_ALL=C sort "${DEFAULTS_CALLS}"
  [ "${status}" -eq 0 ]
  diff -u <(sed '1d' "${PROJECT_ROOT}/test/fixtures/macos-defaults.txt") <(printf '%s\n' "${output}")
}

function legacy_command_applies_appearance_only { #@test
  run bash "${PROJECT_ROOT}/scripts/scripts/macos-performance-beauty.sh" --no-restart

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"now applies appearance only"* ]]
  grep -Fxq 'write NSGlobalDomain AppleInterfaceStyle -string Dark' "${DEFAULTS_CALLS}"
  run grep -Eq 'Trackpad|NSAutomaticCapitalizationEnabled|NSDocumentSave|FXDefaultSearchScope|GloballyEnabled|AppleWindowTabbingMode' "${DEFAULTS_CALLS}"
  [ "${status}" -eq 1 ]
}

function shared_helper_can_be_sourced_without_side_effects { #@test
  run bash -c 'set -eu; flags="$-"; MACOS_DEFAULTS_DRY_RUN=sentinel; source "$1"; [ "$flags" = "$-" ]; [ "$MACOS_DEFAULTS_DRY_RUN" = sentinel ]; declare -F macos_defaults_run_profile' _ "${PROJECT_ROOT}/scripts/scripts/lib/macos-defaults.sh"

  [ "${status}" -eq 0 ]
  [ ! -e "${DEFAULTS_CALLS}" ]
  [ ! -e "${RESTART_CALLS}" ]
}
