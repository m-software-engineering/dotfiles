#!/bin/bash
# Protects the installer entry options, package actions and idempotent setup behavior.
# Coordinates setup from the same checkout as the packages so each release installs a compatible profile.
set -euo pipefail

DEFAULT_REPO_URL="https://github.com/m-software-engineering/dotfiles.git"
INSTALLER_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
DEFAULT_TARGET_DIR="$(cd -- "${INSTALLER_DIR}/.." && pwd -P)"
BREW_INSTALL_URL="https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh"
OMZ_INSTALL_URL="https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh"
CLT_TIMEOUT_SECONDS=1800
CLT_POLL_INTERVAL_SECONDS=15
STOW_IGNORE_PATTERNS=(
  "\\.DS_Store$"
  "\\._[^/]+$"
)
HOMEBREW_MAINTENANCE_LABEL="com.m-software-engineering.homebrew-maintenance"
BREW_BUNDLE_DEPRECATED_TAPS=(
  homebrew/bundle
  homebrew/cask
  homebrew/cask-fonts
  homebrew/core
)
BREW_BUNDLE_MIGRATED_FORMULAE_TO_CASKS=(
  codex
)
AI_MEMORY_FORMULA="akitaonrails/tap/ai-memory"

REPO_URL="${DOTFILES_REPO_URL:-${DEFAULT_REPO_URL}}"
TARGET_DIR="${DOTFILES_DIR:-${DEFAULT_TARGET_DIR}}"
PLAN_ONLY=0

usage() {
  cat << EOF
Usage: ./install.sh [options]

Options:
  --dotfiles-dir <path>  Use or clone a different dotfiles checkout (default: ${DEFAULT_TARGET_DIR})
  --repo-url <url>       Override dotfiles repo URL (default: ${DEFAULT_REPO_URL})
  --plan                 Show the installation steps without applying changes
  -h, --help             Show this help message

Environment overrides:
  DOTFILES_DIR
  DOTFILES_REPO_URL
EOF
}

log() {
  printf '\n==> %s\n' "$1"
}

INSTALL_FAILURES=""

explain_failure() {
  local step="${1}"
  local happened="${2}"
  local next="${3}"
  INSTALL_FAILURES="${INSTALL_FAILURES}${step}"$'\x1f'"${happened}"$'\x1f'"${next}"$'\n'
  log "Failed: ${step}"
  log "What happened: ${happened}"
  log "What to do: ${next}"
  log "Installer: continuing. Later steps still run. Re-run this installer after the fix; completed steps are skipped."
}

record_failure() {
  explain_failure "${1}" \
    "This accepted step failed. The command output above is the cause." \
    "Fix the error printed above, then re-run this installer. Do not treat this step as installed."
}

stop_installer() {
  local step="${1}"
  local happened="${2}"
  local next="${3}"
  log "Failed: ${step}"
  log "What happened: ${happened}"
  log "What to do: ${next}"
  log "Installer: stopped. Later steps were not run."
  exit 1
}

report_install_result() {
  local step
  local happened
  local next
  if [[ -z "${INSTALL_FAILURES}" ]]; then
    log "Setup finished with no failed steps."
    return 0
  fi

  log "Setup finished with failed steps. Each item below names the cause and the next action. Re-run the installer after fixing them; completed steps are skipped."
  while IFS=$'\x1f' read -r step happened next; do
    [[ -n "${step}" ]] || continue
    printf '  - %s\n' "${step}"
    printf '    What happened: %s\n' "${happened}"
    printf '    What to do: %s\n' "${next}"
  done <<< "${INSTALL_FAILURES}"
  return 1
}

confirm() {
  local prompt="${1:-Continue?}"
  local reply
  printf '%s [y/N] ' "${prompt}"
  if ! read -r reply; then
    printf '\n'
    return 1
  fi
  case "${reply}" in
    [yY] | [yY][eE][sS]) return 0 ;;
    *) return 1 ;;
  esac
}

contains_word() {
  local words="${1}"
  local needle="${2}"
  case " ${words} " in
    *" ${needle} "*) return 0 ;;
    *) return 1 ;;
  esac
}

append_words() {
  local words="${1}"
  shift
  local word
  for word in "$@"; do
    if ! contains_word "${words}" "${word}"; then
      words="${words:+${words} }${word}"
    fi
  done
  printf '%s\n' "${words}"
}

array_contains() {
  local needle="${1}"
  shift
  local item
  for item in "$@"; do
    if [[ "${item}" == "${needle}" ]]; then
      return 0
    fi
  done
  return 1
}

require_sudo() {
  log "Requesting sudo for the next step."
  sudo -v
}

