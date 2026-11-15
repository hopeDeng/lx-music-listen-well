#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SRC="$ROOT/../lx-music-mobile"
DST="$ROOT/Vendor/music-sdk"

if [ ! -d "$SRC/src/utils/musicSdk" ]; then
  echo "musicSdk source not found: $SRC/src/utils/musicSdk" >&2
  exit 1
fi

COMMIT="$(git -C "$SRC" rev-parse --short HEAD)"

mkdir -p "$DST/src/utils" "$DST/src/store/setting" "$DST/shims"
rm -rf "$DST/src/utils/musicSdk"
cp -R "$SRC/src/utils/musicSdk" "$DST/src/utils/musicSdk"
rm -rf "$DST/src/utils/musicSdk/bd"

printf '%s\n' "$COMMIT" > "$DST/android-commit.txt"
echo "synced musicSdk @ $COMMIT"
