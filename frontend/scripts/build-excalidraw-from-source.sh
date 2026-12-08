#!/usr/bin/env bash
set -euo pipefail

REPO_URL="https://github.com/excalidraw/excalidraw.git"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
EXCALIDRAW_COMMIT="$(tr -d '[:space:]' < "$SCRIPT_DIR/../.excalidraw-commit")"
CLONE_DIR=$(mktemp -d)
VENDOR_DIR="$(cd "$(dirname "$0")/.." && pwd)/vendor"

cleanup() { rm -rf "$CLONE_DIR"; }
trap cleanup EXIT

# Skip if vendor tarballs already exist for this commit
STAMP_FILE="$VENDOR_DIR/.commit"
if [ -f "$STAMP_FILE" ] && [ "$(cat "$STAMP_FILE")" = "$EXCALIDRAW_COMMIT" ]; then
  echo "Vendor tarballs already match commit $EXCALIDRAW_COMMIT, skipping build."
  exit 0
fi

echo "Cloning excalidraw at $EXCALIDRAW_COMMIT..."
git clone --depth 1 "$REPO_URL" "$CLONE_DIR"
(cd "$CLONE_DIR" && git fetch --depth 1 origin "$EXCALIDRAW_COMMIT" && git checkout "$EXCALIDRAW_COMMIT")

# Upstream is a pnpm workspace (packages reference each other via
# `workspace:*`, which only `pnpm pack` rewrites to real versions). Use a
# global pnpm if present, otherwise run the version upstream pins.
if command -v pnpm >/dev/null 2>&1; then
  PNPM=(pnpm)
else
  PNPM_SPEC=$(node -p "require('$CLONE_DIR/package.json').packageManager || 'pnpm@11'")
  PNPM=(npx --yes "$PNPM_SPEC")
fi

echo "Installing dependencies..."
(cd "$CLONE_DIR" && "${PNPM[@]}" install --frozen-lockfile)

echo "Building packages..."
(cd "$CLONE_DIR" && "${PNPM[@]}" build:packages)

echo "Packing tarballs..."
rm -rf "$VENDOR_DIR"
mkdir -p "$VENDOR_DIR"
for pkg in common math sloppy laser-pointer element history fractional-indexing utils excalidraw; do
  tgz=$(cd "$CLONE_DIR/packages/$pkg" && "${PNPM[@]}" pack --pack-destination "$VENDOR_DIR" 2>/dev/null | tail -1)
  echo "  $tgz"
done
echo "$EXCALIDRAW_COMMIT" > "$STAMP_FILE"

if [ "${1:-}" = "--pack-only" ]; then
  echo "Done. Tarballs available in vendor/."
  exit 0
fi

echo "Installing from vendor/..."
(cd "$VENDOR_DIR/.." && npm install \
  ./vendor/excalidraw-common-*.tgz \
  ./vendor/excalidraw-math-*.tgz \
  ./vendor/excalidraw-sloppy-*.tgz \
  ./vendor/excalidraw-laser-pointer-*.tgz \
  ./vendor/excalidraw-element-*.tgz \
  ./vendor/excalidraw-history-*.tgz \
  ./vendor/excalidraw-fractional-indexing-*.tgz \
  ./vendor/excalidraw-utils-*.tgz \
  ./vendor/excalidraw-excalidraw-*.tgz)

echo "Done. @excalidraw packages installed from source."