script_path() {
  printf '%s/scripts/scripts/%s\n' "${TARGET_DIR}" "${1}"
}

brewfile_path() {
  local canonical_brewfile="${TARGET_DIR}/homebrew/.config/homebrew/Brewfile"
  local legacy_brewfile="${TARGET_DIR}/Brewfile"

  if [[ -f "${canonical_brewfile}" ]]; then
    printf '%s\n' "${canonical_brewfile}"
    return 0
  fi

  if [[ -f "${legacy_brewfile}" ]]; then
    printf '%s\n' "${legacy_brewfile}"
    return 0
  fi

  return 1
}

homebrew_maintenance_plist_path() {
  printf '%s/Library/LaunchAgents/%s.plist\n' "${HOME}" "${HOMEBREW_MAINTENANCE_LABEL}"
}

homebrew_maintenance_script_path() {
  printf '%s/.config/homebrew/homebrew-maintenance.sh\n' "${HOME}"
}

# @description Atomically rebuild the stable Keychain executable when its Swift source changes.
# @arg $1 string Swift source path from the selected dotfiles checkout.
# @arg $2 string Final executable path.
install_api_keychain_helper() (
  local source_file="$1"
  local helper="$2"
  local fingerprint
  local stamp="${helper}.sha256"
  umask 077
  if [[ -L "${helper}" || (-e "${helper}" && ! -f "${helper}") || -L "${stamp}" ||
    (-e "${stamp}" && ! -f "${stamp}") ]]; then
    printf 'Unexpected Keychain helper or checksum at %s. Check these paths before retrying.\n' "${helper}" >&2
    return 1
  fi
  fingerprint="$(/usr/bin/shasum -a 256 < "${source_file}")" || return 1
  fingerprint="${fingerprint%% *}"
  if [[ -x "${helper}" && -f "${stamp}" && "$(< "${stamp}")" == "${fingerprint}" ]]; then
    return 0
  fi
  local bin_dir="${helper%/*}"
  local staging_dir
  mkdir -p -- "${bin_dir}" || return 1
  staging_dir="$(mktemp -d "${bin_dir}/.m-config-keychain.XXXXXX")" || return 1
  trap 'rm -f -- "${staging_dir}/m-config-keychain" "${staging_dir}/source.sha256"; rmdir -- "${staging_dir}"' EXIT
  swiftc -O -o "${staging_dir}/m-config-keychain" "${source_file}" &&
    [[ -x "${staging_dir}/m-config-keychain" ]] &&
    printf '%s\n' "${fingerprint}" > "${staging_dir}/source.sha256" &&
    mv -f -- "${staging_dir}/m-config-keychain" "${helper}" &&
    mv -f -- "${staging_dir}/source.sha256" "${stamp}"
)

# @description Read and validate a Context7 key without echoing it, then pass it to Keychain through standard input.
# @arg $1 string Keychain helper executable.
# @exitcode 2 Hidden input could not be read or the key format is invalid.
store_context7_api_key() (
  set +x
  set +a
  unset context7_secret
  local context7_secret
  printf 'Context7 API key (input hidden): '
  if ! IFS= read -r -s context7_secret; then
    printf '\nUnable to read a key from the terminal.\n' >&2
    return 2
  fi
  printf '\n'
  if [[ ! "${context7_secret}" =~ ^ctx7sk[-_][A-Za-z0-9._-]+$ ]]; then
    printf 'Invalid Context7 API key format (expected ctx7sk- or ctx7sk_).\n' >&2
    return 2
  fi
  printf '%s' "${context7_secret}" | "$1" store context7
)

# @description Offer to store or rotate the Context7 key in the current user's macOS Keychain.
# @noargs
setup_context7_api_key() {
  local source_file helper key_status=0
  source_file="$(script_path m-config-keychain.swift)"
  helper="${HOME}/.local/bin/m-config-keychain"
  if [[ ! -f "${source_file}" ]]; then
    log "Keychain helper source not found. Update ${TARGET_DIR} to enable Context7 Keychain setup."
    return 0
  fi
  if ! confirm "Set up the Context7 API key in macOS Keychain for Codex and OpenCode?"; then
    log "Skipping Context7 Keychain setup."
    return 0
  fi

  if ! install_api_keychain_helper "${source_file}" "${helper}"; then
    explain_failure "Context7 Keychain setup" \
      "The installer could not build or install the Keychain helper. See the error above." \
      "Check Xcode Command Line Tools and the helper path, then rerun the installer."
    return 0
  fi
  "${helper}" has context7 || key_status=$?
  case "${key_status}" in
    0)
      if ! confirm "Replace the Context7 API key already in Keychain?"; then
        log "Keeping the existing Context7 Keychain item."
        return 0
      fi
      ;;
    3) ;;
    *)
      explain_failure "Context7 Keychain setup" \
        "The existing item could not be checked. See the Keychain error above." \
        "Unlock your macOS Keychain and rerun the installer."
      return 0
      ;;
  esac

  local legacy_file="${CONTEXT7_ENV_FILE:-${HOME}/.config/m-config/context7.env}"
  if [[ -f "${legacy_file}" ]]; then
    log "Found a legacy Context7 credential file at ${legacy_file}. Paste the existing key or a new key below."
  fi
  if ! store_context7_api_key "${helper}"; then
    explain_failure "Context7 Keychain setup" \
      "The key could not be saved. See the input or Keychain error above." \
      "Check the key and unlock your macOS Keychain before retrying."
    return 0
  fi
  log "Context7 API key saved in macOS Keychain. Restart Codex and OpenCode to use it."
  if [[ -f "${legacy_file}" ]]; then
    log "Once the active dotfiles use Keychain and Context7 works, remove the old plaintext file at ${legacy_file}."
  fi
}

