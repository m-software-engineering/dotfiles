# dotfiles

macOS environment config for GNU Stow. Each top-level directory is a package that mirrors a path under `$HOME`, except `test`.

The installer in [bash-scripts](https://github.com/m-software-engineering/bash-scripts) is the way to apply this repo. It clones, installs the Brewfile, stows packages, and prompts before appearance, wallpaper, and shortcuts.

```sh
bash -c "$(curl -fsSL https://raw.githubusercontent.com/m-software-engineering/bash-scripts/refs/heads/main/m-config-install.sh)"
```

## Update an existing clone

`pull.rebase` is true, so `git pull` refuses a dirty tree. Fast-forward, then restow and refresh Homebrew:

```sh
git -C "$HOME/dotfiles" fetch origin
git -C "$HOME/dotfiles" merge --ff-only origin/main
cd "$HOME/dotfiles"
stow --target "$HOME" --ignore='\.DS_Store$' \
  zsh git wezterm homebrew ssh codex opencode scripts images vscodium browser
brew bundle --file homebrew/.config/homebrew/Brewfile
```

Skip `test`. It contains the local script tests. The top-level `Brewfile` is a symlink to `homebrew/.config/homebrew/Brewfile`.

## Change one package

Edit the package, preview, then stow:

```sh
stow -n -v --target "$HOME" --ignore='\.DS_Store$' wezterm
stow --target "$HOME" --ignore='\.DS_Store$' wezterm
```

Remove it:

```sh
stow -D --target "$HOME" wezterm
```

Packages include `zsh`, `git`, `wezterm`, `homebrew`, `ssh`, `codex`, `opencode`, `scripts`, `images`, `vscodium`, and `browser`.

## Commands you actually run

```sh
scripts/scripts/macos-performance-beauty.sh --dry-run
scripts/scripts/macos-performance-beauty.sh
scripts/scripts/configure-shottr-alttab.sh --dry-run
scripts/scripts/configure-shottr-alttab.sh
scripts/scripts/macos-set-default-apps.sh --dry-run
scripts/scripts/vscodium-install-extensions.sh
scripts/scripts/macos-debloat.sh
homebrew/.config/homebrew/homebrew-maintenance.sh --dry-run --brewfile homebrew/.config/homebrew/Brewfile
```

The default apps script uses Swift from the Xcode Command Line Tools to set Safari for web links and HTML, Preview for PDFs, and WezTerm for scripts and Unix executables. macOS may ask you to confirm each changed association.

`macos-debloat.sh` is interactive. Do not pipe answers into it.

Wallpaper file: `images/images/cloud.jpg`. Stow links it to `$HOME/images/cloud.jpg`. The installer sets it; do not point the desktop at a copy outside the clone.

Theme is Catppuccin Latte. The appearance script sets light mode by deleting `AppleInterfaceStyle`, not by writing `Light`.

## Browsers

Stow puts the browser files under `~/browser`. Follow the [Safari setup guide](browser/browser/safari/SETUP.md) to import the bookmarks or restore extensions.

Chrome is available as a secondary browser. To export its extensions or manually open their Web Store pages in Chrome, run these commands from the dotfiles root:

```sh
DOTFILES_DIR="$PWD" scripts/scripts/browser-export-extensions.sh
DOTFILES_DIR="$PWD" scripts/scripts/browser-install-extensions.sh
```

Set `BROWSER_PROFILE_ROOT` to export from a different Chromium profile root.

## Constraints that break a clean install

- OpenCode is `opencode-v2` from `anomalyco/tap`. Do not add core `brew "opencode"`; both install an `opencode` binary.
- Do not commit Context7 keys, Codex project trust, or machine paths. The key lives in `$HOME/.config/m-config/context7.env`.

SSH defaults refuse agent and password auth until a host file opts in. After `stow ssh`, copy `$HOME/.ssh/config.d/example.conf` and point it at one key.

## Homebrew and ai-memory

The bundle includes Cursor, Handy for dictation, and LM Studio for local models on Apple Silicon. It installs ai-memory from `akitaonrails/tap`.

After Stow, the installer offers to configure ai-memory's MCP integration, hooks, skills, and user service for Codex and OpenCode with local configuration files. It skips agents whose configurations are symlinked, including links made by Stow. If neither agent is eligible, only the binary is installed. [ai-memory setup](https://github.com/akitaonrails/ai-memory/blob/main/docs/install.md#homebrew-macos-and-linux)

On an existing Mac, `type -a ai-memory` shows which copy runs first. The old installer linked `~/.local/bin/ai-memory` to `~/Applications/ai-memory/ai-memory`. To check the Homebrew build directly, run `"$(brew --prefix --installed akitaonrails/tap/ai-memory)/bin/ai-memory" --version`.

## Check

Install the local test tools with `brew install bats-core shellcheck`, then run:

```sh
bats test
shellcheck scripts/scripts/*.sh homebrew/.config/homebrew/homebrew-maintenance.sh test/*.bats
```
