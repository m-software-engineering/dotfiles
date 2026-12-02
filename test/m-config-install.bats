#!/usr/bin/env bats
# Protects the installer entry options, package actions and idempotent setup behavior.

# shellcheck disable=SC2154

setup() {
  load "test_helper/common.bash"
  setup_installer_fixture
}

function help_exits_before_macos_and_tty_checks { #@test
  run bash "${INSTALLER}" --help
  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Usage: ./install.sh [options]"* ]]
  [[ "${output}" != *"macOS-only"* ]]
  [[ "${output}" != *"interactive terminal"* ]]
}

function help_works_from_the_documented_entrypoint { #@test
  run "${PROJECT_ROOT}/install.sh" --help
  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Usage: ./install.sh [options]"* ]]
}

function confirm_accepts_yes_answers { #@test
  local answer
  for answer in y Y yes YES YeS; do
    run bash -c 'source "$1"; printf "%s\n" "$2" | confirm "Proceed?"' _ "${INSTALLER}" "${answer}"
    [ "${status}" -eq 0 ]
    [ "${output}" = "Proceed? [y/N] " ]
  done
}

function confirm_rejects_empty_and_no_answers { #@test
  local answer
  for answer in "" n N no NO anything; do
    run bash -c 'source "$1"; printf "%s\n" "$2" | confirm "Proceed?"' _ "${INSTALLER}" "${answer}"
    [ "${status}" -eq 1 ]
    [ "${output}" = "Proceed? [y/N] " ]
  done
}

function confirm_suffix_is_rendered_once { #@test
  run bash -c 'source "$1"; printf "n\n" | confirm "Clone dotfiles repo?"' _ "${INSTALLER}"
  [ "${status}" -eq 1 ]
  [ "${output}" = "Clone dotfiles repo? [y/N] " ]
  [[ "${output}" != *"[y/N]  [y/N]"* ]]
}

function parse_args_accepts_supported_overrides { #@test
  parse_args --dotfiles-dir "${TEST_HOME}/custom-dotfiles" --repo-url "https://example.invalid/custom.git"

  [ "${TARGET_DIR}" = "${TEST_HOME}/custom-dotfiles" ]
  [ "${REPO_URL}" = "https://example.invalid/custom.git" ]
}

function parse_args_rejects_unknown_options { #@test
  run bash -c 'source "$1"; parse_args --wat' _ "${INSTALLER}"

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"Unknown option: --wat"* ]]
}

function script_path_resolves_dotfiles_script_package_paths { #@test
  TARGET_DIR="${TEST_HOME}/dotfiles"

  run script_path "macos-set-default-apps.sh"

  [ "${status}" -eq 0 ]
  [ "${output}" = "${TEST_HOME}/dotfiles/scripts/scripts/macos-set-default-apps.sh" ]
}

function script_path_resolves_macos_appearance_script { #@test
  TARGET_DIR="${TEST_HOME}/dotfiles"

  run script_path "macos-appearance.sh"

  [ "${status}" -eq 0 ]
  [ "${output}" = "${TEST_HOME}/dotfiles/scripts/scripts/macos-appearance.sh" ]
}

function brewfile_path_prefers_homebrew_package_brewfile { #@test
  TARGET_DIR="${TEST_HOME}/dotfiles"
  mkdir -p "${TARGET_DIR}/homebrew/.config/homebrew"
  touch "${TARGET_DIR}/Brewfile"
  touch "${TARGET_DIR}/homebrew/.config/homebrew/Brewfile"

  run brewfile_path

  [ "${status}" -eq 0 ]
  [ "${output}" = "${TARGET_DIR}/homebrew/.config/homebrew/Brewfile" ]
}

function brewfile_path_falls_back_to_legacy_root_brewfile { #@test
  TARGET_DIR="${TEST_HOME}/dotfiles"
  mkdir -p "${TARGET_DIR}"
  touch "${TARGET_DIR}/Brewfile"

  run brewfile_path

  [ "${status}" -eq 0 ]
  [ "${output}" = "${TARGET_DIR}/Brewfile" ]
}

