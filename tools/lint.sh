#!/usr/bin/env bash
# Checks the shell sources and fixtures together so integrations receive the same lint coverage.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." > /dev/null 2>&1 && pwd)"
cd "${repo_root}"

"${repo_root}/tools/check-tools.sh" shellcheck

shell_files=()
while IFS= read -r shell_file; do
  shell_files+=("${shell_file}")
done < <("./tools/list-shell-files.sh")
if [[ "${#shell_files[@]}" -eq 0 ]]; then
  exit 0
fi

shellcheck -x --shell=bash "${shell_files[@]}"
