#!/bin/bash
# Refreshes the UI agents shared by appearance and workspace so a guided setup only restarts them once.
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=scripts/scripts/lib/macos-defaults.sh
source "${script_dir}/lib/macos-defaults.sh"

# @description Refresh the agents that read defaults for the desktop and Finder.
refresh_ui() {
  macos_defaults_restart_agents cfprefsd Dock Finder SystemUIServer
}

macos_defaults_run_profile "$0" "Refresh UI agents after changing appearance or workspace preferences." refresh_ui "$@"
