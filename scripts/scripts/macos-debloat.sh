#!/bin/bash
# Guards the cleanup command against unintended deletion and sourcing side effects.

# Previews storage maintenance and asks before applying changes so the user can review each category.

# @description Set conservative menu choices before prompting for optional cleanup.
initialize_defaults() {
  DRY_RUN=1
  NEED_SUDO=0

  ACTION_EMPTY_TRASH=0
  ACTION_USER_LOGS=1
  ACTION_SYSTEM_LOGS=0
  ACTION_USER_CACHES_TARGETED=1
  ACTION_IOS_BACKUPS=0

  ACTION_BREW_CLEANUP=0
  ACTION_DEV_CLEAN=0
  ACTION_PKG_CACHES=0
  ACTION_MAVEN=0

  ACTION_TM_THIN=0
  TM_THIN_GB=15
  ACTION_TM_DELETE_ALL=0

  ACTION_DNS_FLUSH=0
  ACTION_SPOTLIGHT_REINDEX=0
}

# ---------- helpers ----------
log() { printf "%s %s\n" "$(date '+%Y-%m-%d %H:%M:%S')" "$*" | tee -a "$LOG_FILE"; }
warn() { log "WARN: $*"; }
die() {
  log "ERROR: $*"
  exit 1
}

need_cmd() { command -v "$1" > /dev/null 2>&1; }
is_macos() { [[ "$(uname -s)" == "Darwin" ]]; }
is_privileged() { [[ "$EUID" -eq 0 ]]; }

human_df() { df -h / | tail -n 1 | awk '{print "Disk: used=" $3 " free=" $4 " (" $5 " used)"}'; }

# y/N prompt
ask_yn() {
  local prompt="$1"
  local default_no="${2:-1}" # 1 => default No, 0 => default Yes
  local ans=""
  while true; do
    if [[ "$default_no" -eq 1 ]]; then
      read -r -p "$prompt [y/N]: " ans || return 1
      ans="${ans:-N}"
    else
      read -r -p "$prompt [Y/n]: " ans || return 1
      ans="${ans:-Y}"
    fi
    case "${ans}" in
      [yY] | [yY][eE][sS]) return 0 ;;
      [nN] | [nN][oO]) return 1 ;;
      *) echo "Please answer y or n." ;;
    esac
  done
}

# Determine target user/home even if script is run via sudo
get_target_user_and_home() {
  local user home
  if [[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]]; then
    user="$SUDO_USER"
  else
    user="$(id -un)"
  fi

  if need_cmd dscl; then
    home="$(dscl . -read "/Users/$user" NFSHomeDirectory 2> /dev/null | awk '{print $2}' || true)"
  fi
  if [[ -z "${home:-}" ]]; then
    home="$HOME"
  fi

  echo "$user|$home"
}

# If we need sudo, ask once and keep-alive during run
ensure_sudo() {
  if [[ "$NEED_SUDO" -eq 0 ]]; then
    return 0
  fi
  log "Requesting sudo privileges for selected actions..."
  if [[ "$DRY_RUN" -eq 1 ]]; then
    # In dry-run we still may want to validate sudo works if user chose sudo actions,
    # but do not force it. Ask politely.
    if ask_yn "Some selected actions require sudo. Do you want to authenticate sudo now to confirm it will work?" 1; then
      sudo -v
      keep_sudo_alive &
      SUDO_KEEPALIVE_PID=$!
    else
      warn "Skipping sudo authentication in dry-run. Apply run may ask for sudo."
    fi
  else
    sudo -v
    keep_sudo_alive &
    SUDO_KEEPALIVE_PID=$!
  fi
}

keep_sudo_alive() {
  while true; do
    sudo -n true > /dev/null 2>&1 || exit 0
    sleep 60
  done
}

cleanup_keepalive() {
  if [[ -n "${SUDO_KEEPALIVE_PID:-}" ]]; then
    kill "$SUDO_KEEPALIVE_PID" > /dev/null 2>&1 || true
  fi
}
find_delete_files_older_than_days() {
  local base="$1"
  local days="$2"
  if [[ ! -d "$base" ]]; then
    return 0
  fi
  if [[ "$DRY_RUN" -eq 1 ]]; then
    log "[DRY] Would delete files older than $days days in: $base"
    find "$base" -type f -mtime +"$days" -print | sed 's/^/[DRY] would delete: /' | tee -a "$LOG_FILE"
  else
    log "Deleting files older than $days days in: $base"
    find "$base" -type f -mtime +"$days" -delete
  fi
}

