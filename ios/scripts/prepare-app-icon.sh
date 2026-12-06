#!/bin/bash
# The checked-in master also supports direct Xcode builds. Regenerate it only
# when intentionally changing the approved icon, using the shared drawing code.
set -euo pipefail
ios="$(cd "$(dirname "$0")/.." && pwd)"
icon="$ios/Plinka/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
if [[ "${1:-}" == "--render" ]]; then
    temporary="$(mktemp -d)"
    trap 'rm -rf "$temporary"' EXIT
    xcrun swiftc -parse-as-library "$ios/Plinka/StudioStyle.swift" "$ios/icon-source/RenderSoftMint.swift" -o "$temporary/render"
    "$temporary/render" "$temporary/master.png"
    cp "$temporary/master.png" "$icon"
fi
python3 - "$icon" <<'PY'
import json, pathlib, struct, sys
p = pathlib.Path(sys.argv[1])
assert json.loads((p.parent / 'Contents.json').read_text())['images'] == [
    dict(filename=p.name, idiom='universal', platform='ios', size='1024x1024')]
with p.open('rb') as f:
    assert f.read(16) == b'\x89PNG\r\n\x1a\n\0\0\0\rIHDR'
    assert struct.unpack('>IIBB', f.read(10)) == (1024, 1024, 8, 2)
print('Soft Mint app icon: opaque 1024 x 1024 RGB master')
PY