ensure_codium_on_path() {
  if command -v codium > /dev/null 2>&1; then
    return 0
  fi

  local codium_bin_dir="/Applications/VSCodium.app/Contents/Resources/app/bin"
  if [[ -x "${codium_bin_dir}/codium" ]]; then
    export PATH="${codium_bin_dir}:${PATH}"
  fi
}

parse_args() {
  while [[ "$#" -gt 0 ]]; do
    case "$1" in
      --dotfiles-dir)
        [[ "$#" -ge 2 ]] || {
          printf 'Missing value for %s\n' "$1" >&2
          printf 'What happened: %s needs a value and none was given.\n' "$1" >&2
          printf 'What to do: pass a path after %s, or run this installer with --help.\n' "$1" >&2
          printf 'Installer: stopped. Later steps were not run.\n' >&2
          exit 1
        }
        TARGET_DIR="$2"
        shift 2
        ;;
      --repo-url)
        [[ "$#" -ge 2 ]] || {
          printf 'Missing value for %s\n' "$1" >&2
          printf 'What happened: %s needs a value and none was given.\n' "$1" >&2
          printf 'What to do: pass a path after %s, or run this installer with --help.\n' "$1" >&2
          printf 'Installer: stopped. Later steps were not run.\n' >&2
          exit 1
        }
        REPO_URL="$2"
        shift 2
        ;;
      --plan)
        PLAN_ONLY=1
        shift
        ;;
      -h | --help)
        usage
        exit 0
        ;;
      *)
        printf 'Unknown option: %s\n' "$1" >&2
        printf 'What happened: %s is not a supported flag.\n' "$1" >&2
        printf 'What to do: run this installer with --help and use only the listed flags.\n' >&2
        printf 'Installer: stopped. Later steps were not run.\n' >&2
        usage >&2
        exit 1
        ;;
    esac
  done
}

require_macos() {
  if [[ "$(uname -s)" != "Darwin" ]]; then
    printf 'This installer is macOS-only.\n' >&2
    printf 'What happened: uname -s is %s, not Darwin. No packages were installed.\n' "$(uname -s)" >&2
    printf 'What to do: run this installer on the Mac it is meant to configure.\n' >&2
    printf 'Installer: stopped. Later steps were not run.\n' >&2
    exit 1
  fi
}

# @description Require a terminal before offering changes or collecting a secret.
require_interactive_tty() {
  if [[ ! -t 0 || ! -t 1 ]]; then
    printf '%s\n' 'This installer requires an interactive terminal (TTY).' \
      'Open Terminal or WezTerm, change to the dotfiles checkout, and run ./install.sh.' >&2
    exit 1
  fi
}

# @description Show the selected source and destination before asking to change anything.
print_banner() {
  printf 'm-config | macOS setup\n\nDotfiles: %s\nHome:     %s\n\n' "${TARGET_DIR}" "${HOME}"
  printf '%s\n' 'Press Return to skip optional changes. Failed steps include a recovery command or next action.'
}

ensure_brew_on_path() {
  if command -v brew > /dev/null 2>&1; then
    return 0
  fi
  if [[ -x /opt/homebrew/bin/brew ]]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
  elif [[ -x /usr/local/bin/brew ]]; then
    eval "$(/usr/local/bin/brew shellenv)"
  fi
}

has_clt() {
  xcode-select -p > /dev/null 2>&1 && xcrun --find clang > /dev/null 2>&1
}

