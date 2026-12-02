#!/usr/bin/env bash
# Keeps Finder, Dock and window behavior in a profile independent from appearance.
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/scripts/lib/macos-defaults.sh
source "${script_dir}/lib/macos-defaults.sh"

# @description Apply Finder, Dock and window behavior: tabs, current-folder search and Stage Manager off.
# @noargs
apply_workspace_defaults() {
  macos_defaults_write NSGlobalDomain AppleWindowTabbingMode -string always
  macos_defaults_write NSGlobalDomain AppleMiniaturizeOnDoubleClick -bool false
  macos_defaults_write NSGlobalDomain AppleActionOnDoubleClick -string Maximize
  macos_defaults_write NSGlobalDomain com.apple.springing.enabled -bool true
  macos_defaults_write NSGlobalDomain com.apple.springing.delay -float 0.5
  macos_defaults_write com.apple.dock autohide -bool true
  macos_defaults_write com.apple.dock autohide-delay -float 0
  macos_defaults_write com.apple.dock minimize-to-application -bool true
  macos_defaults_write com.apple.dock mru-spaces -bool false
  macos_defaults_write com.apple.finder FXEnableExtensionChangeWarning -bool false
  macos_defaults_write com.apple.finder FXDefaultSearchScope -string SCcf
  macos_defaults_write com.apple.finder FinderNewWindowsInTabs -bool true
  macos_defaults_write com.apple.finder AppleWindowTabbingMode -string always
  macos_defaults_write com.apple.finder WarnOnEmptyTrash -bool true
  macos_defaults_write com.apple.WindowManager GloballyEnabled -bool false
  macos_defaults_write com.apple.WindowManager GloballyEnabledEver -bool true
  macos_defaults_write com.apple.WindowManager AppWindowGroupingBehavior -int 1
  macos_defaults_write com.apple.WindowManager EnableTiledWindowMargins -bool false
  macos_defaults_restart_agents cfprefsd Dock Finder SystemUIServer
}

macos_defaults_run_profile "$0" "Apply Finder, Dock and window behavior: tabs, current-folder search and Stage Manager off." apply_workspace_defaults "$@"