# @description Let the native helper preview or apply one recoverable file-cleanup policy.
run_file_cleanup() {
  local group="$1"
  local home="$2"
  local mode=preview
  [[ "${DRY_RUN}" -eq 1 ]] || mode=apply
  local script_dir
  script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)" || return 1
  if ! need_cmd swift; then
    printf 'Swift is required for %s. Install Xcode Command Line Tools and retry.\n' "${group}" >&2
    return 1
  fi
  swift "${script_dir}/macos-cleanup-files.swift" "${mode}" "${group}" "${home}" | tee -a "${LOG_FILE}"
}

# ---------- actions ----------
cleanup_user_logs() {
  local home="$1"
  find_delete_files_older_than_days "$home/Library/Logs" 30
}

cleanup_system_logs() {
  # conservative: only /Library/Logs, not /var/log, and may be SIP-restricted
  find_delete_files_older_than_days "/Library/Logs" 30
}

# @description Keep the newest backup per device and send only eligible older copies to Trash.
cleanup_ios_backups() { run_file_cleanup ios-backups "$1"; }

# @description Clean known rebuildable user caches while leaving the rest of Library intact.
cleanup_user_caches_targeted() { run_file_cleanup user-caches "$1"; }

empty_trash() {
  local home="${1:-}"
  local normalized_home
  local canonical_home
  local trash

  if [[ -z "$home" || "$home" != /* ]]; then
    warn "Refusing to empty Trash for an unsafe home path."
    return 1
  fi
  if is_privileged; then
    warn "Refusing to empty Trash with root privileges."
    return 1
  fi

  normalized_home="$home"
  while [[ "$normalized_home" != "/" && "$normalized_home" == */ ]]; do
    normalized_home="${normalized_home%/}"
  done

  if ! canonical_home="$(cd -P -- "$normalized_home" 2> /dev/null && pwd -P)"; then
    warn "Refusing to empty Trash for an unsafe home path."
    return 1
  fi
  if [[ "$canonical_home" =~ ^/+$ || "$canonical_home" != "$normalized_home" ]]; then
    warn "Refusing to empty Trash for an unsafe home path."
    return 1
  fi

  trash="$canonical_home/.Trash"
  if [[ -L "$trash" ]]; then
    warn "Refusing to empty symlinked Trash: $trash"
    return 1
  fi
  if [[ ! -d "$trash" ]]; then
    return 0
  fi

  (
    local opened_trash
    if ! cd -P -- "$trash" 2> /dev/null; then
      warn "Refusing to empty Trash after failing to enter it: $trash"
      return 1
    fi
    if ! opened_trash="$(pwd -P)" || [[ "$opened_trash" != "$trash" ]]; then
      warn "Refusing to empty Trash after its path changed: $trash"
      return 1
    fi

    log "Emptying user Trash..."
    if [[ "$DRY_RUN" -eq 1 ]]; then
      log "[DRY] Would delete contents of: $trash"
      find . -mindepth 1 -maxdepth 1 -print |
        while IFS= read -r child; do
          printf '[DRY] would delete: %s/%s\n' "$trash" "${child#./}"
        done | tee -a "$LOG_FILE" > /dev/null
    else
      find . -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
    fi
  )
}

homebrew_cleanup() {
  need_cmd brew || {
    warn "Homebrew not found; skipping."
    return 0
  }
  log "Homebrew: cleanup (--prune=all)."
  if [[ "$DRY_RUN" -eq 1 ]]; then
    # brew supports -n for dry run
    brew cleanup --prune=all -n 2> /dev/null | tee -a "$LOG_FILE"
  else
    brew cleanup --prune=all
  fi
}

# @description Clean rebuildable developer caches and always preserve Xcode release archives.
dev_cleanup() { run_file_cleanup developer-caches "$1"; }

# @description Run the cache tools the user has installed and propagate any failure.
pkg_cache_cleanup() {
  local home="$1"
  local status=0
  if need_cmd npm; then run_cleanup_command npm cache clean --force || status=1; fi
  if need_cmd yarn; then run_cleanup_command yarn cache clean || status=1; fi
  if need_cmd pnpm; then run_cleanup_command pnpm store prune || status=1; fi
  run_file_cleanup package-caches "${home}" || status=1
  return "${status}"
}