repair_developer_dir_if_broken() {
  local current_dir
  current_dir="$(xcode-select -p 2> /dev/null || true)"

  if [[ -n "${current_dir}" && -d "${current_dir}" ]]; then
    return 0
  fi
  if [[ ! -d /Library/Developer/CommandLineTools ]]; then
    return 0
  fi

  log "Found Command Line Tools at /Library/Developer/CommandLineTools, but xcode-select is not pointing to a valid developer directory."
  if confirm "Switch xcode-select to /Library/Developer/CommandLineTools?"; then
    require_sudo
    sudo xcode-select --switch /Library/Developer/CommandLineTools
  else
    log "Cannot continue with an invalid xcode-select developer directory."
    stop_installer "Xcode Command Line Tools" \
      "xcode-select does not point at a directory, and the switch to /Library/Developer/CommandLineTools was declined." \
      "Run: sudo xcode-select --switch /Library/Developer/CommandLineTools"
  fi
}

wait_for_clt_install() {
  local timeout_seconds="${1}"
  local elapsed=0

  while ((elapsed < timeout_seconds)); do
    if has_clt; then
      return 0
    fi
    sleep "${CLT_POLL_INTERVAL_SECONDS}"
    elapsed=$((elapsed + CLT_POLL_INTERVAL_SECONDS))
  done
  return 1
}

install_clt_if_missing() {
  if has_clt; then
    log "Xcode Command Line Tools already installed."
    return 0
  fi

  log "Xcode Command Line Tools are required for this installer."
  if ! confirm "Install Xcode Command Line Tools now?"; then
    log "Xcode Command Line Tools are required. Exiting."
    stop_installer "Xcode Command Line Tools" \
      "git, clang, and the rest of this installer need the Command Line Tools, and the install was declined." \
      "Run: xcode-select --install"
  fi

  log "Launching Xcode Command Line Tools installer."
  if ! xcode-select --install > /dev/null 2>&1; then
    log "xcode-select --install returned a non-zero status. If the installer is already running, waiting for completion."
  fi

  log "Waiting for Command Line Tools installation to complete."
  if ! wait_for_clt_install "${CLT_TIMEOUT_SECONDS}"; then
    log "Timed out waiting for Command Line Tools installation."
    stop_installer "Xcode Command Line Tools" \
      "Timed out waiting for Command Line Tools installation after ${CLT_TIMEOUT_SECONDS} seconds." \
      "Finish the macOS installer prompt, then re-run this installer."
  fi
}

validate_clt() {
  if ! has_clt; then
    stop_installer "Xcode Command Line Tools" \
      "Xcode Command Line Tools validation failed. xcode-select -p or xcrun --find clang did not succeed." \
      "Run: xcode-select -p && xcrun --find clang"
  fi

  local dev_dir
  local clang_path
  dev_dir="$(xcode-select -p)"
  clang_path="$(xcrun --find clang)"
  log "Command Line Tools ready. Developer dir: ${dev_dir}"
  log "clang found at: ${clang_path}"

  if ! git --version > /dev/null 2>&1; then
    stop_installer "git" \
      "git command not available after CLT setup. clang may be present while git is still missing." \
      "Run: xcode-select --install"
  fi
}

ensure_xcode_clt() {
  repair_developer_dir_if_broken
  install_clt_if_missing
  validate_clt
}

clone_repo() {
  log "Checking for dotfiles repo at ${TARGET_DIR}."
  local repo_root target_root
  if repo_root="$(git -C "${TARGET_DIR}" rev-parse --show-toplevel 2> /dev/null)" &&
    target_root="$(cd -- "${TARGET_DIR}" && pwd -P)" &&
    [[ "$(cd -- "${repo_root}" && pwd -P)" == "${target_root}" ]]; then
    log "Repo already exists. Skipping clone."
    return 0
  fi
  if [[ -e "${TARGET_DIR}" || -L "${TARGET_DIR}" ]]; then
    stop_installer "Clone dotfiles repo" \
      "Path ${TARGET_DIR} exists but is not a git repo. Clone cannot create it." \
      "Move that path aside, then re-run this installer. Example: mv \"${TARGET_DIR}\" \"${TARGET_DIR}.aside\""
  fi
  if confirm "Clone dotfiles repo (${REPO_URL}) to ${TARGET_DIR}?"; then
    if ! git clone -- "${REPO_URL}" "${TARGET_DIR}"; then
      stop_installer "Clone dotfiles repo" \
        "git clone ${REPO_URL} ${TARGET_DIR} exited non-zero. The git output above is the cause. A partial directory may exist." \
        "Fix the git error, remove a partial non-repo at ${TARGET_DIR} only if you do not need it, then re-run this installer."
    fi
  else
    log "Skipping clone."
  fi
}

