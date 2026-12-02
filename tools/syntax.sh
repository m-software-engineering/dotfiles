#!/usr/bin/env bash
# Parses each shell file independently with the Bash shipped by macOS.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." > /dev/null 2>&1 && pwd)"
cd "${repo_root}"

while IFS= read -r shell_file; do
  case "${shell_file}" in
    *.sh | *.bash) /bin/bash -n "${shell_file}" ;;
  esac
done < <("./tools/list-shell-files.sh")
