#!/usr/bin/env bash
# Keeps the old appearance command working while the canonical profile remains the source of truth.
set -euo pipefail

# Keep existing commands usable while making behavior changes independently opt-in.
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
printf 'This command now applies appearance only. Use the separate behavior profiles for other preferences.\n' >&2
exec bash "${script_dir}/macos-appearance.sh" "$@"
