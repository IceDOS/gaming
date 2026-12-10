#!/usr/bin/env nix-shell
#! nix-shell -i bash -p curl git jq nix

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)"
CORE="${ICEDOS_CORE:-$REPO_ROOT/.icedos-core}"
[ -d "$CORE" ] || CORE="$REPO_ROOT/../core"
[ -f "$CORE/lib/update-lib.sh" ] || {
  echo "ERROR: core not found; set ICEDOS_CORE=/path/to/IceDOS/core" >&2
  exit 1
}
# shellcheck source=/dev/null
. "$CORE/lib/update-lib.sh"

# update_pin REPO ASSET_PREFIX ASSET_SUFFIX PIN: pins the latest stable release's ASSET_PREFIX-<tag>ASSET_SUFFIX.
update_pin() {
  local repo=$1 prefix=$2 suffix=$3 pin=$4

  info "Finding latest $repo release..."
  local tag
  tag=$(curl -sfL "https://git.magicbean.dev/api/v1/repos/$repo/releases/latest" | jq -r '.tag_name // ""')
  [ -n "$tag" ] || error "no release found for $repo"
  info "  Latest: $tag"

  local current
  current=$(read_pin "$pin" .rev)
  if [ "$tag" = "$current" ]; then
    info "  Already up to date ($tag)"
    return
  fi
  info "  Current: ${current:-none}"

  local url="https://git.magicbean.dev/$repo/releases/download/$tag/$prefix-$tag$suffix"

  info "  Hashing $prefix-$tag$suffix..."
  local hash
  hash=$(prefetch_file "$url" || echo "")
  local version="${tag#v}"
  require_nonempty "$repo" "$version" "$url" "$hash"
  info "  Hash: $hash"

  jq -n --arg version "$version" --arg rev "$tag" --arg url "$url" --arg hash "$hash" \
    '{version: $version, rev: $rev, url: $url, hash: $hash}' \
    | write_pin "$pin"

  info "  Updated: $version"
}

main() {
  banner "longshot updater"
  # Since v4 the builder ships as a bare ELF binary; the launcher is still an AppImage.
  update_pin MagicBeanDev/Longshot longshot-builder -linux-x64 "$SCRIPT_DIR/source.json"
  update_pin MagicBeanDev/LongshotLauncher LongshotLauncher -x86_64.AppImage "$SCRIPT_DIR/launcher.json"
}

main "$@"

echo ""
info "Done. Review changes with: git diff $SCRIPT_DIR"
