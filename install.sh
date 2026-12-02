#!/bin/bash
# Provides one stable command that runs the installer from the selected dotfiles release.
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
exec /bin/bash "${repo_root}/installer/m-config-install.sh" "$@"