install_homebrew() {
  ensure_brew_on_path
  if command -v brew > /dev/null 2>&1; then
    log "Homebrew already installed. Skipping."
    return 0
  fi
  if confirm "Install Homebrew?"; then
    local homebrew_source
    if ! homebrew_source="$(curl -fsSL "${BREW_INSTALL_URL}")" || [[ -z "${homebrew_source}" ]]; then
      explain_failure "Homebrew download" "The official Homebrew installer could not be downloaded." \
        "Check your connection and re-run the installer."
      return 0
    fi
    if ! require_sudo; then
      explain_failure "Homebrew authorization" "Administrator authorization was not available." \
        "Re-run the installer and approve authorization to install Homebrew."
      return 0
    fi
    if ! /bin/bash -c "${homebrew_source}"; then
      explain_failure "Homebrew install" \
        "The Homebrew install command exited non-zero. brew is still not available. The install output above is the cause." \
        "Run the Homebrew install from https://brew.sh in this terminal, then re-run this installer."
      return 0
    fi
    ensure_brew_on_path
    if ! command -v brew > /dev/null 2>&1; then
      explain_failure "Homebrew install did not put brew on PATH" \
        "The Homebrew install command finished, but brew is not on PATH. Checked /opt/homebrew/bin/brew and /usr/local/bin/brew." \
        "Open a new terminal and run: command -v brew. If it prints a path, re-run this installer."
    fi
  else
    log "Skipping Homebrew install."
  fi
}

install_oh_my_zsh() {
  if [[ -d "${HOME}/.oh-my-zsh" ]]; then
    log "Oh-My-Zsh already installed. Skipping."
    return 0
  fi
  if confirm "Install Oh-My-Zsh?"; then
    local omz_source
    if ! omz_source="$(curl -fsSL "${OMZ_INSTALL_URL}")" || [[ -z "${omz_source}" ]]; then
      explain_failure "Oh My Zsh download" "The official Oh My Zsh installer could not be downloaded." \
        "Check your connection and re-run the installer."
      return 0
    fi
    if ! RUNZSH=no CHSH=no KEEP_ZSHRC=yes /bin/sh -c "${omz_source}"; then
      explain_failure "Oh-My-Zsh install" \
        "The Oh My Zsh install command exited non-zero. ${HOME}/.oh-my-zsh was not created. The install output above is the cause." \
        "If a partial ${HOME}/.oh-my-zsh exists and is not a git repo, move it aside, then re-run this installer."
    fi
  else
    log "Skipping Oh-My-Zsh install."
  fi
}

install_omz_plugins() {
  if [[ ! -d "${HOME}/.oh-my-zsh" ]]; then
    log "Oh-My-Zsh not found. Skipping plugin install."
    return 0
  fi
  local zsh_custom="${ZSH_CUSTOM:-${HOME}/.oh-my-zsh/custom}"
  local autosuggest_dir="${zsh_custom}/plugins/zsh-autosuggestions"
  local completions_dir="${zsh_custom}/plugins/zsh-completions"

  log "Installing Oh-My-Zsh plugins."
  if [[ -d "${autosuggest_dir}" ]]; then
    log "zsh-autosuggestions already installed. Skipping."
  else
    if confirm "Install zsh-autosuggestions?"; then
      if ! git clone https://github.com/zsh-users/zsh-autosuggestions "${autosuggest_dir}"; then
        explain_failure "zsh-autosuggestions install" \
          "git clone into ${autosuggest_dir} exited non-zero. The plugin was not installed." \
          "Remove a partial directory at ${autosuggest_dir} if it is not a git repo, then re-run this installer."
      fi
    else
      log "Skipping zsh-autosuggestions."
    fi
  fi

  if [[ -d "${completions_dir}" ]]; then
    log "zsh-completions already installed. Skipping."
  else
    if confirm "Install zsh-completions?"; then
      if ! git clone https://github.com/zsh-users/zsh-completions.git "${completions_dir}"; then
        explain_failure "zsh-completions install" \
          "git clone into ${completions_dir} exited non-zero. The plugin was not installed." \
          "Remove a partial directory at ${completions_dir} if it is not a git repo, then re-run this installer."
      fi
    else
      log "Skipping zsh-completions."
    fi
  fi
}

brewfile_has_entry() {
  local brewfile="${1}"
  local type="${2}"
  local name="${3}"
  grep -E "^[[:space:]]*${type}[[:space:]]+\"${name}\"([[:space:],#]|$)" "${brewfile}" > /dev/null 2>&1
}

install_migrated_brew_casks() {
  local brewfile="${1}"
  if brewfile_has_entry "${brewfile}" brew codex && ! brewfile_has_entry "${brewfile}" cask codex; then
    log "Installing codex as a Homebrew cask because the formula has migrated."
    brew install --cask codex
    return
  fi
}

