#!/usr/bin/env bats
# Verifies the linked Rex palette and checks the profile's preference writes.

# shellcheck disable=SC2154

setup() {
  PROJECT_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." && pwd)"
  PALETTE="${PROJECT_ROOT}/rex/.config/rex/Gruvbox Dark"
  PROFILE="${PROJECT_ROOT}/scripts/scripts/macos-rex-appearance.sh"
}

function the_rex_theme_preserves_gruvbox_and_the_custom_terminal_colors { #@test
  run lua - "${PALETTE}" << 'LUA'
local colors = {}
local palette = {}
for line in io.lines(arg[1]) do
  local key, value = line:match("^([a-z-]+) = (.+)$")
  if key == "palette" then
    local index, color = value:match("^(%d+)=(#%x%x%x%x%x%x)$")
    assert(index and not palette[tonumber(index) + 1], line)
    palette[tonumber(index) + 1] = color
  elseif key then
    colors[key] = value
  end
end
assert(colors.background == "#282828")
assert(colors.foreground == "#ebdbb2")
assert(colors["cursor-color"] == "#fb4934")
assert(colors["cursor-text"] == "#282828")
assert(colors["selection-background"] == "#504945")
assert(colors["selection-foreground"] == "#fbf1c7")
assert(table.concat(palette, " ") == "#282828 #cc241d #98971a #d79921 #458588 #b16286 #689d6a #a89984 #928374 #fb4934 #b8bb26 #fabd2f #83a598 #d3869b #8ec07c #ebdbb2")
LUA

  [ "${status}" -eq 0 ]
}

function the_rex_profile_previews_and_applies_only_rex_preferences { #@test
  local bin_dir="${BATS_TEST_TMPDIR}/bin"
  mkdir -p "${bin_dir}"
  cat > "${bin_dir}/defaults" << 'STUB'
#!/bin/bash
[[ "$1" == write && "$2" == com.superlogical.rex ]] || exit 2
printf '%s\n' "$*" >> "${REX_DEFAULTS_LOG}"
STUB
  chmod +x "${bin_dir}/defaults"
  export REX_DEFAULTS_LOG="${BATS_TEST_TMPDIR}/defaults.log"

  PATH="${bin_dir}:${PATH}" run bash "${PROFILE}" --dry-run
  [ "${status}" -eq 0 ]
  [[ "${output}" == *"[DRY] defaults write com.superlogical.rex Workspace.terminalFontPointSize -float 13"* ]]
  [ ! -e "${REX_DEFAULTS_LOG}" ]

  PATH="${bin_dir}:${PATH}" run bash "${PROFILE}"
  [ "${status}" -eq 0 ]
  grep -Fx 'write com.superlogical.rex Workspace.terminalCursorBlinkIntervalMilliseconds -int 700' "${REX_DEFAULTS_LOG}"
  grep -Fx 'write com.superlogical.rex Workspace.windowTransparencyPercent -float 8' "${REX_DEFAULTS_LOG}"
  grep -Fx 'write com.superlogical.rex Workspace.tabBarEdge -string top' "${REX_DEFAULTS_LOG}"
}
