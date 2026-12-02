#!/usr/bin/env bash
# Shares preference parsing and preview behavior so each macOS profile can stay independent.

# @description Describe the common options shared by the independent preference profiles.
# @arg $1 string Script path used in the help text.
# @arg $2 string Profile description.
macos_defaults_usage() {
  cat << EOF
Usage: ${1##*/} [options]

${2}

Options:
  --dry-run     Print intended changes without applying them
  --no-restart  Leave running UI agents alone
  -h, --help    Show this help message
EOF
}

# @description Print a consistent progress message.
# @arg $1 string Message to display.
macos_defaults_log() {
  printf '==> %s\n' "$1"
}

# @description Run a command or print it shell-escaped during a preview.
# @arg $@ string Command and arguments.
macos_defaults_run() {
  if [[ "${MACOS_DEFAULTS_DRY_RUN:-0}" -eq 1 ]]; then
    printf '[DRY] %q' "$1"
    shift
    local arg
    for arg in "$@"; do
      printf ' %q' "${arg}"
    done
    printf '\n'
    return 0
  fi
  "$@"
}

# @description Write a typed preference while respecting preview mode.
# @arg $1 string Preference domain.
# @arg $2 string Preference key.
# @arg $3 string Type accepted by defaults, including its leading hyphen.
# @arg $4 string Preference value.
macos_defaults_write() {
  macos_defaults_run defaults write "$1" "$2" "$3" "$4"
}

# @description Remove an optional preference override if it is currently set.
# @arg $1 string Preference domain.
# @arg $2 string Preference key.
macos_defaults_delete_if_present() {
  # An unset optional key makes `defaults read` fail on a clean installation.
  if defaults read "$1" "$2" > /dev/null 2>&1; then
    macos_defaults_run defaults delete "$1" "$2"
  elif [[ "${MACOS_DEFAULTS_DRY_RUN:-0}" -eq 1 ]]; then
    printf '[DRY] skip missing key: %s %s\n' "$1" "$2"
  fi
}

# @description Refresh only the agents affected by a profile unless restarts were disabled.
# @arg $@ string Names accepted by killall.
macos_defaults_restart_agents() {
  if [[ "${MACOS_DEFAULTS_NO_RESTART:-0}" -eq 1 ]]; then
    macos_defaults_log "Skipping UI agent restarts."
    return 0
  fi
  local agent
  for agent in "$@"; do
    # A stopped agent is normal; keep successful preference writes and report the refresh failure.
    if ! macos_defaults_run killall "${agent}"; then
      printf 'Could not restart %s. Reopen affected applications to pick up the preferences.\n' "${agent}" >&2
    fi
  done
}

# @description Validate options and platform before running one preference group.
# @arg $1 string Entry-point script path.
# @arg $2 string Profile description.
# @arg $3 string Function that applies only this group's preferences.
# @arg $@ string CLI options following the three required arguments.
# @exitcode 2 Invalid options.
# @exitcode 1 Unsupported platform.
macos_defaults_run_profile() {
  local script_path="$1"
  local description="$2"
  local apply_function="$3"
  shift 3
  MACOS_DEFAULTS_DRY_RUN=0
  MACOS_DEFAULTS_NO_RESTART=0
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --dry-run) MACOS_DEFAULTS_DRY_RUN=1 ;;
      --no-restart) MACOS_DEFAULTS_NO_RESTART=1 ;;
      -h | --help)
        macos_defaults_usage "${script_path}" "${description}"
        return 0
        ;;
      *)
        printf 'Unknown option: %s\n' "$1" >&2
        macos_defaults_usage "${script_path}" "${description}" >&2
        return 2
        ;;
    esac
    shift
  done
  if [[ "$(uname -s)" != Darwin ]]; then
    printf 'This script is macOS-only.\n' >&2
    return 1
  fi
  macos_defaults_log "${description}"
  "${apply_function}"
  macos_defaults_log "${script_path##*/} complete. Reopen affected applications as needed."
}