run_brew_bundle() {
  local brewfile="${1}"
  local tap_skip
  local brew_skip

  tap_skip="$(append_words "${HOMEBREW_BUNDLE_TAP_SKIP:-}" "${BREW_BUNDLE_DEPRECATED_TAPS[@]}")"
  brew_skip="$(append_words "${HOMEBREW_BUNDLE_BREW_SKIP:-}" "${BREW_BUNDLE_MIGRATED_FORMULAE_TO_CASKS[@]}")"

  log "Running brew bundle."
  if ! HOMEBREW_BUNDLE_TAP_SKIP="${tap_skip}" HOMEBREW_BUNDLE_BREW_SKIP="${brew_skip}" brew bundle --file "${brewfile}"; then
    return 1
  fi
  install_migrated_brew_casks "${brewfile}"
}

install_brew_bundle() {
  local brewfile=""
  ensure_brew_on_path
  if ! command -v brew > /dev/null 2>&1; then
    log "Homebrew not found. Skipping Brewfile."
    return 0
  fi
  if ! brewfile="$(brewfile_path)"; then
    log "Brewfile not found at ${TARGET_DIR}/homebrew/.config/homebrew/Brewfile or ${TARGET_DIR}/Brewfile. Skipping."
    return 0
  fi
  if confirm "Install Brewfile packages from ${brewfile}?"; then
    if ! require_sudo; then
      explain_failure "Brewfile authorization" \
        "Administrator authorization was declined or could not be obtained. No Brewfile changes were attempted." \
        "Re-run the installer and approve authorization if you want to install Brewfile packages."
    elif ! run_brew_bundle "${brewfile}"; then
      explain_failure "Brewfile install" \
        "brew bundle --file ${brewfile} exited non-zero. Packages from that Brewfile may be only partly installed. The brew output above names the package." \
        "Run: brew bundle --file ${brewfile}. Fix the package it names, then re-run this installer."
    fi
  else
    log "Skipping Brewfile install."
  fi
}

is_homebrew_maintenance_loaded() {
  if ! command -v launchctl > /dev/null 2>&1; then
    return 1
  fi

  launchctl print "gui/$(id -u)/${HOMEBREW_MAINTENANCE_LABEL}" > /dev/null 2>&1
}

setup_homebrew_maintenance() {
  local plist_path
  local script_path
  plist_path="$(homebrew_maintenance_plist_path)"
  script_path="$(homebrew_maintenance_script_path)"

  if [[ ! -f "${plist_path}" || ! -f "${script_path}" ]]; then
    log "Homebrew maintenance LaunchAgent or script not found. Skipping scheduled Homebrew maintenance setup."
    return 0
  fi

  if ! command -v launchctl > /dev/null 2>&1; then
    log "launchctl not found. Skipping scheduled Homebrew maintenance setup."
    return 0
  fi

  if is_homebrew_maintenance_loaded; then
    log "Homebrew maintenance LaunchAgent is already loaded."
    return 0
  fi

  if confirm "Enable daily Homebrew maintenance LaunchAgent?"; then
    if ! launchctl bootstrap "gui/$(id -u)" "${plist_path}"; then
      explain_failure "Homebrew maintenance LaunchAgent" \
        "launchctl bootstrap gui/$(id -u) ${plist_path} exited non-zero. Daily Homebrew maintenance was not loaded." \
        "Run: launchctl print gui/$(id -u)/${HOMEBREW_MAINTENANCE_LABEL}. Fix the error it prints, then re-run this installer."
      return 0
    fi

    if ! launchctl enable "gui/$(id -u)/${HOMEBREW_MAINTENANCE_LABEL}"; then
      explain_failure "Homebrew maintenance LaunchAgent" \
        "launchctl enable gui/$(id -u)/${HOMEBREW_MAINTENANCE_LABEL} exited non-zero. The agent was bootstrapped but not enabled." \
        "Run: launchctl print gui/$(id -u)/${HOMEBREW_MAINTENANCE_LABEL}. Fix the error it prints, then re-run this installer."
      return 0
    fi
  else
    log "Skipping scheduled Homebrew maintenance setup."
  fi
}

