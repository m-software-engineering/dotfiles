#!/usr/bin/env bats
# Protects the optional ai-memory setup and the boundary around stowed agent configs.

# shellcheck disable=SC2154

# Simulates Homebrew's stable prefix and an older ai-memory earlier on PATH.
setup() {
  load "test_helper/common.bash"
  setup_installer_fixture
  HOME="$(cd -P -- "${TEST_HOME}" && pwd -P)"
  unset CODEX_HOME
  export BREW_AI_MEMORY_PREFIX="${HOME}/Homebrew Prefix/opt/ai-memory"
  export AI_MEMORY_CALL_LOG="${HOME}/ai-memory.calls"
  export LEGACY_CALL_LOG="${HOME}/legacy.calls"
  BIN_DIR="${HOME}/bin"
  LEGACY_BIN_DIR="${HOME}/.local/bin"
  mkdir -p "${BIN_DIR}" "${LEGACY_BIN_DIR}" "${BREW_AI_MEMORY_PREFIX}/bin"
  export PATH="${LEGACY_BIN_DIR}:${BIN_DIR}:/usr/bin:/bin"

  cat > "${BIN_DIR}/brew" << 'STUB'
#!/bin/sh
if [ "$*" = "--prefix --installed akitaonrails/tap/ai-memory" ]; then
  printf '%s\n' "${BREW_AI_MEMORY_PREFIX}"
  exit 0
fi
exit 12
STUB
  cat > "${BREW_AI_MEMORY_PREFIX}/bin/ai-memory" << 'STUB'
#!/bin/sh
printf '%s\n' "$@" > "${AI_MEMORY_CALL_LOG}"
if [ "$(command -v ai-memory)" != "$0" ]; then
  exit 21
fi
if [ "${AI_MEMORY_SETUP_FAIL:-}" = yes ]; then
  echo 'problem: setup fixture failed' >&2
  exit 7
fi
STUB
  cat > "${LEGACY_BIN_DIR}/ai-memory" << 'STUB'
#!/bin/sh
touch "${LEGACY_CALL_LOG}"
exit 19
STUB
  printf '#!/bin/sh\nexit 0\n' > "${BIN_DIR}/codex"
  printf '#!/bin/sh\nexit 0\n' > "${BIN_DIR}/opencode"
  chmod +x "${BIN_DIR}/brew" "${BIN_DIR}/codex" "${BIN_DIR}/opencode" \
    "${BREW_AI_MEMORY_PREFIX}/bin/ai-memory" "${LEGACY_BIN_DIR}/ai-memory"
}

function setup_uses_homebrew_and_names_both_local_agents { #@test
  [ "$(command -v ai-memory)" = "${LEGACY_BIN_DIR}/ai-memory" ]

  run setup_ai_memory <<< "y"

  [ "${status}" -eq 0 ]
  [ "$(cat "${AI_MEMORY_CALL_LOG}")" = $'setup\n--yes\n--agent\ncodex\n--agent\nopencode' ]
  [ ! -e "${LEGACY_CALL_LOG}" ]
  [ ! -e "${HOME}/.zshrc" ]
}

function setup_respects_declined_activation { #@test
  run setup_ai_memory <<< "n"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"user service and install MCP, hooks, and skills"* ]]
  [[ "${output}" == *"Skipping ai-memory activation."* ]]
  [ ! -e "${AI_MEMORY_CALL_LOG}" ]
  [ ! -e "${LEGACY_CALL_LOG}" ]
}

function setup_excludes_missing_agent_and_activates_only_the_available_one { #@test
  chmod -x "${BIN_DIR}/opencode"

  run setup_ai_memory <<< "y"

  [ "${status}" -eq 0 ]
  [ "$(cat "${AI_MEMORY_CALL_LOG}")" = $'setup\n--yes\n--agent\ncodex' ]
}

function setup_skips_symlinked_config_file_and_directory_without_prompting { #@test
  mkdir -p "${HOME}/.codex" "${HOME}/.config" "${HOME}/stowed/opencode"
  ln -s "${HOME}/stowed/config.toml" "${HOME}/.codex/config.toml"
  ln -s "${HOME}/stowed/opencode" "${HOME}/.config/opencode"

  run setup_ai_memory <<< "y"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Skipping Codex ai-memory integration"* ]]
  [[ "${output}" == *"Skipping OpenCode ai-memory integration"* ]]
  [[ "${output}" != *"[y/N]"* ]]
  [ ! -e "${AI_MEMORY_CALL_LOG}" ]
  [ ! -e "${LEGACY_CALL_LOG}" ]
  [ ! -e "${HOME}/stowed/config.toml" ]
}

function setup_skips_codex_when_the_relocated_hooks_path_has_a_symlink_ancestor { #@test
  mkdir -p "${HOME}/stowed/codex"
  ln -s "${HOME}/stowed" "${HOME}/linked"
  export CODEX_HOME="${HOME}/linked/codex"

  run setup_ai_memory <<< "y"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"${HOME}/linked is a symlink."* ]]
  [ "$(cat "${AI_MEMORY_CALL_LOG}")" = $'setup\n--yes\n--agent\nopencode' ]
}

function setup_skips_opencode_when_the_hooks_directory_is_linked { #@test
  mkdir -p "${HOME}/.config/opencode" "${HOME}/stowed/plugins"
  ln -s "${HOME}/stowed/plugins" "${HOME}/.config/opencode/plugins"

  run setup_ai_memory <<< "y"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Skipping OpenCode ai-memory integration"* ]]
  [ "$(cat "${AI_MEMORY_CALL_LOG}")" = $'setup\n--yes\n--agent\ncodex' ]
}

function setup_skips_activation_if_only_the_old_binary_is_available { #@test
  chmod -x "${BREW_AI_MEMORY_PREFIX}/bin/ai-memory"

  run setup_ai_memory <<< "y"

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Homebrew ai-memory is unavailable."* ]]
  [ ! -e "${AI_MEMORY_CALL_LOG}" ]
  [ ! -e "${LEGACY_CALL_LOG}" ]
}

function setup_failure_is_reported_and_the_installer_continues { #@test
  export AI_MEMORY_SETUP_FAIL=yes

  run bash -c 'source "$1"; setup_ai_memory <<< "y"; echo NEXT_STEP_RAN; report_install_result' _ "${INSTALLER}"

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"problem: setup fixture failed"* ]]
  [[ "${output}" == *"NEXT_STEP_RAN"* ]]
  [[ "${output}" == *"- ai-memory setup"* ]]
  [[ "${output}" == *"setup --agent codex --agent opencode"* ]]
}
