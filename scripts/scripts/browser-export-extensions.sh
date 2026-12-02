#!/usr/bin/env bash
# Exports installed Chrome extensions so the secondary browser can be restored on a new Mac.
set -euo pipefail

DOTFILES_DIR="${DOTFILES_DIR:-"$HOME/dotfiles"}"
BROWSER_DIR="$DOTFILES_DIR/browser/browser/chrome"
OUT_IDS="$BROWSER_DIR/extensions-ids.txt"
OUT_URLS="$BROWSER_DIR/extensions-urls.txt"
OUT_LOG="$BROWSER_DIR/extensions-export.log"

# Allow other Chromium profiles, including the legacy CHROME_PROFILE_ROOT override.
BROWSER_PROFILE_ROOT="${BROWSER_PROFILE_ROOT:-${CHROME_PROFILE_ROOT:-"$HOME/Library/Application Support/Google/Chrome"}}"

mkdir -p "$BROWSER_DIR"

# Save a diagnostic log alongside the generated manifests.
log() { printf '%s\n' "$*" | tee -a "$OUT_LOG"; }

# Determine which Chromium-family profiles exist (Default, Profile 1, Profile 2, ...)
discover_profiles() {
  local root="$1"
  if [ ! -d "$root" ]; then
    return 0
  fi
  # Profiles have Preferences file; extension dirs live under Extensions/
  find "$root" -maxdepth 1 -type d \( -name "Default" -o -name "Profile *" \) -print 2> /dev/null
}

extract_ext_ids_from_profile() {
  local profile_dir="$1"
  local ext_dir="$profile_dir/Extensions"
  [ -d "$ext_dir" ] || return 0

  # Each first-level folder name under Extensions/ is the extension ID.
  find "$ext_dir" -maxdepth 1 -mindepth 1 -type d -print 2> /dev/null |
    awk -F/ '{print $NF}' |
    grep -E '^[a-p]{32}$' || true
}

: > "$OUT_LOG"
log "Browser extension export started: $(date)"
log "DOTFILES_DIR: $DOTFILES_DIR"
log "BROWSER_PROFILE_ROOT: $BROWSER_PROFILE_ROOT"

profiles=()
while IFS= read -r p; do
  profiles+=("$p")
done < <(discover_profiles "$BROWSER_PROFILE_ROOT")

if [ "${#profiles[@]}" -eq 0 ]; then
  log "No Chromium browser profiles found under: $BROWSER_PROFILE_ROOT"
  log "If your profile root is different, set BROWSER_PROFILE_ROOT."
  exit 1
fi

tmp_ids="$(mktemp)"
trap 'rm -f "$tmp_ids"' EXIT

for prof in "${profiles[@]}"; do
  log "Scanning profile: $prof"
  extract_ext_ids_from_profile "$prof" >> "$tmp_ids"
done

{
  printf '%s\n' '# Records installed Chromium extension IDs so the inventory can be compared or regenerated.'
  LC_ALL=C sort -u "$tmp_ids"
} > "$OUT_IDS"
{
  printf '%s\n' '# Lists Chrome Web Store links for restoring extensions in the secondary browser.'
  awk '!/^#/ {print "https://chromewebstore.google.com/detail/" $1}' "$OUT_IDS"
} > "$OUT_URLS"

count_ids="$(awk '!/^#/ {count++} END {print count+0}' "$OUT_IDS")"
log "Export complete."
log "Found $count_ids extension IDs."
log "Wrote:"
log "  - $OUT_IDS"
log "  - $OUT_URLS"
log "Browser extension export finished: $(date)"
