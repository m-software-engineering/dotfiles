#!/usr/bin/env bash
# Keeps keyboard text substitutions separate from appearance and pointer preferences.
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/scripts/lib/macos-defaults.sh
source "${script_dir}/lib/macos-defaults.sh"

# @description Apply typing behavior: automatic capitalization and double-space periods.
# @noargs
apply_typing_defaults() {
  macos_defaults_write NSGlobalDomain NSAutomaticCapitalizationEnabled -bool true
  macos_defaults_write NSGlobalDomain NSAutomaticPeriodSubstitutionEnabled -bool true
}

macos_defaults_run_profile "$0" "Apply typing behavior: automatic capitalization and double-space periods." apply_typing_defaults "$@"
