#!/usr/bin/env bash
# Groups input-device preferences so trackpad behavior can be approved by itself.
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/scripts/lib/macos-defaults.sh
source "${script_dir}/lib/macos-defaults.sh"

# @description Apply trackpad gestures, natural scrolling, pointer speed and Force Click preferences.
# @noargs
apply_trackpad_defaults() {
  local domain
  for domain in com.apple.AppleMultitouchTrackpad com.apple.driver.AppleBluetoothMultitouch.trackpad; do
    macos_defaults_write "${domain}" TrackpadRightClick -bool true
    macos_defaults_write "${domain}" TrackpadScroll -bool true
    macos_defaults_write "${domain}" TrackpadHorizScroll -bool true
    macos_defaults_write "${domain}" TrackpadMomentumScroll -bool true
    macos_defaults_write "${domain}" TrackpadPinch -bool true
    macos_defaults_write "${domain}" TrackpadRotate -bool true
    macos_defaults_write "${domain}" Dragging -bool false
    macos_defaults_write "${domain}" DragLock -bool false
    macos_defaults_write "${domain}" TrackpadThreeFingerDrag -int 1
    macos_defaults_write "${domain}" TrackpadThreeFingerTapGesture -int 2
    macos_defaults_write "${domain}" TrackpadThreeFingerHorizSwipeGesture -int 0
    macos_defaults_write "${domain}" TrackpadThreeFingerVertSwipeGesture -int 0
    macos_defaults_write "${domain}" TrackpadFourFingerHorizSwipeGesture -int 2
    macos_defaults_write "${domain}" TrackpadFourFingerVertSwipeGesture -int 2
    macos_defaults_write "${domain}" TrackpadFourFingerPinchGesture -int 2
    macos_defaults_write "${domain}" TrackpadFiveFingerPinchGesture -int 2
    macos_defaults_write "${domain}" TrackpadTwoFingerDoubleTapGesture -int 1
    macos_defaults_write "${domain}" TrackpadTwoFingerFromRightEdgeSwipeGesture -int 3
  done

  macos_defaults_write NSGlobalDomain com.apple.swipescrolldirection -bool true
  macos_defaults_write NSGlobalDomain com.apple.trackpad.forceClick -bool false
  macos_defaults_write NSGlobalDomain com.apple.trackpad.scaling -float 1.5
}

macos_defaults_run_profile "$0" "Apply trackpad gestures, natural scrolling, pointer speed and Force Click preferences." apply_trackpad_defaults "$@"
