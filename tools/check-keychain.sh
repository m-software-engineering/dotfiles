#!/bin/bash
# Exercises store, read and rotation with a disposable Keychain so verification never uses real API keys.
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
scratch="$(mktemp -d)"
keychain="${scratch}/fixture.keychain-db"
helper="${scratch}/m-config-keychain"
fixture_password="m-config-disposable-fixture"

# @description Remove the fixture keychain so its entry also leaves the search list.
clean_fixture() {
  local status=$?
  if [[ -e "${keychain}" ]]; then
    /usr/bin/security delete-keychain "${keychain}" || status=1
  fi
  rm -f -- "${helper}" "${scratch}/compiler.log"
  rmdir -- "${scratch}" || status=1
  exit "${status}"
}

trap clean_fixture EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
if ! swiftc -D M_CONFIG_KEYCHAIN_TESTING -O "${repo_root}/scripts/scripts/m-config-keychain.swift" \
  -o "${helper}" > "${scratch}/compiler.log" 2>&1; then
  cat "${scratch}/compiler.log" >&2
  exit 1
fi
/usr/bin/security create-keychain -p "${fixture_password}" "${keychain}"
/usr/bin/security unlock-keychain -p "${fixture_password}" "${keychain}"

keychain_args=(--keychain "${keychain}")
missing_status=0
"${helper}" "${keychain_args[@]}" has fixture || missing_status=$?
[[ "${missing_status}" -eq 3 ]]

for expected in first-fake-key rotated-fake-key; do
  printf '%s' "${expected}" | "${helper}" "${keychain_args[@]}" store fixture
  "${helper}" "${keychain_args[@]}" has fixture
  # shellcheck disable=SC2016
  "${helper}" "${keychain_args[@]}" run fixture FIXTURE_API_KEY /bin/bash -c \
    '[[ "${FIXTURE_API_KEY:-}" == "$1" ]]' _ "${expected}"
done
printf '%s\n' 'Disposable Keychain verified: missing, store, read and rotate.'
