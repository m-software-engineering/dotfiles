#!/usr/bin/env bats
# Checks that the managed shell finds Rust and Cargo tools without overwriting caller choices.

# shellcheck disable=SC2154

# @description Source the real Zsh config with isolated Homebrew, Cargo, and Oh My Zsh paths.
setup() {
  PROJECT_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." && pwd)"
  ZSHRC="${PROJECT_ROOT}/zsh/.zshrc"
  export HOME="${BATS_TEST_TMPDIR}/home"
  export HOMEBREW_PREFIX="${HOME}/Homebrew Prefix"
  export PATH=/usr/bin:/bin
  unset CARGO_HOME
  mkdir -p "${HOME}/.oh-my-zsh" "${HOMEBREW_PREFIX}/opt/rustup/bin" "${HOME}/.cargo/bin"
  touch "${HOME}/.oh-my-zsh/oh-my-zsh.sh"
  printf '#!/bin/sh\nexit 0\n' > "${HOMEBREW_PREFIX}/opt/rustup/bin/rustup"
  cp "${HOMEBREW_PREFIX}/opt/rustup/bin/rustup" "${HOMEBREW_PREFIX}/opt/rustup/bin/cargo"
  cp "${HOMEBREW_PREFIX}/opt/rustup/bin/rustup" "${HOME}/.cargo/bin/cargo-helper"
  chmod +x "${HOMEBREW_PREFIX}/opt/rustup/bin/"* "${HOME}/.cargo/bin/cargo-helper"
}

function zsh_exposes_keg_only_rustup_and_cargo_installed_tools { #@test
  run zsh -dfc 'source "$1"; command -v rustup; command -v cargo; command -v cargo-helper' _ "${ZSHRC}"

  [ "${status}" -eq 0 ]
  [ "${lines[0]}" = "${HOMEBREW_PREFIX}/opt/rustup/bin/rustup" ]
  [ "${lines[1]}" = "${HOMEBREW_PREFIX}/opt/rustup/bin/cargo" ]
  [ "${lines[2]}" = "${HOME}/.cargo/bin/cargo-helper" ]
}

function zsh_respects_cargo_home_and_does_not_duplicate_path_entries { #@test
  export CARGO_HOME="${HOME}/Custom Cargo"
  mkdir -p "${CARGO_HOME}/bin"
  cp "${HOME}/.cargo/bin/cargo-helper" "${CARGO_HOME}/bin/cargo-helper"

  run zsh -dfc 'source "$1"; source "$1"; command -v cargo-helper; printf "%s\n" "${path[@]}"' _ "${ZSHRC}"

  [ "${status}" -eq 0 ]
  [ "${lines[0]}" = "${CARGO_HOME}/bin/cargo-helper" ]
  [ "$(printf '%s\n' "${output}" | grep -Fxc "${HOMEBREW_PREFIX}/opt/rustup/bin")" -eq 1 ]
  [ "$(printf '%s\n' "${output}" | grep -Fxc "${CARGO_HOME}/bin")" -eq 1 ]
}

function zsh_homebrew_rustup_proxies_take_precedence_over_an_older_path_copy { #@test
  cp "${HOMEBREW_PREFIX}/opt/rustup/bin/cargo" "${HOME}/.cargo/bin/cargo"
  export PATH="${HOME}/.cargo/bin:${PATH}"

  run zsh -dfc 'source "$1"; command -v cargo' _ "${ZSHRC}"

  [ "${status}" -eq 0 ]
  [ "${output}" = "${HOMEBREW_PREFIX}/opt/rustup/bin/cargo" ]
}
