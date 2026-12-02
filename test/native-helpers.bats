#!/usr/bin/env bats
# Verifies the native command behavior without applying preferences or using real credentials.

# shellcheck disable=SC2154

# @description Keep native test artifacts in the test's disposable home.
setup() {
  PROJECT_ROOT="$(cd "$(dirname "${BATS_TEST_FILENAME}")/.." && pwd -P)"
  HELPERS="${PROJECT_ROOT}/scripts/scripts"
  TEST_HOME="${BATS_TEST_TMPDIR}/home with spaces"
  mkdir -p "${TEST_HOME}"
}

function wallpaper_validates_the_bundled_image_and_rejects_invalid_input { #@test
  run swift "${HELPERS}/macos-wallpaper.swift" check "${PROJECT_ROOT}/images/images/cloud.jpg"
  [ "${status}" -eq 0 ]
  [ "${output}" = wallpaper-image-ok ]

  printf 'not an image\n' > "${TEST_HOME}/invalid.jpg"
  run swift "${HELPERS}/macos-wallpaper.swift" check "${TEST_HOME}/invalid.jpg"
  [ "${status}" -eq 1 ]
  [[ "${output}" == *"not a readable image"* ]]
}

function developer_cleanup_applies_only_to_rebuildable_caches { #@test
  local derived="${TEST_HOME}/Library/Developer/Xcode/DerivedData"
  local archives="${TEST_HOME}/Library/Developer/Xcode/Archives"
  mkdir -p "${derived}" "${archives}"
  touch "${derived}/build-cache" "${archives}/release.xcarchive"

  run swift "${HELPERS}/macos-cleanup-files.swift" preview developer-caches "${TEST_HOME}"
  [ "${status}" -eq 0 ]
  [[ "${output}" == *DerivedData* ]]
  [[ "${output}" != *Archives* ]]
  [ -f "${derived}/build-cache" ]

  run swift "${HELPERS}/macos-cleanup-files.swift" apply developer-caches "${TEST_HOME}"
  [ "${status}" -eq 0 ]
  [ ! -e "${derived}" ]
  [ -f "${archives}/release.xcarchive" ]
}

function ios_backup_preview_keeps_the_latest_for_every_device { #@test
  local backups="${TEST_HOME}/Library/Application Support/MobileSync/Backup"
  local archived="${backups}/a-device-20200101-120000"
  local latest="${backups}/a-device"
  local other="${backups}/another-device"
  mkdir -p "${archived}" "${latest}" "${other}" "${backups}/another-device-20220101-120000"
  touch -t 202001011200 "${archived}" "${latest}" "${other}"

  run swift "${HELPERS}/macos-cleanup-files.swift" preview ios-backups "${TEST_HOME}"
  [ "${status}" -eq 0 ]
  [[ "${output}" == *"move to trash: "*"/a-device-20200101-120000" ]]
  [[ "${output}" != *"another-device-20220101-120000"* ]]
  [ -d "${archived}" ] && [ -d "${latest}" ] && [ -d "${other}" ]
}

function cleanup_refuses_symlinked_ancestors { #@test
  local outside="${BATS_TEST_TMPDIR}/outside"
  mkdir -p "${outside}/Developer/Xcode/DerivedData"
  touch "${outside}/Developer/Xcode/DerivedData/preserve"
  ln -s "${outside}" "${TEST_HOME}/Library"

  run swift "${HELPERS}/macos-cleanup-files.swift" apply developer-caches "${TEST_HOME}"
  [ "${status}" -eq 1 ]
  [[ "${output}" == *"Refusing to follow a symlink"* ]]
  [ -f "${outside}/Developer/Xcode/DerivedData/preserve" ]
}

function system_bash_accepts_cleanup_responses_and_eof { #@test
  local script="${HELPERS}/macos-debloat.sh"
  run /bin/bash -c 'source "$1"; ask_yn "Proceed?" 1' _ "${script}" <<< YeS
  [ "${status}" -eq 0 ]
  run /bin/bash -c 'source "$1"; ask_yn "Proceed?" 1' _ "${script}" <<< ""
  [ "${status}" -eq 1 ]
  run /bin/bash -c 'source "$1"; ask_yn "Proceed?" 0' _ "${script}" < /dev/null
  [ "${status}" -eq 1 ]
}