function install_brew_bundle_uses_canonical_homebrew_package_brewfile { #@test
  local bin_dir="${BATS_TEST_TMPDIR}/bin"
  local brew_log="${BATS_TEST_TMPDIR}/brew.log"
  mkdir -p "${bin_dir}" "${DOTFILES_DIR}/homebrew/.config/homebrew"

  cat > "${DOTFILES_DIR}/homebrew/.config/homebrew/Brewfile" << 'EOF'
brew "git"
EOF

  cat > "${bin_dir}/brew" << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'args=%s\n' "$*" >> "${BREW_CALL_LOG}"
EOF
  chmod +x "${bin_dir}/brew"

  cat > "${bin_dir}/sudo" << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'sudo=%s\n' "$*" >> "${BREW_CALL_LOG}"
EOF
  chmod +x "${bin_dir}/sudo"

  export BREW_CALL_LOG="${brew_log}"
  PATH="${bin_dir}:${PATH}" run bash -c 'source "$1"; TARGET_DIR="$2"; printf "y\n" | install_brew_bundle' _ "${INSTALLER}" "${DOTFILES_DIR}"

  [ "${status}" -eq 0 ]
  [[ "$(cat "${brew_log}")" == *"sudo=-v"* ]]
  [[ "$(cat "${brew_log}")" == *"args=bundle --file ${DOTFILES_DIR}/homebrew/.config/homebrew/Brewfile"* ]]
}

function setup_desktop_wallpaper_skips_when_image_is_missing { #@test
  TARGET_DIR="${TEST_HOME}/dotfiles"

  run setup_desktop_wallpaper

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Wallpaper not found at ${TARGET_DIR}/images/images/cloud.jpg. Skipping."* ]]
}

function setup_desktop_wallpaper_declines_cleanly { #@test
  TARGET_DIR="${TEST_HOME}/dotfiles"
  mkdir -p "${TARGET_DIR}/images/images"
  printf 'jpeg\n' > "${TARGET_DIR}/images/images/cloud.jpg"
  mkdir -p "${TARGET_DIR}/scripts/scripts"
  touch "${TARGET_DIR}/scripts/scripts/macos-wallpaper.swift"

  run bash -c 'source "$1"; TARGET_DIR="$2"; printf "n\n" | setup_desktop_wallpaper' _ "${INSTALLER}" "${TARGET_DIR}"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Skipping desktop wallpaper."* ]]
}

function setup_desktop_wallpaper_applies_cloud_jpg_on_every_display { #@test
  TARGET_DIR="${TEST_HOME}/dotfiles"
  local bin_dir="${BATS_TEST_TMPDIR}/bin"
  local swift_log="${BATS_TEST_TMPDIR}/swift.log"
  mkdir -p "${TARGET_DIR}/images/images" "${bin_dir}"
  printf 'jpeg\n' > "${TARGET_DIR}/images/images/cloud.jpg"
  mkdir -p "${TARGET_DIR}/scripts/scripts"
  touch "${TARGET_DIR}/scripts/scripts/macos-wallpaper.swift"

  cat > "${bin_dir}/swift" << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'args=%s\n' "$*" >> "${SWIFT_CALL_LOG}"
EOF
  chmod +x "${bin_dir}/swift"

  export SWIFT_CALL_LOG="${swift_log}"
  PATH="${bin_dir}:${PATH}" run bash -c 'source "$1"; TARGET_DIR="$2"; printf "y\n" | setup_desktop_wallpaper' _ "${INSTALLER}" "${TARGET_DIR}"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Set cloud.jpg as the desktop wallpaper? [y/N]"* ]]
  [[ "${output}" == *"Desktop wallpaper set to cloud.jpg."* ]]
  [[ "$(cat "${swift_log}")" == *"apply ${TARGET_DIR}/images/images/cloud.jpg"* ]]
}

function install_vscodium_extensions_skips_when_script_is_missing { #@test
  TARGET_DIR="${TEST_HOME}/dotfiles"

  run install_vscodium_extensions

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"VSCodium extension installer not found"* ]]
}

function install_vscodium_extensions_skips_when_codium_is_missing { #@test
  TARGET_DIR="${TEST_HOME}/dotfiles"
  mkdir -p "${TARGET_DIR}/scripts/scripts"
  touch "${TARGET_DIR}/scripts/scripts/vscodium-install-extensions.sh"

  PATH="/usr/bin:/bin" run bash -c '
    source "$1"
    ensure_codium_on_path() { return 0; }
    TARGET_DIR="$2"
    install_vscodium_extensions
  ' _ "${INSTALLER}" "${TARGET_DIR}"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"codium command not found. Skipping"* ]]
}