# @description Share command formatting between the preview and apply modes.
run_cleanup_command() {
  if [[ "${DRY_RUN}" -eq 1 ]]; then
    printf 'Would run:'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

tm_thin_snapshots() {
  # tmutil needs sudo for some operations
  local bytes=$((TM_THIN_GB * 1000 * 1000 * 1000))
  log "Time Machine local snapshots: thinning by approx ${TM_THIN_GB}GB (often reduces 'System Data')."
  if [[ "$DRY_RUN" -eq 1 ]]; then
    log "[DRY] tmutil listlocalsnapshots /"
    log "[DRY] sudo tmutil thinlocalsnapshots / $bytes 4"
  else
    tmutil listlocalsnapshots / || true
    sudo tmutil thinlocalsnapshots / "$bytes" 4 || true
  fi
}

tm_delete_all_snapshots() {
  log "Time Machine local snapshots: deleting ALL local snapshots (aggressive)."
  if [[ "$DRY_RUN" -eq 1 ]]; then
    log "[DRY] tmutil listlocalsnapshotdates"
    log "[DRY] sudo tmutil deletelocalsnapshots <date> (for each date)"
    return 0
  fi

  local dates
  local snapshots
  snapshots="$(tmutil listlocalsnapshotdates)" || return 1
  dates="$(awk '/^[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}$/' <<< "${snapshots}")"
  if [[ -z "$dates" ]]; then
    log "No local snapshots found."
    return 0
  fi
  local failures=0
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue
    sudo tmutil deletelocalsnapshots "$d" || failures=1
  done <<< "$dates"
  return "${failures}"
}

dns_flush() {
  log "Flushing DNS cache..."
  if [[ "$DRY_RUN" -eq 1 ]]; then
    log "[DRY] sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder"
  else
    sudo dscacheutil -flushcache && sudo killall -HUP mDNSResponder
  fi
}

spotlight_reindex() {
  log "Spotlight reindex..."
  if [[ "$DRY_RUN" -eq 1 ]]; then
    log "[DRY] sudo mdutil -a -i off; sudo mdutil -a -i on; sudo mdutil -aE"
  else
    sudo mdutil -a -i off && sudo mdutil -a -i on && sudo mdutil -aE
  fi
}

# ---------- interactive configuration ----------
show_plan() {
  log "Planned actions:"
  echo "  - User logs (>30 days):            $([[ $ACTION_USER_LOGS -eq 1 ]] && echo YES || echo NO)"
  echo "  - System logs (/Library/Logs):     $([[ $ACTION_SYSTEM_LOGS -eq 1 ]] && echo YES || echo NO)"
  echo "  - Targeted user caches:            $([[ $ACTION_USER_CACHES_TARGETED -eq 1 ]] && echo YES || echo NO)"
  echo "  - Old iOS backups to Trash:         $([[ $ACTION_IOS_BACKUPS -eq 1 ]] && echo YES || echo NO)"
  echo "  - Empty Trash:                     $([[ $ACTION_EMPTY_TRASH -eq 1 ]] && echo YES || echo NO)"
  echo "  - Homebrew cleanup:                $([[ $ACTION_BREW_CLEANUP -eq 1 ]] && echo YES || echo NO)"
  echo "  - Dev cleanup (Xcode etc.):        $([[ $ACTION_DEV_CLEAN -eq 1 ]] && echo YES || echo NO)"
  echo "  - Package manager caches:          $([[ $ACTION_PKG_CACHES -eq 1 ]] && echo YES || echo NO)"
  echo "  - Maven local repository to Trash: $([[ $ACTION_MAVEN -eq 1 ]] && echo YES || echo NO)"
  echo "  - Time Machine thin snapshots:     $([[ $ACTION_TM_THIN -eq 1 ]] && echo YES || echo NO) (GB=$TM_THIN_GB)"
  echo "  - Time Machine delete ALL:         $([[ $ACTION_TM_DELETE_ALL -eq 1 ]] && echo YES || echo NO)"
  echo "  - DNS flush:                       $([[ $ACTION_DNS_FLUSH -eq 1 ]] && echo YES || echo NO)"
  echo "  - Spotlight reindex:               $([[ $ACTION_SPOTLIGHT_REINDEX -eq 1 ]] && echo YES || echo NO)"
}

interactive_setup() {
  echo "macOS Debloat / Cleanup (interactive)"
  echo "Log file: $LOG_FILE"
  echo

  echo "Choose which categories to preview. Applying changes requires a separate confirmation."
  echo

  # Core set (safe defaults)
  if ask_yn "Delete user log files older than 30 days (~/Library/Logs)?" 0; then ACTION_USER_LOGS=1; else ACTION_USER_LOGS=0; fi
  if ask_yn "Move iOS backups older than 180 days to Trash (keep each device’s newest backup)?" 1; then ACTION_IOS_BACKUPS=1; else ACTION_IOS_BACKUPS=0; fi
  if ask_yn "Clean targeted safe caches (Safari/WebKit + common caches)?" 0; then ACTION_USER_CACHES_TARGETED=1; else ACTION_USER_CACHES_TARGETED=0; fi
  if ask_yn "Empty Trash?" 1; then ACTION_EMPTY_TRASH=1; else ACTION_EMPTY_TRASH=0; fi

  echo
  echo "Optional (can free more space):"
  if ask_yn "Run Homebrew cleanup (brew cleanup --prune=all)?" 1; then ACTION_BREW_CLEANUP=1; else ACTION_BREW_CLEANUP=0; fi
  if ask_yn "Clean rebuildable developer caches (keeps Xcode Archives)?" 1; then ACTION_DEV_CLEAN=1; else ACTION_DEV_CLEAN=0; fi
  if ask_yn "Clean package manager caches (npm/yarn/pnpm/pip/cargo/gradle)?" 1; then ACTION_PKG_CACHES=1; else ACTION_PKG_CACHES=0; fi
  if ask_yn "Move Maven's local repository to Trash? Locally built artifacts may be stored there." 1; then ACTION_MAVEN=1; else ACTION_MAVEN=0; fi

  echo
  echo "System Data / Time Machine snapshots (often helps when 'System Data' is large):"
  if ask_yn "Thin local Time Machine snapshots (recommended before deleting all)?" 1; then
    ACTION_TM_THIN=1
    read -r -p "How many GB to try to free by thinning snapshots? (default 15): " TM_THIN_GB_IN
    TM_THIN_GB_IN="${TM_THIN_GB_IN:-15}"
    if [[ "$TM_THIN_GB_IN" =~ ^[0-9]+$ ]]; then
      TM_THIN_GB="$TM_THIN_GB_IN"
    else
      warn "Invalid number; using default 15 GB."
      TM_THIN_GB=15
    fi
  else
    ACTION_TM_THIN=0
  fi

  if ask_yn "Delete ALL local Time Machine snapshots? (aggressive, use only if you know you want this)" 1; then
    ACTION_TM_DELETE_ALL=1
  else
    ACTION_TM_DELETE_ALL=0
  fi

  echo
  echo "Troubleshooting (not necessary for debloat; optional):"
  if ask_yn "Flush DNS cache?" 1; then ACTION_DNS_FLUSH=1; else ACTION_DNS_FLUSH=0; fi
  if ask_yn "Reindex Spotlight? (can take time and increase disk activity temporarily)" 1; then ACTION_SPOTLIGHT_REINDEX=1; else ACTION_SPOTLIGHT_REINDEX=0; fi

  echo
  echo "Advanced:"
  if ask_yn "Also delete old system log files in /Library/Logs (may be restricted by SIP)?" 1; then ACTION_SYSTEM_LOGS=1; else ACTION_SYSTEM_LOGS=0; fi
}

determine_if_sudo_needed() {
  NEED_SUDO=0
  if [[ $ACTION_SYSTEM_LOGS -eq 1 ]]; then NEED_SUDO=1; fi
  if [[ $ACTION_TM_THIN -eq 1 || $ACTION_TM_DELETE_ALL -eq 1 ]]; then NEED_SUDO=1; fi
  if [[ $ACTION_DNS_FLUSH -eq 1 || $ACTION_SPOTLIGHT_REINDEX -eq 1 ]]; then NEED_SUDO=1; fi
}

# @description Record a failed cleanup category without losing results from the others.
run_cleanup_step() {
  local label="$1"
  shift
  if ! "$@"; then
    cleanup_failures+=("${label}")
    warn "Failed: ${label}. Review the command output above."
  fi
}

# @description Run the selected categories, emptying existing Trash before adding recoverable files.
run_plan() {
  local home="$1"
  local cleanup_failures=()
  log "$(human_df)"

  if [[ $ACTION_EMPTY_TRASH -eq 1 ]]; then run_cleanup_step "Empty existing Trash" empty_trash "$home"; fi
  if [[ $ACTION_USER_LOGS -eq 1 ]]; then run_cleanup_step "User logs" cleanup_user_logs "$home"; fi
  if [[ $ACTION_SYSTEM_LOGS -eq 1 ]]; then run_cleanup_step "System logs" cleanup_system_logs; fi
  if [[ $ACTION_IOS_BACKUPS -eq 1 ]]; then run_cleanup_step "iOS backups" cleanup_ios_backups "$home"; fi
  if [[ $ACTION_USER_CACHES_TARGETED -eq 1 ]]; then run_cleanup_step "User caches" cleanup_user_caches_targeted "$home"; fi
  if [[ $ACTION_BREW_CLEANUP -eq 1 ]]; then run_cleanup_step "Homebrew cleanup" homebrew_cleanup; fi
  if [[ $ACTION_DEV_CLEAN -eq 1 ]]; then run_cleanup_step "Developer caches" dev_cleanup "$home"; fi
  if [[ $ACTION_PKG_CACHES -eq 1 ]]; then run_cleanup_step "Package manager caches" pkg_cache_cleanup "$home"; fi
  if [[ $ACTION_MAVEN -eq 1 ]]; then run_cleanup_step "Maven repository" run_file_cleanup maven-repository "$home"; fi
  if [[ $ACTION_TM_THIN -eq 1 && $TM_THIN_GB -gt 0 ]]; then run_cleanup_step "Thin snapshots" tm_thin_snapshots; fi
  if [[ $ACTION_TM_DELETE_ALL -eq 1 ]]; then run_cleanup_step "Delete snapshots" tm_delete_all_snapshots; fi
  if [[ $ACTION_DNS_FLUSH -eq 1 ]]; then run_cleanup_step "Flush DNS" dns_flush; fi
  if [[ $ACTION_SPOTLIGHT_REINDEX -eq 1 ]]; then run_cleanup_step "Reindex Spotlight" spotlight_reindex; fi

  log "$(human_df)"
  log "Log: $LOG_FILE"
  if [[ "${#cleanup_failures[@]}" -gt 0 ]]; then
    printf 'Finished with errors in:\n' >&2
    printf '  - %s\n' "${cleanup_failures[@]}" >&2
    return 1
  fi
  log "Completed."
}

# @description Preview every selection before accepting an explicit request to apply it.
main() {
  local preview_only=0
  case "${1:-}" in
    --dry-run) preview_only=1 ;;
    -h | --help)
      printf '%s\n' 'Usage: macos-debloat.sh [--dry-run]' \
        'Choose cleanup categories interactively, review the preview, and explicitly approve any changes.' \
        'With --dry-run, exit after the preview.'
      return 0
      ;;
    "") ;;
    *)
      printf 'Unknown option: %s. Run with --help.\n' "$1" >&2
      return 2
      ;;
  esac
  if [[ "$#" -gt 1 ]]; then
    printf 'Too many arguments. Run with --help.\n' >&2
    return 2
  fi
  if ! is_macos || is_privileged || [[ ! -t 0 || ! -t 1 ]]; then
    printf '%s\n' 'Run this tool in a macOS terminal as your normal user.' >&2
    return 1
  fi
  LOG_FILE="$(mktemp "${TMPDIR:-/tmp}/macos-debloat.XXXXXX")"
  interactive_setup

  local info user home
  info="$(get_target_user_and_home)"
  user="${info%%|*}"
  home="${info#*|}"
  printf '\nTarget: %s (%s)\n\n' "${user}" "${home}"
  show_plan
  printf '\nPreviewing your choices. Your files will stay in place.\n'
  run_plan "${home}"

  if [[ "${preview_only}" -eq 1 ]] ||
    ! ask_yn "Apply this plan? Some selected items may be permanently deleted." 1; then
    printf '\nFinished after preview. No changes applied.\n'
    return 0
  fi
  DRY_RUN=0
  determine_if_sudo_needed
  ensure_sudo
  run_plan "${home}"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -euo pipefail
  IFS=$'\n\t'
  initialize_defaults
  trap cleanup_keepalive EXIT
  main "$@"
fi
