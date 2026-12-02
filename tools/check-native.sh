#!/bin/bash
# Verifies the native helpers and scheduler definition before the behavioral tests run.
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "${repo_root}"

for swift_file in scripts/scripts/*.swift; do
  printf 'Type-checking %s\n' "${swift_file}"
  swiftc -typecheck "${swift_file}"
done
plutil -lint homebrew/Library/LaunchAgents/*.plist