function install_vscodium_extensions_declines_cleanly { #@test
  local bin_dir="${BATS_TEST_TMPDIR}/bin"
  local extensions_script="${DOTFILES_DIR}/scripts/scripts/vscodium-install-extensions.sh"
  local call_log="${BATS_TEST_TMPDIR}/vscodium.log"
  mkdir -p "${bin_dir}" "$(dirname "${extensions_script}")"
  printf '#!/usr/bin/env bash\nexit 0\n' > "${bin_dir}/codium"
  chmod +x "${bin_dir}/codium"
  cat > "${extensions_script}" << 'EOF'
#!/usr/bin/env bash
printf 'called\n' >"${VSCODIUM_CALL_LOG}"
EOF
  export VSCODIUM_CALL_LOG="${call_log}"

  PATH="${bin_dir}:${PATH}" run bash -c 'source "$1"; TARGET_DIR="$2"; printf "n\n" | install_vscodium_extensions' _ "${INSTALLER}" "${DOTFILES_DIR}"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Install missing VSCodium extensions from dotfiles? [y/N]"* ]]
  [[ "${output}" == *"Skipping VSCodium extension install."* ]]
  [ ! -f "${call_log}" ]
}

function install_vscodium_extensions_forwards_target_and_supports_repeat_runs { #@test
  local bin_dir="${BATS_TEST_TMPDIR}/bin"
  local extensions_script="${DOTFILES_DIR}/scripts/scripts/vscodium-install-extensions.sh"
  local call_log="${BATS_TEST_TMPDIR}/vscodium.log"
  mkdir -p "${bin_dir}" "$(dirname "${extensions_script}")"
  printf '#!/usr/bin/env bash\nexit 0\n' > "${bin_dir}/codium"
  chmod +x "${bin_dir}/codium"
  cat > "${extensions_script}" << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'DOTFILES_DIR=%s\n' "${DOTFILES_DIR:-}" >>"${VSCODIUM_CALL_LOG}"
EOF
  export VSCODIUM_CALL_LOG="${call_log}"

  PATH="${bin_dir}:${PATH}" run bash -c '
    source "$1"
    TARGET_DIR="$2"
    printf "y\n" | install_vscodium_extensions
    printf "y\n" | install_vscodium_extensions
  ' _ "${INSTALLER}" "${DOTFILES_DIR}"

  [ "${status}" -eq 0 ]
  [ "$(wc -l < "${call_log}" | tr -d ' ')" -eq 2 ]
  [ "$(sort -u "${call_log}")" = "DOTFILES_DIR=${DOTFILES_DIR}" ]
}

function install_vscodium_extensions_records_child_failures_without_aborting { #@test
  local bin_dir="${BATS_TEST_TMPDIR}/bin"
  local extensions_script="${DOTFILES_DIR}/scripts/scripts/vscodium-install-extensions.sh"
  mkdir -p "${bin_dir}" "$(dirname "${extensions_script}")"
  printf '#!/usr/bin/env bash\nexit 0\n' > "${bin_dir}/codium"
  chmod +x "${bin_dir}/codium"
  printf '#!/usr/bin/env bash\nexit 7\n' > "${extensions_script}"

  PATH="${bin_dir}:${PATH}" run bash -c 'source "$1"; TARGET_DIR="$2"; install_vscodium_extensions <<< "y"; echo NEXT_STEP_RAN; report_install_result' _ "${INSTALLER}" "${DOTFILES_DIR}"

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"NEXT_STEP_RAN"* ]]
  [[ "${output}" == *"Failed: VSCodium extension install"* ]]
}

function setup_homebrew_maintenance_skips_when_files_are_missing { #@test
  run setup_homebrew_maintenance

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Homebrew maintenance LaunchAgent or script not found"* ]]
}

function setup_homebrew_maintenance_bootstraps_after_confirmation { #@test
  local bin_dir="${BATS_TEST_TMPDIR}/bin"
  local launchctl_log="${BATS_TEST_TMPDIR}/launchctl.log"
  local uid
  uid="$(id -u)"
  mkdir -p "${bin_dir}" "${HOME}/Library/LaunchAgents" "${HOME}/.config/homebrew"
  touch "${HOME}/Library/LaunchAgents/com.m-software-engineering.homebrew-maintenance.plist"
  touch "${HOME}/.config/homebrew/homebrew-maintenance.sh"

  cat > "${bin_dir}/launchctl" << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'args=%s\n' "$*" >> "${LAUNCHCTL_CALL_LOG}"
if [[ "${1}" == "print" ]]; then
  exit 113
fi
EOF
  chmod +x "${bin_dir}/launchctl"

  export LAUNCHCTL_CALL_LOG="${launchctl_log}"
  PATH="${bin_dir}:${PATH}" run bash -c 'source "$1"; printf "y\n" | setup_homebrew_maintenance' _ "${INSTALLER}"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Enable daily Homebrew maintenance LaunchAgent? [y/N]"* ]]
  grep -F "args=print gui/${uid}/com.m-software-engineering.homebrew-maintenance" "${launchctl_log}"
  grep -F "args=bootstrap gui/${uid} ${HOME}/Library/LaunchAgents/com.m-software-engineering.homebrew-maintenance.plist" "${launchctl_log}"
  grep -F "args=enable gui/${uid}/com.m-software-engineering.homebrew-maintenance" "${launchctl_log}"
}

