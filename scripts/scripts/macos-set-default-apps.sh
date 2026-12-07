#!/usr/bin/env bash
# Provides a stable command for previewing and applying native file associations.
set -euo pipefail

# Document the wrapper's options without requiring Swift.
usage() {
  cat << 'HELP'
Usage: macos-set-default-apps.sh [--dry-run]

Sets Safari as the default browser, Preview for PDFs, and installs the Rex
Script Launcher for shell scripts and Unix executables. macOS may ask for
confirmation for changed associations. Use --dry-run to list the associations.
HELP
}

case "${1:-}" in
  -h | --help)
    usage
    exit 0
    ;;
  --dry-run | "")
    if [[ "$#" -gt 1 ]]; then
      usage >&2
      exit 2
    fi
    ;;
  *)
    printf 'Unknown argument: %s\n' "$1" >&2
    usage >&2
    exit 2
    ;;
esac

if ! command -v swift > /dev/null 2>&1; then
  printf 'Swift not found. Install the Xcode Command Line Tools and try again.\n' >&2
  exit 1
fi

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
exec swift "$script_dir/macos-set-default-apps.swift" "$@"
