#!/usr/bin/env bats
# Checks the terminal palette and preserves the approved appearance and layout.

# shellcheck disable=SC2154

# @description Evaluate the Lua configuration while isolating it from a running terminal.
function gruvbox_palette_preserves_the_confirmed_wezterm_appearance { #@test
  local project_root
  project_root="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." && pwd)"
  run lua - "${project_root}/wezterm/.config/wezterm/wezterm.lua" << 'LUA'
package.preload.wezterm = function()
  return {
    config_builder = function() return {} end,
    font_with_fallback = function(fonts) return fonts end,
  }
end
local config = dofile(arg[1])
local palette = config.color_schemes[config.color_scheme]
assert(config.color_scheme == "Gruvbox Dark")
assert(palette.background == "#282828")
assert(palette.foreground == "#ebdbb2")
assert(palette.cursor_bg == "#fb4934")
assert(palette.brights[2] == "#fb4934")
assert(config.colors.tab_bar.active_tab.bg_color == "#fb4934")
assert(config.window_background_opacity == 0.92)
assert(config.macos_window_background_blur == 12)
assert(config.window_decorations == "INTEGRATED_BUTTONS|RESIZE")
assert(config.hide_tab_bar_if_only_one_tab == false)
assert(config.use_fancy_tab_bar == true)
assert(config.animation_fps == 30)
assert(config.cursor_blink_rate == 700)
assert(config.font_size == 13)
LUA

  [ "${status}" -eq 0 ]
}
