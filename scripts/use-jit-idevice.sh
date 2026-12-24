#!/usr/bin/env bash
# Built-in JIT needs idevice's cryptex calls (iOS 26.4+), which the v0.1.57 build
# IDeviceKit pins doesn't have. This swaps the iPhone slice for the newer build that
# StikJIT ships (same library by jkcoxson, MIT), pinned by commit and checksum.
# The simulator and Catalyst slices stay as they were; JIT isn't built for those.
set -euo pipefail

cd "$(dirname "$0")/../IDeviceKitten"

BASE_URL="https://github.com/jkcoxson/idevice/releases/download/v0.1.57/IDevice.xcframework.zip"
BASE_SHA="40cd5c769b60d1879a96c9caa27666037f9d5321844addec40ae99727b142d10"
NEW="https://raw.githubusercontent.com/StikDebug/StikJIT/a9ccad90c7a8cb547f77ff338890e6633a65ac43/idevice"
LIB_SHA="4db23fe1d342927b9480bb9a8577f219994365621dc28aa0018e23ea1990ecc8"
HEADER_SHA="696286794e8cf1c18a91d4dab5046cef4d9bae352f5e7a1ad33fbc0ba30d7ab4"

fetch() { # url destination sha256
	curl -fsSL --retry 5 --retry-all-errors --retry-delay 3 --connect-timeout 10 "$1" -o "$2"
	echo "$3  $2" | shasum -a 256 -c - >/dev/null || { echo "Checksum mismatch for $1" >&2; exit 1; }
}

if [ ! -f IDevice.xcframework/.quill-jit ]; then
	tmp="$(mktemp -d)"
	trap 'rm -rf "$tmp"' EXIT
	fetch "$BASE_URL" "$tmp/base.zip" "$BASE_SHA"
	rm -rf IDevice.xcframework
	unzip -q "$tmp/base.zip" -x '__MACOSX/*'
	fetch "$NEW/libidevice_ffi.a" IDevice.xcframework/ios-arm64/libidevice_ffi.a "$LIB_SHA"
	fetch "$NEW/idevice.h" IDevice.xcframework/ios-arm64/Headers/idevice.h "$HEADER_SHA"
	touch IDevice.xcframework/.quill-jit
fi

python3 - <<'PY'
import re
from pathlib import Path
p = Path("Package.swift")
s = p.read_text()
s, n = re.subn(r'url: "https://github\.com/jkcoxson/idevice/[^"]*",\s*checksum: "[0-9a-f]+"', 'path: "IDevice.xcframework"', s)
if n == 0 and 'path: "IDevice.xcframework"' not in s:
    raise SystemExit("IDeviceKit's Package.swift changed; update scripts/use-jit-idevice.sh")
p.write_text(s)
PY

echo "idevice for JIT is in place."
