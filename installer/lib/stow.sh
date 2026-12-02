#!/bin/bash
# Keeps planning, backing up conflicts, linking and recovery together so Stow failures preserve user files.

# @description Validate an allowlist so repository tooling can never be stowed by directory discovery.
discover_stow_packages() {
  local manifest="${TARGET_DIR}/Stowfile"
  local package
  local packages=()
  if [[ ! -r "${manifest}" ]]; then
    printf 'Cannot read the package list at %s.\n' "${manifest}" >&2
    return 1
  fi
  while IFS= read -r package || [[ -n "${package}" ]]; do
    [[ -z "${package}" || "${package}" == \#* ]] && continue
    if [[ ! "${package}" =~ ^[a-z][a-z0-9-]*$ || ! -d "${TARGET_DIR}/${package}" || -L "${TARGET_DIR}/${package}" ]]; then
      printf 'Invalid or missing Stow package %q in %s.\n' "${package}" "${manifest}" >&2
      return 1
    fi
    if [[ "${#packages[@]}" -gt 0 ]] && array_contains "${package}" "${packages[@]}"; then
      printf 'Duplicate Stow package %q in %s.\n' "${package}" "${manifest}" >&2
      return 1
    fi
    packages+=("${package}")
  done < "${manifest}"
  if [[ "${#packages[@]}" -eq 0 ]]; then
    printf 'No packages were listed in %s.\n' "${manifest}" >&2
    return 1
  fi
  printf '%s\n' "${packages[@]}"
}

# @description Extract only paths from GNU Stow's two known conflict messages.
extract_stow_conflict_targets() {
  local line rel
  local symlink_prefix='existing target is not owned by stow: '
  local file_separator=' over existing target '
  local file_suffix=' since neither a link nor a directory and --adopt not specified'
  while IFS= read -r line; do
    if [[ "${line}" == *"${symlink_prefix}"* ]]; then
      rel="${line#*"${symlink_prefix}"}"
    elif [[ "${line}" == *"${file_separator}"*"${file_suffix}" ]]; then
      rel="${line#*"${file_separator}"}"
      rel="${rel%"${file_suffix}"}"
    else
      continue
    fi
    printf '%s\n' "${rel#./}"
  done
}

# @description Ensure every parent of a home-relative conflict is a physical directory.
valid_conflict_parent() {
  local rel="$1"
  local parent="${HOME}"
  local component
  case "/${rel}/" in
    *//* | */./* | */../* | */.dotfiles-backup/*) return 1 ;;
  esac
  while [[ "${rel}" == */* ]]; do
    component="${rel%%/*}"
    parent="${parent}/${component}"
    [[ -d "${parent}" && ! -L "${parent}" ]] || return 1
    rel="${rel#*/}"
  done
}

# @description Validate an existing conflict or symlink before moving it.
valid_conflict_target() {
  valid_conflict_parent "$1" && [[ -e "${HOME}/$1" || -L "${HOME}/$1" ]]
}

# @description Move a conflict to a vacant path and detect a no-clobber move that skipped it.
move_stow_conflict() {
  local source="$1"
  local destination="$2"
  [[ ! -e "${destination}" && ! -L "${destination}" ]] &&
    mv -n -- "${source}" "${destination}" &&
    [[ ! -e "${source}" && ! -L "${source}" ]] &&
    [[ -e "${destination}" || -L "${destination}" ]]
}

# @description Return moved files when safe and show recovery paths for targets that became occupied.
restore_stow_conflicts() {
  local backup_dir="$1"
  shift
  local rel
  local restored=0
  for rel in "$@"; do
    if ! valid_conflict_parent "${rel}" ||
      ! move_stow_conflict "${backup_dir}/${rel}" "${HOME}/${rel}"; then
      printf 'Kept your original at %s. Inspect %s before restoring it.\n' \
        "${backup_dir}/${rel}" "${HOME}/${rel}" >&2
      restored=1
    else
      log "Restored ${HOME}/${rel}."
    fi
  done
  return "${restored}"
}

# @description Validate the entire conflict set before moving files and restore originals on failure.
backup_and_stow() {
  local dry_output="$1"
  local review_dir="$2"
  shift 2
  local conflicts=()
  local moved=()
  local rel other

  while IFS= read -r rel; do
    [[ -n "${rel}" ]] || continue
    if ! valid_conflict_target "${rel}"; then
      printf 'Cannot safely back up conflict %q.\n' "${rel}" >&2
      return 1
    fi
    if [[ "${#conflicts[@]}" -gt 0 ]] && array_contains "${rel}" "${conflicts[@]}"; then
      continue
    fi
    if [[ "${#conflicts[@]}" -gt 0 ]]; then
      for other in "${conflicts[@]}"; do
        if [[ "${other}" == "${rel}/"* || "${rel}" == "${other}/"* ]]; then
          printf 'Cannot safely back up overlapping conflicts %q and %q.\n' "${rel}" "${other}" >&2
          return 1
        fi
      done
    fi
    conflicts+=("${rel}")
  done < <(extract_stow_conflict_targets <<< "${dry_output}")
  if [[ "${#conflicts[@]}" -eq 0 ]]; then
    printf 'No safe conflict paths could be read from Stow.\n' >&2
    return 1
  fi

  local backup_dir
  backup_dir="$(mktemp -d "${review_dir}/backup.XXXXXX")" || return 1
  log "Original files will be kept in ${backup_dir}."
  for rel in "${conflicts[@]}"; do
    if ! valid_conflict_target "${rel}" ||
      ! mkdir -p -- "${backup_dir}/$(dirname -- "${rel}")" ||
      ! move_stow_conflict "${HOME}/${rel}" "${backup_dir}/${rel}"; then
      printf 'Could not move %s into %s.\n' "${HOME}/${rel}" "${backup_dir}" >&2
      [[ "${#moved[@]}" -eq 0 ]] || restore_stow_conflicts "${backup_dir}" "${moved[@]}"
      return 1
    fi
    moved+=("${rel}")
    log "Backed up ${rel}."
  done

  if stow -v "$@"; then
    log "Stow linked the selected packages. Originals are in ${backup_dir}."
    return 0
  fi
  restore_stow_conflicts "${backup_dir}" "${moved[@]}"
  return 1
}

# @description Serialize changes and reject a plan that changed while waiting for confirmation.
apply_stow_plan() {
  local approved_plan="$1"
  local approved_status="$2"
  local review_dir="$3"
  shift 3
  if ! /usr/bin/lockf -s -t 0 9; then
    printf 'Could not lock the Stow destination. Finish the other run or check %s.\n' "${review_dir}" >&2
    return 1
  fi
  local current_plan current_status=0
  current_plan="$(stow -n -v "$@" 2>&1)" || current_status=$?
  if [[ "${approved_plan}" != "${current_plan}" || "${approved_status}" != "${current_status}" ]]; then
    printf 'The Stow plan changed. Run the installer again to review it.\n%s\n' "${current_plan}" >&2
    return 1
  fi
  if [[ "${current_status}" -eq 0 ]]; then
    stow -v "$@"
  else
    backup_and_stow "${current_plan}" "${review_dir}" "$@"
  fi
}

# @description Preview the links, ask before backing up conflicts, and report failures centrally.
stow_packages() {
  if ! command -v stow > /dev/null 2>&1; then
    log "GNU Stow not found. Skipping stow step."
    return 0
  fi
  local packages
  if ! packages="$(discover_stow_packages)"; then
    explain_failure "Stow package list" "The selected checkout has no usable Stowfile." \
      "Update the checkout or choose a checkout with the installer and its Stowfile."
    return 0
  fi

  log "Packages for ${HOME}: $(printf '%s' "${packages}" | tr '\n' ' ')"
  if ! confirm "Review the links GNU Stow would create?"; then
    log "Skipping Stow."
    return 0
  fi

  local stow_args=(-d "${TARGET_DIR}" -t "${HOME}")
  local item dry_output dry_status=0
  for item in "${STOW_IGNORE_PATTERNS[@]}"; do
    stow_args+=(--ignore="${item}")
  done
  while IFS= read -r item; do
    stow_args+=("${item}")
  done <<< "${packages}"

  dry_output="$(stow -n -v "${stow_args[@]}" 2>&1)" || dry_status=$?
  if [[ "${dry_status}" -ne 0 ]]; then
    printf '%s\n' "${dry_output}"
    if [[ -z "$(extract_stow_conflict_targets <<< "${dry_output}")" ]]; then
      explain_failure "Stow dry-run" "Stow exited ${dry_status} without a recognized conflict." \
        "Fix the error printed by Stow before retrying."
      return 0
    fi
    if ! confirm "Back up the listed conflicts and create the links?"; then
      log "Skipping Stow. Existing files were kept."
      return 0
    fi
  else
    if ! grep -Eq '^(LINK|UNLINK|MKDIR):' <<< "${dry_output}"; then
      log "Stow packages are already linked. Skipping."
      return 0
    fi
    printf '%s\n' "${dry_output}"
    if ! confirm "Create these links?"; then
      log "Skipping Stow."
      return 0
    fi
  fi

  local review_dir="${HOME}/.dotfiles-backup"
  if [[ -L "${review_dir}" ]] || ! (
    umask 077
    mkdir -p -- "${review_dir}"
  ) ||
    [[ -L "${review_dir}/.stow.lock" ]] ||
    ! apply_stow_plan "${dry_output}" "${dry_status}" "${review_dir}" "${stow_args[@]}" 9>> "${review_dir}/.stow.lock"; then
    explain_failure "Stow packages" "The confirmed links could not all be applied." \
      "Check the paths and recovery messages above. Any retained originals are under ${review_dir}."
  fi
}