function setup_homebrew_maintenance_declines_cleanly { #@test
  local bin_dir="${BATS_TEST_TMPDIR}/bin"
  local launchctl_log="${BATS_TEST_TMPDIR}/launchctl.log"
  mkdir -p "${bin_dir}" "${HOME}/Library/LaunchAgents" "${HOME}/.config/homebrew"
  touch "${HOME}/Library/LaunchAgents/com.m-software-engineering.homebrew-maintenance.plist"
  touch "${HOME}/.config/homebrew/homebrew-maintenance.sh"

  cat > "${bin_dir}/launchctl" << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'args=%s\n' "$*" >> "${LAUNCHCTL_CALL_LOG}"
if [[ "${1}" == "print" ]]; then
  exit 113
fi
EOF
  chmod +x "${bin_dir}/launchctl"

  export LAUNCHCTL_CALL_LOG="${launchctl_log}"
  PATH="${bin_dir}:${PATH}" run bash -c 'source "$1"; printf "n\n" | setup_homebrew_maintenance' _ "${INSTALLER}"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Skipping scheduled Homebrew maintenance setup."* ]]
  [[ "$(cat "${launchctl_log}")" != *"args=bootstrap"* ]]
  [[ "$(cat "${launchctl_log}")" != *"args=enable"* ]]
}

function setup_homebrew_maintenance_skips_when_already_loaded { #@test
  local bin_dir="${BATS_TEST_TMPDIR}/bin"
  local launchctl_log="${BATS_TEST_TMPDIR}/launchctl.log"
  mkdir -p "${bin_dir}" "${HOME}/Library/LaunchAgents" "${HOME}/.config/homebrew"
  touch "${HOME}/Library/LaunchAgents/com.m-software-engineering.homebrew-maintenance.plist"
  touch "${HOME}/.config/homebrew/homebrew-maintenance.sh"

  cat > "${bin_dir}/launchctl" << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'args=%s\n' "$*" >> "${LAUNCHCTL_CALL_LOG}"
if [[ "${1}" != "print" ]]; then
  exit 2
fi
EOF
  chmod +x "${bin_dir}/launchctl"

  export LAUNCHCTL_CALL_LOG="${launchctl_log}"
  PATH="${bin_dir}:${PATH}" run setup_homebrew_maintenance

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Homebrew maintenance LaunchAgent is already loaded."* ]]
  [[ "$(cat "${launchctl_log}")" != *"args=bootstrap"* ]]
  [[ "$(cat "${launchctl_log}")" != *"args=enable"* ]]
}

function app_defaults_skips_a_legacy_script_even_if_confirmed { #@test
  local script
  script="$(script_path "macos-set-default-apps.sh")"
  mkdir -p "$(dirname "${script}")"
  printf '#!/bin/sh\necho LEGACY_SCRIPT_RAN\n' > "${script}"

  run setup_app_defaults <<< "y"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Update ${TARGET_DIR} before setting app defaults."* ]]
  [[ "${output}" != *"LEGACY_SCRIPT_RAN"* ]]
}

function app_defaults_records_native_script_failure_and_continues { #@test
  local script
  local bin_dir="${BATS_TEST_TMPDIR}/bin"
  script="$(script_path "macos-set-default-apps.sh")"
  mkdir -p "$(dirname "${script}")" "${bin_dir}"
  touch "$(script_path "macos-set-default-apps.swift")"
  printf '#!/bin/sh\necho "PDF: permission denied" >&2\nexit 7\n' > "${script}"
  printf '#!/bin/sh\nexit 0\n' > "${bin_dir}/swift"
  chmod +x "${bin_dir}/swift"

  PATH="${bin_dir}:${PATH}" run bash -c 'source "$1"; setup_app_defaults <<< "y"; echo NEXT_STEP_RAN; report_install_result' _ "${INSTALLER}"

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"PDF: permission denied"* ]]
  [[ "${output}" == *"NEXT_STEP_RAN"* ]]
  [[ "${output}" == *"- Default app setup"* ]]
}

