#!/usr/bin/env bats
# Protects missing-component setup and preservation of the existing Rust default.

# shellcheck disable=SC2154

# @description Isolate Rust state and simulate Homebrew's keg-only prefix and a legacy PATH copy.
setup() {
  load "test_helper/common.bash"
  setup_installer_fixture
  export RUSTUP_PREFIX="${HOME}/Homebrew Prefix/opt/rustup"
  export RUST_CALLS="${HOME}/rustup.calls"
  export RUST_COMPONENTS="${HOME}/components"
  export RUST_DEFAULT="${HOME}/default"
  export LEGACY_CALLS="${HOME}/legacy.calls"
  BIN_DIR="${HOME}/bin"
  mkdir -p "${BIN_DIR}" "${RUSTUP_PREFIX}/bin"
  export PATH="${BIN_DIR}:/usr/bin:/bin"
  cat > "${BIN_DIR}/brew" << 'STUB'
#!/bin/sh
if [ "$*" = "--prefix --installed rustup" ]; then
  printf '%s\n' "${RUSTUP_PREFIX}"
  exit 0
fi
exit 12
STUB
  cat > "${BIN_DIR}/rustup" << 'STUB'
#!/bin/sh
touch "${LEGACY_CALLS}"
exit 19
STUB
  cat > "${RUSTUP_PREFIX}/bin/rustup" << 'STUB'
#!/bin/sh
case "$*" in
  'component list --toolchain stable --installed')
    cat "${RUST_COMPONENTS}"
    ;;
  default)
    cat "${RUST_DEFAULT}"
    ;;
  'toolchain install stable --profile default --component clippy --component rustfmt --component rust-analyzer --component rust-src')
    printf '%s\n' "$*" >> "${RUST_CALLS}"
    if [ "${RUST_INSTALL_FAIL:-}" = yes ]; then
      echo 'fixture: toolchain download failed' >&2
      exit 7
    fi
    ;;
  'default stable')
    printf '%s\n' "$*" >> "${RUST_CALLS}"
    if [ "${RUST_DEFAULT_FAIL:-}" = yes ]; then
      echo 'fixture: cannot write default' >&2
      exit 8
    fi
    printf 'stable-aarch64-apple-darwin (default)\n' > "${RUST_DEFAULT}"
    ;;
  *) exit 13 ;;
esac
STUB
  chmod +x "${BIN_DIR}/brew" "${BIN_DIR}/rustup" "${RUSTUP_PREFIX}/bin/rustup"
}

# @description Populate a complete stable installation without downloading any toolchain.
complete_rust_fixture() {
  local component
  for component in rustc cargo rust-std rustfmt clippy rust-analyzer; do
    printf '%s-aarch64-apple-darwin\n' "${component}"
  done > "${RUST_COMPONENTS}"
  printf 'rust-src\n' >> "${RUST_COMPONENTS}"
  printf 'stable-aarch64-apple-darwin (default)\n' > "${RUST_DEFAULT}"
}

function rust_setup_uses_homebrew_even_with_an_older_rustup_on_path { #@test
  [ "$(command -v rustup)" = "${BIN_DIR}/rustup" ]

  run setup_rust_toolchain <<< y

  [ "${status}" -eq 0 ]
  [[ "$(cat "${RUST_CALLS}")" == *"toolchain install stable --profile default --component clippy --component rustfmt --component rust-analyzer --component rust-src"* ]]
  [[ "$(cat "${RUST_CALLS}")" == *"default stable"* ]]
  [ ! -e "${LEGACY_CALLS}" ]
}

function rust_setup_declines_without_downloading_or_setting_a_default { #@test
  run setup_rust_toolchain <<< n

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Skipping Rust toolchain setup."* ]]
  [ ! -e "${RUST_CALLS}" ]
  [ ! -e "${RUST_DEFAULT}" ]
}

function rust_setup_skips_when_homebrew_rustup_is_unavailable { #@test
  chmod -x "${RUSTUP_PREFIX}/bin/rustup"

  run setup_rust_toolchain <<< y

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"Homebrew rustup is unavailable."* ]]
  [[ "${output}" != *"[y/N]"* ]]
  [ ! -e "${RUST_CALLS}" ]
}

function rust_setup_preserves_an_existing_nightly_default { #@test
  printf 'nightly-aarch64-apple-darwin (default)\n' > "${RUST_DEFAULT}"

  run setup_rust_toolchain <<< y

  [ "${status}" -eq 0 ]
  [[ "$(cat "${RUST_CALLS}")" == "toolchain install stable "* ]]
  [[ "$(cat "${RUST_CALLS}")" != *"default stable"* ]]
  [ "$(cat "${RUST_DEFAULT}")" = 'nightly-aarch64-apple-darwin (default)' ]
}

function rust_setup_skips_complete_installations_without_prompting { #@test
  complete_rust_fixture

  run setup_rust_toolchain

  [ "${status}" -eq 0 ]
  [[ "${output}" == *"already installed. Skipping Rust setup."* ]]
  [[ "${output}" != *"[y/N]"* ]]
  [ ! -e "${RUST_CALLS}" ]
}

function rust_setup_repairs_missing_editor_components { #@test
  complete_rust_fixture
  printf 'rustc-aarch64-apple-darwin\ncargo-aarch64-apple-darwin\nrust-std-aarch64-apple-darwin\n' > "${RUST_COMPONENTS}"

  run setup_rust_toolchain <<< y

  [ "${status}" -eq 0 ]
  [[ "$(cat "${RUST_CALLS}")" == *"--component rust-analyzer --component rust-src"* ]]
  [[ "$(cat "${RUST_CALLS}")" != *"default stable"* ]]
}

function rust_setup_sets_a_default_for_a_complete_toolchain_when_none_was_chosen { #@test
  complete_rust_fixture
  rm "${RUST_DEFAULT}"

  run setup_rust_toolchain <<< y

  [ "${status}" -eq 0 ]
  [[ "$(cat "${RUST_CALLS}")" == *"default stable"* ]]
}

function rust_download_failure_is_reported_and_later_steps_continue { #@test
  export RUST_INSTALL_FAIL=yes

  run bash -c 'source "$1"; setup_rust_toolchain <<< y; printf "CONTINUED\n"; report_install_result' _ "${INSTALLER}"

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"fixture: toolchain download failed"* ]]
  [[ "${output}" == *"CONTINUED"* ]]
  [[ "${output}" == *"Setup finished with failed steps."* ]]
  [[ "${output}" == *"Rust toolchain setup"* ]]
  [[ "$(cat "${RUST_CALLS}")" != *"default stable"* ]]
}

function rust_default_failure_is_reported_and_later_steps_continue { #@test
  export RUST_DEFAULT_FAIL=yes

  run bash -c 'source "$1"; setup_rust_toolchain <<< y; printf "CONTINUED\n"; report_install_result' _ "${INSTALLER}"

  [ "${status}" -eq 1 ]
  [[ "${output}" == *"fixture: cannot write default"* ]]
  [[ "${output}" == *"CONTINUED"* ]]
  [[ "${output}" == *"Rust default toolchain"* ]]
}
