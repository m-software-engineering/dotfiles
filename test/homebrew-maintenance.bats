#!/usr/bin/env bats
# shellcheck disable=SC2154

# Mocks Brew and isolates the LaunchAgent script's log and lock paths.
setup() {
  PROJECT_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." && pwd)"
  MAINTENANCE="${PROJECT_ROOT}/homebrew/.config/homebrew/homebrew-maintenance.sh"
  export BREWFILE="${BATS_TEST_TMPDIR}/Brewfile"
  export LOG_DIR="${BATS_TEST_TMPDIR}/logs"
  export LOCK_DIR="${BATS_TEST_TMPDIR}/lock"
  export BREW_CALLS="${BATS_TEST_TMPDIR}/brew.calls"
  BIN_DIR="${BATS_TEST_TMPDIR}/bin"
  mkdir -p "${BIN_DIR}"
  touch "${BREWFILE}"

  cat > "${BIN_DIR}/brew" <<'STUB'
#!/bin/bash
printf '%s\n' "$*" >> "${BREW_CALLS}"
if [[ "$1" == "${BREW_FAIL_ON:-}" ]]; then
  exit 23
fi
STUB
  chmod +x "${BIN_DIR}/brew"
}

function maintenance_runs_brew_commands_in_order_and_releases_lock { #@test
  PATH="${BIN_DIR}:${PATH}" run bash "${MAINTENANCE}"

  [ "${status}" -eq 0 ]
  diff -u - "${BREW_CALLS}" <<CALLS
update
bundle install --file ${BREWFILE} --upgrade
upgrade --formula --no-ask
upgrade --cask --greedy --no-ask
cleanup --prune=14
CALLS
  [ ! -e "${LOCK_DIR}" ]
}

function maintenance_dry_run_only_prints_commands { #@test
  PATH="${BIN_DIR}:${PATH}" run bash "${MAINTENANCE}" --dry-run

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"[DRY] brew update"* ]]
  [[ "${output}" == *"[DRY] brew cleanup --prune=14"* ]]
  [ ! -e "${BREW_CALLS}" ]
  [ ! -e "${LOCK_DIR}" ]
}

function maintenance_propagates_a_brew_failure_and_releases_lock { #@test
  export BREW_FAIL_ON=bundle
  PATH="${BIN_DIR}:${PATH}" run bash "${MAINTENANCE}"

  [ "${status}" -eq 23 ]
  [ "$(cat "${BREW_CALLS}")" = "$(printf '%s\n' update "bundle install --file ${BREWFILE} --upgrade")" ]
  [ ! -e "${LOCK_DIR}" ]
}
