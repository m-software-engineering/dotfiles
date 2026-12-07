#!/usr/bin/env bash
# Applies the desktop settings that Rex stores outside its Lua config.
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/scripts/lib/macos-defaults.sh
source "${script_dir}/lib/macos-defaults.sh"

# @description Set only the Rex desktop preferences owned by the dotfiles.
apply_rex_appearance() {
  local domain="com.superlogical.rex"
  macos_defaults_write "${domain}" Workspace.appearance -string dark
  macos_defaults_write "${domain}" Workspace.tabStyle -string horizontal
  macos_defaults_write "${domain}" Workspace.tabBarEdge -string top
  macos_defaults_write "${domain}" Workspace.toolbarBehavior -string alwaysShow
  macos_defaults_write "${domain}" Workspace.terminalFontName -string "FiraCode Nerd Font"
  macos_defaults_write "${domain}" Workspace.terminalFontStyle -string Regular
  macos_defaults_write "${domain}" Workspace.terminalFontPointSize -float 13
  macos_defaults_write "${domain}" Workspace.terminalCellHeightPercent -float 1.08
  macos_defaults_run defaults write "${domain}" Workspace.terminalFallbackFontNames -array \
    "Fira Code" "Symbols Nerd Font Mono" "Noto Color Emoji"
  macos_defaults_write "${domain}" Workspace.terminalPaddingX -float 14
  # Rex shares one value across the top and bottom of the pane.
  macos_defaults_write "${domain}" Workspace.terminalPaddingY -float 11
  macos_defaults_write "${domain}" Workspace.terminalCursorBlinkUsesCustomInterval -bool true
  macos_defaults_write "${domain}" Workspace.terminalCursorBlinkIntervalMilliseconds -int 700
  macos_defaults_write "${domain}" Workspace.experiments.isAdvancedAppearanceEnabled -bool true
  macos_defaults_write "${domain}" Workspace.windowTransparencyPercent -float 8
  # Rex measures blur relative to the system material instead of using a pixel radius.
  macos_defaults_write "${domain}" Workspace.windowBlurPercent -float 25
  macos_defaults_write "${domain}" SUAutomaticallyUpdate -bool false
  macos_defaults_write "${domain}" SUEnableAutomaticChecks -bool false
  macos_defaults_log 'Import the Gruvbox Dark file from the rex package in Rex → Settings → Themes → Import Theme.'
}

macos_defaults_run_profile "$0" "Apply the Rex desktop appearance." apply_rex_appearance "$@"
