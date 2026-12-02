-- Reproduces the terminal layout, Gruvbox palette, opacity and input behavior.
local wezterm = require("wezterm")

local config = wezterm.config_builder()

-- Gruvbox Dark, medium contrast: https://github.com/morhetz/gruvbox
local gruvbox = {
  bg = "#282828",
  bg_hard = "#1d2021",
  bg1 = "#3c3836",
  bg2 = "#504945",
  bg3 = "#665c54",
  gray = "#928374",
  fg = "#ebdbb2",
  fg0 = "#fbf1c7",
  red = "#fb4934",
  green = "#b8bb26",
  yellow = "#fabd2f",
  blue = "#83a598",
  purple = "#d3869b",
  aqua = "#8ec07c",
  orange = "#fe8019",
}

config.color_schemes = {
  ["Gruvbox Dark"] = {
    foreground = gruvbox.fg,
    background = gruvbox.bg,
    cursor_bg = gruvbox.red,
    cursor_fg = gruvbox.bg,
    cursor_border = gruvbox.red,
    selection_fg = gruvbox.fg0,
    selection_bg = gruvbox.bg2,
    scrollbar_thumb = gruvbox.bg3,
    split = gruvbox.gray,
    compose_cursor = gruvbox.orange,
    ansi = {
      "#282828", "#cc241d", "#98971a", "#d79921",
      "#458588", "#b16286", "#689d6a", "#a89984",
    },
    brights = {
      gruvbox.gray, gruvbox.red, gruvbox.green, gruvbox.yellow,
      gruvbox.blue, gruvbox.purple, gruvbox.aqua, gruvbox.fg,
    },
  },
}
config.color_scheme = "Gruvbox Dark"

config.font = wezterm.font_with_fallback({
  { family = "FiraCode Nerd Font", weight = "Regular" },
  { family = "Fira Code", weight = "Regular" },
  "Symbols Nerd Font Mono",
  "Noto Color Emoji",
})
config.font_size = 13.0
config.line_height = 1.08

-- Preserve smooth Retina rendering and subtle translucency without returning
-- to the original 120 FPS and heavy-blur compositor cost.
config.front_end = "WebGpu"
config.webgpu_power_preference = "LowPower"
config.max_fps = 60
config.animation_fps = 30
config.cursor_blink_rate = 700

config.window_background_opacity = 0.92
config.macos_window_background_blur = 12
config.window_decorations = "INTEGRATED_BUTTONS|RESIZE"
config.window_padding = {
  left = 14,
  right = 14,
  top = 12,
  bottom = 10,
}

config.initial_cols = 120
config.initial_rows = 36
config.adjust_window_size_when_changing_font_size = false
config.audible_bell = "Disabled"
config.check_for_updates = false

config.use_fancy_tab_bar = true
config.hide_tab_bar_if_only_one_tab = false
config.show_new_tab_button_in_tab_bar = false
config.tab_bar_at_bottom = false
config.window_frame = {
  font = wezterm.font_with_fallback({
    { family = "FiraCode Nerd Font", weight = "Medium" },
    { family = "Fira Code", weight = "Medium" },
  }),
  font_size = 12.0,
  active_titlebar_bg = gruvbox.bg_hard,
  inactive_titlebar_bg = gruvbox.bg1,
}

config.colors = {
  tab_bar = {
    background = gruvbox.bg_hard,
    active_tab = {
      bg_color = gruvbox.red,
      fg_color = gruvbox.bg,
      intensity = "Bold",
    },
    inactive_tab = {
      bg_color = gruvbox.bg1,
      fg_color = gruvbox.fg,
    },
    inactive_tab_hover = {
      bg_color = gruvbox.bg,
      fg_color = gruvbox.fg,
    },
    new_tab = {
      bg_color = gruvbox.bg1,
      fg_color = gruvbox.fg,
    },
    new_tab_hover = {
      bg_color = gruvbox.bg2,
      fg_color = gruvbox.fg,
    },
  },
}

return config
