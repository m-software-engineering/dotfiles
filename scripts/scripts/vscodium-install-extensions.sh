#!/usr/bin/env bash
# Synchronizes managed editor extensions and preserves already-installed versions.
set -euo pipefail

DOTFILES_DIR="${DOTFILES_DIR:-"$HOME/dotfiles"}"
EXTENSIONS_FILE="${EXTENSIONS_FILE:-"$DOTFILES_DIR/vscodium/vscodium-extensions.txt"}"
# The Grok Build wrapper reuses this synchronizer with its own CLI and manifest.
EDITOR_CLI="${EDITOR_CLI:-codium}"
EDITOR_NAME="${EDITOR_NAME:-VSCodium}"

# Trims surrounding whitespace and a trailing carriage return from a manifest line.
trim_extension_line() {
  local line="${1%$'\r'}"
  line="${line#"${line%%[![:space:]]*}"}"
  line="${line%"${line##*[![:space:]]}"}"
  printf '%s\n' "${line}"
}

# Returns success when the value is a syntactically valid extension identifier.
is_valid_extension_id() {
  local extension_id="${1}"
  [[ "${extension_id}" =~ ^[[:alnum:]][[:alnum:]-]*\.[[:alnum:]][[:alnum:]._-]*$ ]]
}

# Returns success when an extension identifier is present in a newline-delimited list.
extension_is_installed() {
  local extension_id="${1}"
  local installed_extensions="${2}"
  grep -Fqix -- "${extension_id}" <<< "${installed_extensions}"
}

# Lists installed extensions and translates CLI failure into an actionable error.
list_installed_extensions() {
  if ! "${EDITOR_CLI}" --list-extensions; then
    printf 'Unable to list installed %s extensions.\n' "${EDITOR_NAME}" >&2
    return 1
  fi
}

# Installs missing manifest entries and reports all invalid or failed entries together.
install_extensions() {
  local installed_extensions
  installed_extensions="$(list_installed_extensions)" || return 1

  local installed_count=0
  local skipped_count=0
  local failed_count=0
  local failed_extensions=""
  local manifest_line
  local extension_id

  while IFS= read -r manifest_line || [[ -n "${manifest_line}" ]]; do
    extension_id="$(trim_extension_line "${manifest_line}")"
    [[ -n "${extension_id}" ]] || continue
    [[ "${extension_id}" == \#* ]] && continue

    if ! is_valid_extension_id "${extension_id}"; then
      printf 'Invalid extension identifier: %s\n' "${extension_id}" >&2
      failed_count=$((failed_count + 1))
      failed_extensions="${failed_extensions}${failed_extensions:+, }${extension_id}"
      continue
    fi

    if extension_is_installed "${extension_id}" "${installed_extensions}"; then
      printf 'Already installed: %s\n' "${extension_id}"
      skipped_count=$((skipped_count + 1))
      continue
    fi

    printf 'Installing: %s\n' "${extension_id}"
    if "${EDITOR_CLI}" --install-extension "${extension_id}"; then
      installed_count=$((installed_count + 1))
      installed_extensions="$(list_installed_extensions)" || return 1
    else
      printf 'Failed to install: %s\n' "${extension_id}" >&2
      failed_count=$((failed_count + 1))
      failed_extensions="${failed_extensions}${failed_extensions:+, }${extension_id}"
    fi
  done < "${EXTENSIONS_FILE}"

  printf 'Extension summary: installed=%d skipped=%d failed=%d\n' \
    "${installed_count}" "${skipped_count}" "${failed_count}"

  if [[ "${failed_count}" -gt 0 ]]; then
    printf 'Unresolved extensions: %s\n' "${failed_extensions}" >&2
    return 1
  fi
}

# Validates prerequisites and synchronizes required editor extensions.
main() {
  if [[ ! -f "${EXTENSIONS_FILE}" ]]; then
    printf 'Extensions file not found: %s\n' "${EXTENSIONS_FILE}" >&2
    printf 'Ensure the file exists or set EXTENSIONS_FILE to the correct path.\n' >&2
    return 1
  fi

  if ! command -v "${EDITOR_CLI}" > /dev/null 2>&1; then
    printf "'%s' command not found. Install %s and ensure '%s' is in PATH.\n" \
      "${EDITOR_CLI}" "${EDITOR_NAME}" "${EDITOR_CLI}" >&2
    return 1
  fi

  install_extensions
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
