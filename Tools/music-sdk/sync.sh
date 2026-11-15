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

# Upstream bug: secretKey from `String(Math.random()).substring(2, 18)` can be
# shorter than 16 chars, producing an invalid AES key and intermittent
# "aes encrypt failed" from wy weapi requests. Pad it to a stable 16 chars.
python3 - "$DST/src/utils/musicSdk/wy/utils/crypto.js" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
source = path.read_text()
old = "const secretKey = String(Math.random()).substring(2, 18)"
new = "const secretKey = String(Math.random()).substring(2, 18).padEnd(16, '0')"
if old in source:
    path.write_text(source.replace(old, new, 1))
    print("patched wy secretKey length")
elif new not in source:
    raise SystemExit("wy secretKey patch target not found")
PY
