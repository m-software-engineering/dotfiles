#!/usr/bin/env bash
# Keeps visual preferences separate so the user can apply the theme without changing behavior.
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/scripts/lib/macos-defaults.sh
source "${script_dir}/lib/macos-defaults.sh"

# @description Apply macOS appearance: fixed Gruvbox Dark accents, visual effects, Dock sizes and Finder display.
# @noargs
apply_appearance_defaults() {
  macos_defaults_write NSGlobalDomain AppleInterfaceStyle -string Dark
  macos_defaults_write NSGlobalDomain AppleInterfaceStyleSwitchesAutomatically -bool false
  macos_defaults_write NSGlobalDomain AppleAccentColor -int 0
  macos_defaults_write NSGlobalDomain AppleHighlightColor -string "0.984314 0.286275 0.203922 Red"
  macos_defaults_write NSGlobalDomain AppleShowScrollBars -string WhenScrolling
  macos_defaults_write NSGlobalDomain NSWindowResizeTime -float 0.001
  macos_defaults_write NSGlobalDomain NSAutomaticWindowAnimationsEnabled -bool false
  macos_defaults_write com.apple.dock autohide-time-modifier -float 0.22
  macos_defaults_write com.apple.dock expose-animation-duration -float 0.12
  macos_defaults_write com.apple.dock magnification -bool true
  macos_defaults_write com.apple.dock tilesize -int 46
  macos_defaults_write com.apple.dock largesize -int 128
  macos_defaults_write com.apple.dock mineffect -string scale
  macos_defaults_write com.apple.dock show-recents -bool false
  macos_defaults_write com.apple.finder AppleShowAllExtensions -bool true
  macos_defaults_write NSGlobalDomain AppleShowAllExtensions -bool true
  macos_defaults_write com.apple.finder ShowPathbar -bool true
  macos_defaults_write com.apple.finder ShowStatusBar -bool true
  macos_defaults_write com.apple.finder FXPreferredViewStyle -string Nlsv
  macos_defaults_write com.apple.finder _FXShowPosixPathInTitle -bool true
  macos_defaults_write com.apple.WindowManager HideDesktop -bool false
  macos_defaults_write com.apple.WindowManager StandardHideDesktopIcons -bool true
  macos_defaults_write com.apple.WindowManager StandardHideWidgets -bool false
  macos_defaults_write com.apple.WindowManager StageManagerHideWidgets -bool false
  # Keep the standalone corner command and the profile's preview behavior aligned.
  if [[ "${MACOS_DEFAULTS_DRY_RUN}" -eq 1 ]]; then
    bash "${script_dir}/macos-window-corners.sh" --dry-run
  else
    bash "${script_dir}/macos-window-corners.sh"
  fi
  macos_defaults_restart_agents cfprefsd Dock Finder SystemUIServer
}

macos_defaults_run_profile "$0" "Apply macOS appearance: fixed Gruvbox Dark accents, visual effects, Dock sizes and Finder display." apply_appearance_defaults "$@"
