#!/bin/bash
# Coordinates opt-in macOS preferences and invokes the Swift helpers for native operations.

# Prompts before invoking the native handler script from a compatible checkout.
setup_app_defaults() {
  local defaults_script
  local swift_helper
  defaults_script="$(script_path "macos-set-default-apps.sh")"
  swift_helper="$(script_path "macos-set-default-apps.swift")"

  if [[ ! -f "${defaults_script}" ]]; then
    log "Default-app setup script not found at ${defaults_script}. Skipping."
    return 0
  fi

  if [[ ! -f "${swift_helper}" ]]; then
    log "This dotfiles checkout does not have the Safari, Preview, and WezTerm setup. Update ${TARGET_DIR} before setting app defaults."
    return 0
  fi

  if ! command -v swift > /dev/null 2>&1; then
    log "Swift not found. Skipping default app setup."
    return 0
  fi

  if confirm "Set Safari as browser, Preview as PDF reader, and WezTerm as the handler for scripts and executables?"; then
    if ! bash "${defaults_script}"; then
      explain_failure "Default app setup" \
        "${defaults_script} could not verify one or more app associations. See the failed associations above." \
        "Check that Safari, Preview, and WezTerm are available, then re-run the script and confirm any macOS dialogs. Run: bash \"${defaults_script}\""
    fi
  else
    log "Skipping default app setup."
  fi
}

# @description Offer one preference group without implicitly applying other groups.
# @arg $1 string Canonical profile filename, never the former combined script.
# @arg $2 string Group label used in logs and the failure summary.
# @arg $3 string Confirmation describing this group's changes.
# @arg $4 string Optional --no-restart flag for the groups that touch UI agents.
# @exitcode 0 Skipped, completed, or a recoverable failure recorded for the summary.
setup_macos_preference_profile() {
  local profile_script
  local label="$2"
  local prompt="$3"
  profile_script="$(script_path "$1")"
  if [[ ! -f "${profile_script}" ]]; then
    log "${label} script not found at ${profile_script}. Update ${TARGET_DIR} to use the separated preference profiles. Skipping."
    return 0
  fi
  if ! confirm "${prompt}"; then
    log "Skipping ${label}."
    return 0
  fi
  shift 3
  if [[ "${1:-}" == --no-restart ]]; then
    MACOS_UI_REFRESH_PENDING=1
  fi
  if ! DOTFILES_DIR="${TARGET_DIR}" bash "${profile_script}" "$@"; then
    explain_failure "${label}" \
      "${profile_script} exited non-zero. Preferences in this group may be only partly applied. See the script output above." \
      "Run: $(printf 'DOTFILES_DIR=%q bash %q' "${TARGET_DIR}" "${profile_script}"). Fix the reported error, then re-run this group."
  fi
}

# @description Ask separately about appearance, workspace, trackpad, typing, and files.
# @noargs
setup_macos_preferences() {
  local MACOS_UI_REFRESH_PENDING=0
  setup_macos_preference_profile macos-appearance.sh "macOS appearance" \
    "Apply macOS appearance only (dark mode, colors and visual layout)?" --no-restart
  setup_macos_preference_profile macos-workspace.sh "macOS workspace behavior" \
    "Apply Finder, Dock and window behavior (tabs, folder search and Stage Manager off)?" --no-restart
  setup_macos_preference_profile macos-trackpad.sh "macOS trackpad behavior" \
    "Apply trackpad gestures, scrolling and pointer preferences?"
  setup_macos_preference_profile macos-typing.sh "macOS typing behavior" \
    "Apply typing preferences (automatic capitals and double-space periods)?"
  setup_macos_preference_profile macos-documents.sh "macOS files and screenshots" \
    "Apply file preferences (local document saves, network metadata and screenshots)?"
  if [[ "${MACOS_UI_REFRESH_PENDING}" -eq 1 ]]; then
    local refresh_script
    refresh_script="$(script_path macos-refresh-ui.sh)"
    if ! bash "${refresh_script}"; then
      explain_failure "macOS preference refresh" "Could not refresh the UI after writing preferences." \
        "Sign out and back in, or run $(printf '%q' "${refresh_script}")."
    fi
  fi
}

# @description Offer a wallpaper change and report failures without hiding Swift diagnostics.
setup_desktop_wallpaper() {
  local wallpaper="${TARGET_DIR}/images/images/cloud.jpg"
  local swift_file
  swift_file="$(script_path macos-wallpaper.swift)"

  if [[ ! -f "${wallpaper}" ]]; then
    log "Wallpaper not found at ${wallpaper}. Skipping."
    return 0
  fi

  if ! confirm "Set cloud.jpg as the desktop wallpaper?"; then
    log "Skipping desktop wallpaper."
    return 0
  fi

  if [[ ! -f "${swift_file}" ]] || ! command -v swift > /dev/null 2>&1; then
    explain_failure "Desktop wallpaper" "The Swift helper or Swift compiler is unavailable." \
      "Update the selected checkout and check that Xcode Command Line Tools are installed."
    return 0
  fi

  local wallpaper_status
  if ! wallpaper_status="$(swift "${swift_file}" status "${wallpaper}")"; then
    explain_failure "Desktop wallpaper" "Could not check the current wallpaper. No wallpaper change was attempted." \
      "Run the installer from a signed-in macOS desktop session and check that the image is readable."
  elif [[ "${wallpaper_status}" == wallpaper-already-set ]]; then
    log "Desktop wallpaper is already cloud.jpg. Skipping."
  elif swift "${swift_file}" apply "${wallpaper}"; then
    log "Desktop wallpaper set to cloud.jpg."
  else
    explain_failure "Desktop wallpaper" "AppKit could not set the wallpaper on one or more displays." \
      "Confirm the image is readable, then re-run the wallpaper step from your desktop session."
  fi
}
