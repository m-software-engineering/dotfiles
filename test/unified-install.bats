#!/usr/bin/env bats
# Exercises the unified checkout with real Git and Stow while keeping every change in a disposable home.

# shellcheck disable=SC2154

# @description Point the installer at its real manifest and isolate the destination.
setup() {
  load "test_helper/common.bash"
  setup_installer_fixture
  export HOME="${TEST_HOME}/home with spaces"
  export DOTFILES_DIR="${PROJECT_ROOT}"
  mkdir -p "${HOME}"
}

function documented_plan_uses_the_checkout_and_never_writes_to_home { #@test
  run "${PROJECT_ROOT}/install.sh" --plan

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Dotfiles: ${PROJECT_ROOT}"* ]]
  [[ "${output}" == *"Stow packages: browser codex"* ]]
  [[ "${output}" == *"Preview only. No changes applied."* ]]
  [ -z "$(find "${HOME}" -mindepth 1 -print)" ]
}

function real_stow_installs_the_checkout_and_skips_repeat_application { #@test
  mkdir -p "${HOME}/.config/rex"
  printf '%s\n' '-- Local shortcuts' > "${HOME}/.config/rex/init.lua"

  run /bin/bash -c 'source "$1"; stow_packages <<< $'"'"'y\ny'"'"'; report_install_result' _ "${INSTALLER}"

  [ "${status}" -eq 0 ]
  [ -L "${HOME}/.gitconfig" ]
  [ -f "${HOME}/.config/git/ignore" ]
  [ -f "${HOME}/scripts/macos-appearance.sh" ]
  [ -L "${HOME}/.config/rex/Gruvbox Dark" ]
  [ "$(cat "${HOME}/.config/rex/init.lua")" = '-- Local shortcuts' ]
  [ -f "${HOME}/images/cloud.jpg" ]
  [ ! -e "${HOME}/installer" ]
  [ ! -e "${HOME}/tools" ]
  [ ! -e "${HOME}/test" ]
  diff -u "${PROJECT_ROOT}/git/.config/git/ignore" "${HOME}/.config/git/ignore"
  diff -u "${PROJECT_ROOT}/rex/.config/rex/Gruvbox Dark" "${HOME}/.config/rex/Gruvbox Dark"

  run /bin/bash -c 'source "$1"; stow_packages <<< y; report_install_result' _ "${INSTALLER}"
  [ "${status}" -eq 0 ]
  [[ "${output}" == *"already linked"* ]]
}

function real_stow_preserves_conflicting_user_files_until_approved { #@test
  printf 'fixture original\n' > "${HOME}/.gitconfig"
  run /bin/bash -c 'source "$1"; stow_packages <<< $'"'"'y\nn'"'"'; report_install_result' _ "${INSTALLER}"
  [ "${status}" -eq 0 ]
  [ "$(cat "${HOME}/.gitconfig")" = 'fixture original' ]
  [ ! -e "${HOME}/.dotfiles-backup" ]

  run /bin/bash -c 'source "$1"; stow_packages <<< $'"'"'y\ny'"'"'; report_install_result' _ "${INSTALLER}"
  [ "${status}" -eq 0 ]
  [ -L "${HOME}/.gitconfig" ]
  local original
  original="$(find "${HOME}/.dotfiles-backup" -name .gitconfig -type f)"
  [ "$(cat "${original}")" = 'fixture original' ]
}

function partial_backup_failure_restores_moved_files_and_never_calls_stow_apply { #@test
  printf 'original one\n' > "${HOME}/one"
  printf 'original two\n' > "${HOME}/two"

  run /bin/bash -c '
    source "$1"
    mv() {
      case "$3" in
        "$HOME/two") printf "fixture permission denied\n" >&2; return 1 ;;
      esac
      command mv "$@"
    }
    stow() { printf "STOW_APPLY_MUST_NOT_RUN\n"; return 0; }
    mkdir -p "$HOME/.dotfiles-backup"
    if backup_and_stow "$2" "$HOME/.dotfiles-backup"; then exit 99; fi
  ' _ "${INSTALLER}" $'existing target is not owned by stow: one\nexisting target is not owned by stow: two'

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"fixture permission denied"* ]]
  [[ "${output}" == *"Restored ${HOME}/one"* ]]
  [[ "${output}" != *STOW_APPLY_MUST_NOT_RUN* ]]
  [ "$(cat "${HOME}/one")" = 'original one' ]
  [ "$(cat "${HOME}/two")" = 'original two' ]
}

function override_launches_the_installer_from_the_selected_checkout { #@test
  local alternate="${TEST_HOME}/alternate checkout"
  mkdir -p "${alternate}"
  touch "${alternate}/Stowfile"
  cat > "${alternate}/install.sh" << 'STUB'
#!/bin/bash
printf 'selected=%s\n' "${DOTFILES_DIR}"
STUB

  run /bin/bash -c 'source "$1"; TARGET_DIR="$2"; use_selected_checkout' _ "${INSTALLER}" "${alternate}"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"selected=$(cd "${alternate}" && pwd -P)"* ]]
}

function failed_stow_apply_restores_originals_without_overwriting_a_new_target { #@test
  printf 'original one\n' > "${HOME}/one"
  printf 'original two\n' > "${HOME}/two"
  local review_dir="${HOME}/.dotfiles-backup"
  mkdir -p "${review_dir}"

  run /bin/bash -c '
    source "$1"
    stow() { printf "new target\n" > "$HOME/two"; return 1; }
    if backup_and_stow "$2" "$3"; then exit 99; fi
  ' _ "${INSTALLER}" $'existing target is not owned by stow: one\nexisting target is not owned by stow: two' "${review_dir}"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Restored ${HOME}/one"* ]]
  [[ "${output}" == *"Kept your original"* ]]
  [ "$(cat "${HOME}/one")" = "original one" ]
  [ "$(cat "${HOME}/two")" = "new target" ]
  [ "$(cat "${review_dir}"/backup.*/two)" = "original two" ]
}
