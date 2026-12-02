#!/usr/bin/env bash
# Runs the project quality checks in the same order locally and in CI.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." > /dev/null 2>&1 && pwd)"
cd "${repo_root}"

"${repo_root}/tools/check-tools.sh"
"${repo_root}/tools/syntax.sh"
"${repo_root}/tools/format.sh" --check
"${repo_root}/tools/lint.sh"
"${repo_root}/tools/check-native.sh"
"${repo_root}/tools/test.sh"
