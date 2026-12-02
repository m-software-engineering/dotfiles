#!/usr/bin/env bash
# Runs the complete Bats suite from the checkout root.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." > /dev/null 2>&1 && pwd)"
cd "${repo_root}"

"${repo_root}/tools/check-tools.sh" bats

bats --print-output-on-failure test "$@"