function safari_guide_is_reported_only_after_it_is_linked { #@test
  local guide="${TARGET_DIR}/browser/browser/safari/SETUP.md"
  mkdir -p "$(dirname "${guide}")"
  touch "${guide}"

  run show_safari_setup_guide
  [ "${status}" -eq 0 ]
  [ -z "${output}" ]

  ln -s "${TARGET_DIR}/browser/browser" "${HOME}/browser"
  run show_safari_setup_guide
  [ "${status}" -eq 0 ]
  [[ "${output}" == *"${HOME}/browser/safari/SETUP.md"* ]]
}

function manifest_lists_only_selected_stow_packages { #@test
  mkdir -p "${TARGET_DIR}"/{browser,git,zsh,test,installer}
  printf '# fixture manifest\nbrowser\ngit\nzsh\n' > "${TARGET_DIR}/Stowfile"

  run discover_stow_packages

  [ "${status}" -eq 0 ]
  [ "${output}" = $'browser\ngit\nzsh' ]
}

function manifest_refuses_a_missing_package { #@test
  mkdir -p "${TARGET_DIR}/git"
  printf 'git\nbrowser\n' > "${TARGET_DIR}/Stowfile"

  run discover_stow_packages

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"Invalid or missing Stow package browser"* ]]
}

function require_interactive_tty_fails_without_tty { #@test
  run bash -c 'source "$1"; require_interactive_tty' _ "${INSTALLER}"

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"This installer requires an interactive terminal (TTY)."* ]]
  [[ "${output}" == *"run ./install.sh"* ]]
}

function clone_repo_skips_existing_git_repo { #@test
  TARGET_DIR="${TEST_HOME}/dotfiles"
  git init -q "${TARGET_DIR}"

  run clone_repo

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Repo already exists. Skipping clone."* ]]
}

function clone_repo_rejects_existing_non_git_path { #@test
  TARGET_DIR="${TEST_HOME}/dotfiles"
  mkdir -p "${TARGET_DIR}"

  run bash -c 'source "$1"; TARGET_DIR="$2"; clone_repo' _ "${INSTALLER}" "${TARGET_DIR}"

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"exists but is not a git repo"* ]]
}

function append_words_adds_missing_words_without_duplicates { #@test
  run append_words "alpha beta" beta gamma alpha delta

  [ "${status}" -eq 0 ]
  [ "${output}" = "alpha beta gamma delta" ]
}

function stow_packages_passes_macos_metadata_ignore_patterns { #@test
  local bin_dir="${BATS_TEST_TMPDIR}/bin"
  local stow_log="${BATS_TEST_TMPDIR}/stow.log"
  mkdir -p "${bin_dir}" "${DOTFILES_DIR}/git"
  printf 'git\n' > "${DOTFILES_DIR}/Stowfile"

  cat > "${bin_dir}/stow" << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'args=%s\n' "$*" >> "${STOW_CALL_LOG}"
EOF
  chmod +x "${bin_dir}/stow"

  export STOW_CALL_LOG="${stow_log}"
  PATH="${bin_dir}:${PATH}" run bash -c 'source "$1"; TARGET_DIR="$2"; printf "y\ny\n" | stow_packages' _ "${INSTALLER}" "${DOTFILES_DIR}"

  [ "${status}" -eq 0 ]
  grep -F -- "--ignore=\\.DS_Store$" "${stow_log}"
  grep -F -- "--ignore=\\._[^/]+$" "${stow_log}"
}

