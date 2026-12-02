#!/usr/bin/env bash
# Groups file-saving, metadata and screenshot defaults for independent approval.
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/scripts/lib/macos-defaults.sh
source "${script_dir}/lib/macos-defaults.sh"

# @description Apply file preferences: local document saves, network metadata and screenshot output.
# @noargs
apply_documents_defaults() {
  macos_defaults_write NSGlobalDomain NSDocumentSaveNewDocumentsToCloud -bool false
  macos_defaults_write com.apple.desktopservices DSDontWriteNetworkStores -bool true
  macos_defaults_write com.apple.desktopservices DSDontWriteUSBStores -bool true
  macos_defaults_write com.apple.screencapture type -string png
  macos_defaults_write com.apple.screencapture disable-shadow -bool false
  macos_defaults_delete_if_present com.apple.screencapture location
}

macos_defaults_run_profile "$0" "Apply file preferences: local document saves, network metadata and screenshot output." apply_documents_defaults "$@"
