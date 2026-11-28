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

# JavaScriptCore (iOS < 16.4) does not support lookbehind assertions, which makes
# kw's `objStr2JSON` throw "invalid group specifier name". Rewrite it with
# lookahead + capture-group replacements that produce identical output.
python3 - "$DST/src/utils/musicSdk/kw/util.js" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
source = path.read_text()
old = """export const objStr2JSON = str => {
  return JSON.parse(str.replace(/('(?=(,\\s*')))|('(?=:))|((?<=([:,]\\s*))')|((?<={)')|('(?=}))/g, '"'))
}"""
new = """export const objStr2JSON = str => {
  // JavaScriptCore (iOS < 16.4) does not support lookbehind assertions, so the
  // original single-regex version fails with "invalid group specifier name".
  return JSON.parse(
    str
      .replace(/('(?=(,\\s*')))|('(?=:))|('(?=}))/g, '"')
      .replace(/([:,]\\s*)'|(\\{)'/g, (match, prefix, brace) => `${prefix || brace || ''}"`),
  )
}"""
if old in source:
    path.write_text(source.replace(old, new, 1))
    print("patched kw objStr2JSON for JavaScriptCore")
elif new not in source:
    raise SystemExit("kw objStr2JSON patch target not found")
PY

# Upstream bug: eapi uses AES/ECB/NoPadding, but the plaintext is not always a
# multiple of 16 bytes, so encryption fails and the server answers with an
# error code ("filed"). Use ECB/PKCS7 like the reference NeteaseCloudMusicApi.
python3 - "$DST/src/utils/musicSdk/wy/utils/crypto.js" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
source = path.read_text()
old = "AES_MODE.ECB_128_NoPadding, eapiKey, ''"
new = "AES_MODE.ECB_128_PKCS7Padding, eapiKey, ''"
if old in source:
    path.write_text(source.replace(old, new, 1))
    print("patched wy eapi padding")
elif new not in source:
    raise SystemExit("wy eapi padding patch target not found")
PY

python3 - "$DST/src/utils/musicSdk/wy/utils/crypto.js" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
source = path.read_text()
old = "AES_MODE.ECB_128_NoPadding, linuxapiKey, ''"
new = "AES_MODE.ECB_128_PKCS7Padding, linuxapiKey, ''"
if old in source:
    path.write_text(source.replace(old, new, 1))
    print("patched wy linuxapi padding")
elif new not in source:
    raise SystemExit("wy linuxapi padding patch target not found")
PY

python3 - "$DST/src/utils/musicSdk/wy/songList.js" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
source = path.read_text()
source = source.replace("import { weapi, linuxapi } from './utils/crypto'", "import { weapi } from './utils/crypto'")
old = """    const requestObj_listDetail = httpFetch('https://music.163.com/api/linux/forward', {
      method: 'post',
      headers: {
        'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/60.0.3112.90 Safari/537.36',
        Cookie: this.cookie,
      },
      credentials: 'omit',
      cache: 'default',
      form: linuxapi({
        method: 'POST',
        url: 'https://music.163.com/api/v3/playlist/detail',
        params: {
          id,
          n: this.limit_song,
          s: 8,
        },
      }),
    })"""
new = """    const requestObj_listDetail = httpFetch('https://music.163.com/weapi/v3/playlist/detail', {
      method: 'post',
      headers: {
        'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/60.0.3112.90 Safari/537.36',
        Cookie: this.cookie,
        Referer: 'https://music.163.com/',
      },
      form: weapi({
        id,
        n: this.limit_song,
        s: 8,
      }),
    })"""
if old in source:
    path.write_text(source.replace(old, new, 1))
    print("patched wy playlist detail to weapi")
elif new not in source:
    raise SystemExit("wy playlist detail weapi patch target not found")
PY