function stow_packages_backs_up_symlink_conflicts_after_confirmation { #@test
  local bin_dir="${BATS_TEST_TMPDIR}/bin"
  local stow_log="${BATS_TEST_TMPDIR}/stow.log"
  local backup_link
  mkdir -p "${bin_dir}" "${DOTFILES_DIR}/scripts/scripts"
  printf 'scripts\n' > "${DOTFILES_DIR}/Stowfile"
  touch "${DOTFILES_DIR}/scripts/scripts/tool.sh"
  ln -s old-dotfiles/scripts "${HOME}/scripts"

  cat > "${bin_dir}/stow" << 'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'args=%s\n' "$*" >> "${STOW_CALL_LOG}"
if [[ " $* " == *" -n "* ]]; then
  printf 'WARNING! stowing scripts would cause conflicts:\n' >&2
  printf '  * existing target is not owned by stow: scripts\n' >&2
  exit 1
fi
EOF
  chmod +x "${bin_dir}/stow"

  export STOW_CALL_LOG="${stow_log}"
  PATH="${bin_dir}:${PATH}" run bash -c 'source "$1"; TARGET_DIR="$2"; printf "y\ny\n" | stow_packages' _ "${INSTALLER}" "${DOTFILES_DIR}"

  [ "${status}" -eq 0 ]
  [ ! -L "${HOME}/scripts" ]
  backup_link="$(find "${HOME}/.dotfiles-backup" -name scripts -type l -print | head -n 1)"
  [ -n "${backup_link}" ]
  grep -F -- "args=-v -d ${DOTFILES_DIR}" "${stow_log}"
}

function run_brew_bundle_skips_stale_taps_and_installs_migrated_codex_cask { #@test
  local bin_dir="${BATS_TEST_TMPDIR}/bin"
  local brew_log="${BATS_TEST_TMPDIR}/brew.log"
  mkdir -p "${bin_dir}" "${DOTFILES_DIR}"

  cat > "${DOTFILES_DIR}/Brewfile" << 'EOF'
tap "homebrew/bundle"
tap "homebrew/cask"
tap "homebrew/cask-fonts"
tap "homebrew/core"
brew "git"
brew "codex"
cask "wezterm"
EOF

  cat > "${bin_dir}/brew" << 'EOF'
#!/usr/bin/env bash
set -euo pipefail

printf 'args=%s\n' "$*" >> "${BREW_CALL_LOG}"
if [[ "${1}" == "bundle" ]]; then
  printf 'tap_skip=%s\n' "${HOMEBREW_BUNDLE_TAP_SKIP:-}" >> "${BREW_CALL_LOG}"
  printf 'brew_skip=%s\n' "${HOMEBREW_BUNDLE_BREW_SKIP:-}" >> "${BREW_CALL_LOG}"
elif [[ "${1}" == "install" && "${2}" == "--cask" && "${3}" == "codex" ]]; then
  printf 'installed_codex_cask=true\n' >> "${BREW_CALL_LOG}"
else
  exit 2
fi
EOF
  chmod +x "${bin_dir}/brew"

  export BREW_CALL_LOG="${brew_log}"
  PATH="${bin_dir}:${PATH}" run run_brew_bundle "${DOTFILES_DIR}/Brewfile"

  [ "${status}" -eq 0 ]
  [[ "$(cat "${brew_log}")" == *"args=bundle --file ${DOTFILES_DIR}/Brewfile"* ]]
  [[ "$(cat "${brew_log}")" == *"tap_skip=homebrew/bundle homebrew/cask homebrew/cask-fonts homebrew/core"* ]]
  [[ "$(cat "${brew_log}")" == *"brew_skip=codex"* ]]
  [[ "$(cat "${brew_log}")" == *"args=install --cask codex"* ]]
  [[ "$(cat "${brew_log}")" == *"installed_codex_cask=true"* ]]
}

function run_brew_bundle_does_not_reinstall_codex_when_cask_entry_exists { #@test
  local bin_dir="${BATS_TEST_TMPDIR}/bin"
  local brew_log="${BATS_TEST_TMPDIR}/brew.log"
  mkdir -p "${bin_dir}" "${DOTFILES_DIR}"

  cat > "${DOTFILES_DIR}/Brewfile" << 'EOF'
brew "codex"
cask "codex"
EOF

  cat > "${bin_dir}/brew" << 'EOF'
#!/usr/bin/env bash
set -euo pipefail

printf 'args=%s\n' "$*" >> "${BREW_CALL_LOG}"
if [[ "${1}" != "bundle" ]]; then
  exit 2
fi
EOF
  chmod +x "${bin_dir}/brew"

  export BREW_CALL_LOG="${brew_log}"
  PATH="${bin_dir}:${PATH}" run run_brew_bundle "${DOTFILES_DIR}/Brewfile"

  [ "${status}" -eq 0 ]
  [[ "$(cat "${brew_log}")" == *"args=bundle --file ${DOTFILES_DIR}/Brewfile"* ]]
  [[ "$(cat "${brew_log}")" != *"args=install --cask codex"* ]]
}