# Runs the dotfiles extension synchronizer after validating prerequisites and consent.
install_vscodium_extensions() {
  local extensions_script
  extensions_script="$(script_path "vscodium-install-extensions.sh")"

  if [[ ! -f "${extensions_script}" ]]; then
    log "VSCodium extension installer not found at ${extensions_script}. Skipping."
    return 0
  fi

  ensure_codium_on_path
  if ! command -v codium > /dev/null 2>&1; then
    log "codium command not found. Skipping VSCodium extension install."
    return 0
  fi

  if confirm "Install missing VSCodium extensions from dotfiles?"; then
    if ! DOTFILES_DIR="${TARGET_DIR}" bash "${extensions_script}"; then
      explain_failure "VSCodium extension install" \
        "${extensions_script} exited non-zero. Some extensions from the dotfiles list may be missing. The script output above is the cause." \
        "Run: DOTFILES_DIR=${TARGET_DIR} bash ${extensions_script}. Fix the codium error, then re-run this installer."
    fi
  else
    log "Skipping VSCodium extension install."
  fi
}

# @description Offer the desktop editor's required theme extensions after Stow.
# @exitcode 0 Skipped, completed, or a failure recorded for the final summary.
install_grok_build_extensions() {
  local extensions_script
  extensions_script="$(script_path "grok-build-install-extensions.sh")"
  if [[ ! -f "${extensions_script}" ]]; then
    log "Grok Build extension installer not found at ${extensions_script}. Skipping."
    return 0
  fi
  if ! confirm "Install missing Grok Build theme extensions from dotfiles?"; then
    log "Skipping Grok Build theme extensions."
    return 0
  fi
  ensure_brew_on_path
  if ! DOTFILES_DIR="${TARGET_DIR}" bash "${extensions_script}"; then
    explain_failure "Grok Build theme extensions" \
      "${extensions_script} exited non-zero. The Gruvbox theme may be unavailable; see the editor CLI output above." \
      "Run: DOTFILES_DIR=${TARGET_DIR} bash ${extensions_script}. Install grok-build-app if its desktop CLI is missing, then retry."
  fi
}

# Points to the Safari setup steps after Stow makes the guide available.
show_safari_setup_guide() {
  local guide="${HOME}/browser/safari/SETUP.md"
  if [[ -f "${guide}" && "${guide}" -ef "${TARGET_DIR}/browser/browser/safari/SETUP.md" ]]; then
    log "Safari bookmarks and extensions setup: ${guide}"
  fi
}

# Checks for a CLI executable, since Bash 3.2 may also find non-executable files.
agent_cli_available() {
  local executable
  executable="$(type -P "$1")" && [[ -f "${executable}" && -x "${executable}" ]]
}

