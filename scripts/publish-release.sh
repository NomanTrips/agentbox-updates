#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<'USAGE'
usage: scripts/publish-release.sh <version> --repo <owner/repo> [--prerelease] [--dry-run]

Examples:
  scripts/publish-release.sh v0.1.0 --repo w-key/agentbox-updates
  AGENTBOX_REPO=/home/brian/Desktop/agentbox scripts/publish-release.sh v0.1.0 --repo w-key/agentbox-updates

Requires:
  - gh CLI authenticated with permission to create releases in the public updates repo
  - Go toolchain available for the private AgentBox build
USAGE
}

VERSION="${1:-}"
if [[ -z "$VERSION" || "$VERSION" == -* ]]; then
  usage
  exit 2
fi
shift

GH_REPO=""
PRERELEASE=false
DRY_RUN=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo)
      GH_REPO="${2:-}"
      shift 2
      ;;
    --prerelease)
      PRERELEASE=true
      shift
      ;;
    --dry-run)
      DRY_RUN=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "unknown argument: $1" >&2
      usage
      exit 2
      ;;
  esac
done

if [[ -z "$GH_REPO" ]]; then
  echo "--repo <owner/repo> is required" >&2
  exit 2
fi

AGENTBOX_REPO="${AGENTBOX_REPO:-/home/brian/Desktop/agentbox}"
BUILD_SCRIPT="$AGENTBOX_REPO/tools/release/build_release.sh"
if [[ ! -x "$BUILD_SCRIPT" ]]; then
  echo "release builder not found or not executable: $BUILD_SCRIPT" >&2
  exit 1
fi

if [[ "$DRY_RUN" != true ]]; then
  command -v gh >/dev/null || { echo "gh CLI is required. Run: gh auth login" >&2; exit 1; }
fi
command -v sha256sum >/dev/null || { echo "sha256sum is required" >&2; exit 1; }

# Brian's machine has an old distro Go at /usr/bin/go; prefer the newer toolchain
# used by AgentBox builds when it exists.
if [[ -x /usr/local/go/bin/go ]]; then
  export PATH="/usr/local/go/bin:$PATH"
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
OUT_DIR="$WORK_DIR/releases"
BUILD_REPO="$WORK_DIR/agentbox-src"

# Build from a temporary copy so Go is free to update module metadata during the
# build without dirtying Brian's private working tree.
mkdir -p "$BUILD_REPO"
tar -C "$AGENTBOX_REPO" \
  --exclude=.git \
  --exclude=dist \
  --exclude='*.tar.gz' \
  -cf - . | tar -C "$BUILD_REPO" -xf -

# The old builder also emits a manifest; we ignore it here. BASE_URL is only supplied
# so the private repo's existing script can complete without special casing.
BASE_URL="https://github.com/$GH_REPO/releases/download/$VERSION" \
OUT_DIR="$OUT_DIR" \
CHANNEL="stable" \
GOFLAGS="${GOFLAGS:--mod=mod}" \
"$BUILD_REPO/tools/release/build_release.sh" "$VERSION"

ARCHIVE="$OUT_DIR/$VERSION/agentbox-$VERSION-linux-arm64.tar.gz"
if [[ ! -f "$ARCHIVE" ]]; then
  echo "expected archive missing: $ARCHIVE" >&2
  exit 1
fi

SHA_FILE="$ARCHIVE.sha256"
(
  cd "$(dirname "$ARCHIVE")"
  sha256sum "$(basename "$ARCHIVE")" > "$(basename "$SHA_FILE")"
)

cat <<SUMMARY
Prepared AgentBox release:
  repo:    $GH_REPO
  tag:     $VERSION
  archive: $ARCHIVE
  sha256:  $(awk '{print $1}' "$SHA_FILE")
SUMMARY

if [[ "$DRY_RUN" == true ]]; then
  echo "dry-run only; not creating GitHub Release"
  exit 0
fi

release_args=(
  release create "$VERSION"
  "$ARCHIVE"
  "$SHA_FILE"
  --repo "$GH_REPO"
  --title "AgentBox $VERSION"
  --notes "AgentBox app-layer release $VERSION."
  --latest
)
if [[ "$PRERELEASE" == true ]]; then
  release_args+=(--prerelease)
fi

gh "${release_args[@]}"

echo "Published: https://github.com/$GH_REPO/releases/tag/$VERSION"
