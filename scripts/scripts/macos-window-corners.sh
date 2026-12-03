#!/usr/bin/env bash
# Makes the window-corner override separately previewable and reversible.
set -euo pipefail

# @description Describe the corner-radius adjustment and its preview option.
usage() {
  cat << 'HELP'
Usage: macos-window-corners.sh [--dry-run]

Set the global AppKit window corner radius override to float 6.
Reopen applications to pick up the preference.

Options:
  --dry-run  Print the command without changing preferences
  -h, --help Show this help message
HELP
}

if [[ "$#" -gt 1 ]]; then
  usage >&2
  exit 2
fi
case "${1:-}" in
  -h | --help)
    usage
    exit 0
    ;;
  --dry-run | "") ;;
  *)
    printf 'Unknown argument: %s\n' "$1" >&2
    usage >&2
    exit 2
    ;;
esac

if [[ "$(uname -s)" != Darwin ]]; then
  printf 'This script is macOS-only.\n' >&2
  exit 1
fi
if [[ "${1:-}" == --dry-run ]]; then
  printf '[DRY] defaults write -g NSConvolutionOverride1 -float 6\n'
  exit 0
fi

# AppKit reads this private preference when an application launches.
defaults write -g NSConvolutionOverride1 -float 6
printf 'Window corner override set to 6. Reopen applications to see the change.\n'