# Finds the first linked component, including an ancestor of a missing file.
first_symlink_in_paths() {
  local path
  for path in "$@"; do
    [[ "${path}" == /* ]] || path="${PWD}/${path}"
    while [[ "${path}" != / ]]; do
      if [[ -L "${path}" ]]; then
        printf '%s\n' "${path}"
        return 0
      fi
      path="$(dirname -- "${path}")"
    done
  done
  return 1
}

# Offers upstream setup for local agent configurations after Stow has run.
setup_ai_memory() {
  local prefix
  ensure_brew_on_path
  if ! command -v brew > /dev/null 2>&1 ||
    ! prefix="$(brew --prefix --installed "${AI_MEMORY_FORMULA}" 2> /dev/null)" ||
    [[ "${prefix}" != /* || ! -f "${prefix}/bin/ai-memory" || ! -x "${prefix}/bin/ai-memory" ]]; then
    log "Homebrew ai-memory is unavailable. Skipping activation."
    return 0
  fi

  local codex_dir="${CODEX_HOME:-}"
  local opencode_dir="${HOME}/.config/opencode"
  local linked_path
  local agents=()
  local agent_args=()

  if agent_cli_available codex; then
    if [[ "${codex_dir}" != *[![:space:]]* ]]; then
      codex_dir="${HOME}/.codex"
    fi
    if linked_path="$(first_symlink_in_paths "${codex_dir}/config.toml" "${codex_dir}/hooks.json")"; then
      log "Skipping Codex ai-memory integration because ${linked_path} is a symlink."
    else
      agents+=(Codex)
      agent_args+=(--agent codex)
    fi
  fi

  if agent_cli_available opencode; then
    if linked_path="$(first_symlink_in_paths "${opencode_dir}/opencode.json" "${opencode_dir}/opencode.jsonc" \
      "${opencode_dir}/plugins/ai-memory.ts" "${opencode_dir}/plugins/ai-memory-opencode2.ts")"; then
      log "Skipping OpenCode ai-memory integration because ${linked_path} is a symlink."
    else
      agents+=(OpenCode)
      agent_args+=(--agent opencode)
    fi
  fi

  if [[ "${#agents[@]}" -eq 0 ]]; then
    log "No eligible Codex or OpenCode configuration. The Homebrew ai-memory binary is available without activation."
    return 0
  fi

  if ! confirm "Set up ai-memory's user service and install MCP, hooks, and skills for ${agents[*]}?"; then
    log "Skipping ai-memory activation."
    return 0
  fi

  local binary="${prefix}/bin/ai-memory"
  if ! PATH="${prefix}/bin:${PATH}" "${binary}" setup --yes "${agent_args[@]}"; then
    local retry_command
    printf -v retry_command '%q ' "${binary}" setup "${agent_args[@]}"
    explain_failure "ai-memory setup" \
      "ai-memory could not finish configuring the selected agents and user service. See the setup output above." \
      "Resolve the reported problem and re-run the installer, or run: ${retry_command% }"
  fi
}

# @description Provision Rust stable through Homebrew rustup without changing an existing default.
# @noargs
# @exitcode 0 Declined, unavailable, complete, or a recoverable failure recorded for the summary.
# @description Show the guided setup stages without opening a TTY, installing tools, or writing files.
show_setup_plan() {
  print_banner
  printf '%s\n' '1. Check Xcode Command Line Tools and the selected checkout.' \
    '2. Offer Homebrew packages, Oh My Zsh, Node.js and Rust.' \
    '3. Preview links and approve any backups before linking.' \
    '4. Offer ai-memory, Context7 Keychain setup and scheduled Homebrew maintenance.' \
    '5. Offer five preference groups, wallpaper, default apps and editor extensions.' \
    '6. Show Safari setup instructions and report any failed steps.'
  if [[ -r "${TARGET_DIR}/Stowfile" ]]; then
    local packages
    packages="$(discover_stow_packages)" || return 1
    printf '\nStow packages: %s\n' "$(tr '\n' ' ' <<< "${packages}")"
  fi
  printf '\nPreview only. No changes applied. Run ./install.sh to start.\n'
}

# @description Use the installer shipped by a differently selected checkout.
use_selected_checkout() {
  if [[ ! -d "${TARGET_DIR}" ]]; then
    log "Setup stopped before package changes because there is no selected checkout."
    exit 0
  fi
  TARGET_DIR="$(cd -- "${TARGET_DIR}" && pwd -P)"
  if [[ "${TARGET_DIR}" != "${DEFAULT_TARGET_DIR}" ]]; then
    if [[ ! -f "${TARGET_DIR}/install.sh" || ! -f "${TARGET_DIR}/Stowfile" ]]; then
      stop_installer "Select dotfiles checkout" \
        "The selected checkout does not contain the unified installer and Stowfile." \
        "Update the selected checkout, or re-run ./install.sh from the checkout you want to install."
    fi
    log "Continuing with the installer shipped by ${TARGET_DIR}."
    DOTFILES_DIR="${TARGET_DIR}" exec /bin/bash "${TARGET_DIR}/install.sh"
  fi
  if ! discover_stow_packages > /dev/null; then
    stop_installer "Select dotfiles checkout" "The checkout contains an invalid Stowfile." \
      "Update the checkout or correct Stowfile before running the installer."
  fi
}

# @description Coordinate system prerequisites, packages, and independently approved preferences.
main() {
  parse_args "$@"
  require_macos
  if [[ "${PLAN_ONLY}" -eq 1 ]]; then
    show_setup_plan
    return
  fi
  if [[ "${EUID}" -eq 0 ]]; then
    stop_installer "macOS user session" "Setup is running as root." \
      "Run ./install.sh as your regular macOS user. The installer requests administrator authorization for individual steps."
  fi
  require_interactive_tty
  print_banner

  log "1/5 · Check developer tools and the selected checkout"
  ensure_xcode_clt
  clone_repo
  use_selected_checkout

  log "2/5 · Choose packages, shell and language runtimes"
  install_homebrew
  install_oh_my_zsh
  install_omz_plugins
  install_brew_bundle
  setup_node_runtime
  setup_rust_toolchain

  log "3/5 · Link dotfiles and choose optional integrations"
  stow_packages
  setup_ai_memory
  setup_context7_api_key
  setup_homebrew_maintenance

  log "4/5 · Choose macOS preferences, wallpaper and apps"
  setup_macos_preferences
  setup_desktop_wallpaper
  setup_app_defaults
  install_vscodium_extensions
  install_grok_build_extensions

  log "5/5 · Next steps"
  show_safari_setup_guide
  if ! report_install_result; then
    exit 1
  fi
}

# shellcheck source=installer/lib/stow.sh
source "${INSTALLER_DIR}/lib/stow.sh"
# shellcheck source=installer/lib/runtimes.sh
source "${INSTALLER_DIR}/lib/runtimes.sh"
# shellcheck source=installer/lib/macos.sh
source "${INSTALLER_DIR}/lib/macos.sh"

if [[ -z "${BASH_SOURCE[0]:-}" || "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
