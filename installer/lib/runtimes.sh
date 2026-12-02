#!/bin/bash
# Keeps mise Node and rustup setup separate so runtime failures cannot obscure the installer flow.

mise_has_global_node() {
  command -v mise > /dev/null 2>&1 || return 1
  local installed
  installed="$(mise ls --global --installed node)" && [[ -n "${installed}" ]]
}

mise_node_idiomatic_enabled() {
  command -v mise > /dev/null 2>&1 || return 1
  mise settings get idiomatic_version_file_enable_tools 2> /dev/null | grep -q node
}

setup_node_runtime() {
  ensure_brew_on_path
  if ! command -v brew > /dev/null 2>&1; then
    log "Homebrew not found. Skipping Node runtime setup."
    return 0
  fi

  if ! command -v mise > /dev/null 2>&1; then
    log "mise is not installed."
    if confirm "Install mise with Homebrew now?"; then
      if ! brew install mise; then
        explain_failure "mise install" \
          "brew install mise exited non-zero. Node.js was not installed. The brew output above is the cause." \
          "Run: brew install mise. Fix the brew error, then re-run this installer."
        return 0
      fi
    else
      log "Skipping Node runtime setup."
      return 0
    fi
  fi

  if ! command -v mise > /dev/null 2>&1; then
    explain_failure "mise install did not put mise on PATH" \
      "brew install mise finished, but mise is not on PATH. Node.js was not configured." \
      "Run: command -v mise. If it is missing, run brew --prefix mise and re-run this installer in a new terminal."
    return 0
  fi

  if mise_has_global_node; then
    log "Node.js is already installed with mise. Skipping Node.js LTS install."
  elif confirm "Install Node.js LTS with mise and set it as the global default?"; then
    if ! mise use --global node@lts; then
      explain_failure "Node.js LTS install" \
        "mise use --global node@lts exited non-zero. The global Node default was not set. The mise output above is the cause." \
        "Run: mise use --global node@lts. Fix the mise error, then re-run this installer."
    fi
  else
    log "Skipping Node.js LTS install."
  fi

  if mise_node_idiomatic_enabled; then
    log "mise already reads .nvmrc and .node-version. Skipping."
  elif confirm "Enable mise support for .nvmrc and .node-version files?"; then
    if ! mise settings add idiomatic_version_file_enable_tools node; then
      explain_failure "mise idiomatic Node version files" \
        "mise settings add idiomatic_version_file_enable_tools node exited non-zero. .nvmrc and .node-version will not select Node." \
        "Run: mise settings add idiomatic_version_file_enable_tools node. Fix the mise error, then re-run this installer."
    fi
  else
    log "Skipping mise idiomatic Node version file support."
  fi
}

setup_rust_toolchain() {
  local prefix
  ensure_brew_on_path
  if ! command -v brew > /dev/null 2>&1 ||
    ! prefix="$(brew --prefix --installed rustup 2> /dev/null)" ||
    [[ "${prefix}" != /* || ! -x "${prefix}/bin/rustup" ]]; then
    log "Homebrew rustup is unavailable. Install the Brewfile before setting up Rust."
    return 0
  fi

  local rustup="${prefix}/bin/rustup"
  local components=""
  local default_toolchain=""
  # A new rustup installation has neither an installed toolchain nor a default.
  components="$("${rustup}" component list --toolchain stable --installed 2> /dev/null)" || components=""
  default_toolchain="$("${rustup}" default 2> /dev/null)" || default_toolchain=""
  local component
  local complete=true
  for component in rustc cargo rust-std rustfmt clippy rust-analyzer rust-src; do
    if ! printf '%s\n' "${components}" | grep -Eq "^${component}(-|$)"; then
      complete=false
      break
    fi
  done
  if [[ "${complete}" == true && -n "${default_toolchain}" ]]; then
    log "Rust stable and developer components are already installed. Skipping Rust setup."
    return 0
  fi

  if ! confirm "Install Rust stable with Cargo, Clippy, rustfmt, rust-analyzer, and rust-src?"; then
    log "Skipping Rust toolchain setup."
    return 0
  fi

  if ! "${rustup}" toolchain install stable --profile default \
    --component clippy --component rustfmt --component rust-analyzer --component rust-src; then
    explain_failure "Rust toolchain setup" \
      "Homebrew rustup could not install Rust stable and its developer components. See the rustup output above." \
      "Fix the reported download or toolchain error, then re-run this installer and accept Rust setup."
    return 0
  fi
  if [[ -z "${default_toolchain}" ]] && ! "${rustup}" default stable; then
    explain_failure "Rust default toolchain" \
      "Rust stable was installed, but rustup could not make it the default. See the rustup output above." \
      "Fix the reported rustup error, then re-run this installer and accept Rust setup."
    return 0
  fi
  log "Rust stable and developer components are ready. Existing default toolchains are preserved."
}
