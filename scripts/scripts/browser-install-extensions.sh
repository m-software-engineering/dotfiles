#!/usr/bin/env bash
set -euo pipefail

# scripts/browser-install-extensions.sh
#
# Opens Chrome Web Store pages in Chrome for manual installation.

DOTFILES_DIR="${DOTFILES_DIR:-"$HOME/dotfiles"}"
if [[ -z "${URLS_FILE:-}" ]]; then
  URLS_FILE="$DOTFILES_DIR/browser/browser/chrome/extensions-urls.txt"
  if [[ ! -f "$URLS_FILE" && -f "$DOTFILES_DIR/browser/extensions-urls.txt" ]]; then
    URLS_FILE="$DOTFILES_DIR/browser/extensions-urls.txt"
  fi
fi

if [ ! -f "$URLS_FILE" ]; then
  echo "URLs file not found: $URLS_FILE"
  echo "Run: scripts/scripts/browser-export-extensions.sh"
  exit 1
fi

ans=""
read -r -p "Open extension pages from $URLS_FILE in Google Chrome? [y/N] " ans || true
ans="${ans:-N}"
case "$ans" in
  y|Y|[yY][eE][sS]) ;;
  *) echo "Aborted."; exit 0 ;;
esac

if ! command -v open >/dev/null 2>&1; then
  echo "'open' command not found (this script is for macOS)."
  exit 1
fi

# Accept both the generated links and full URLs copied from the Chrome Web Store.
store_url_pattern='^https://(chromewebstore\.google\.com/detail|chrome\.google\.com/webstore/detail)/([^/?#[:space:]]+/)?[a-p]{32}([?#][^[:space:]]*)?$'
while IFS= read -r url || [[ -n "$url" ]]; do
  url="${url%$'\r'}"
  [[ -n "$url" && "$url" != \#* ]] || continue
  if [[ ! "$url" =~ $store_url_pattern ]]; then
    printf 'Invalid Chrome Web Store URL: %s\n' "$url" >&2
    exit 1
  fi
  if ! open -b com.google.Chrome "$url"; then
    printf 'Could not open %s in Google Chrome. Check that Chrome is installed.\n' "$url" >&2
    exit 1
  fi
  sleep 0.15
done < "$URLS_FILE"

echo "Done. Install each extension from the opened Chrome Web Store pages."
