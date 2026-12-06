#!/bin/bash
# Ordinary builds use the checked-in masters. Only intentional artwork edits
# require Inkscape, via --render. iOS applies the mask and the user's tint.
set -euo pipefail
ios="$(cd "$(dirname "$0")/.." && pwd)"
catalog="$ios/Plinka/Assets.xcassets/AppIcon.appiconset"
if [[ "${1:-}" == "--render" ]]; then
    work="$(mktemp -d)"
    trap 'rm -rf "$work"' EXIT
    python3 - "$ios/icon-source/Pluki-Note.svg" "$work" "$catalog" <<'PY'
import pathlib, subprocess, sys, xml.etree.ElementTree as ET
master, temporary, catalog = map(pathlib.Path, sys.argv[1:])
doc = ET.parse(master)
layers = {g.get('id'): g for g in doc.getroot().findall('{http://www.w3.org/2000/svg}g')}
for active, filename in [('standard', 'AppIcon-1024.png'), ('dark', 'AppIcon-Dark.png'), ('tinted', 'AppIcon-Tinted.png')]:
    for name, group in layers.items():
        group.set('style', 'display:inline' if name == active else 'display:none')
    source = temporary / (active + '.svg')
    doc.write(source, encoding='utf-8', xml_declaration=True)
    subprocess.run(['inkscape', str(source), '--export-png-color-mode=RGB_8',
                    '--export-filename=' + str(catalog / filename)], check=True)
PY
fi
python3 - "$catalog" <<'PY'
import json, pathlib, struct, sys
catalog = pathlib.Path(sys.argv[1])
images = json.loads((catalog / 'Contents.json').read_text())['images']
expected = {(): 'AppIcon-1024.png', (('luminosity', 'dark'),): 'AppIcon-Dark.png',
            (('luminosity', 'tinted'),): 'AppIcon-Tinted.png'}
assert len(images) == len(expected)
for image in images:
    appearance = tuple((a['appearance'], a['value']) for a in image.get('appearances', []))
    assert image['filename'] == expected.pop(appearance)
    assert (image['idiom'], image['platform'], image['size']) == ('universal', 'ios', '1024x1024')
    with (catalog / image['filename']).open('rb') as f:
        assert f.read(16) == b'\x89PNG\r\n\x1a\n\0\0\0\rIHDR'
        assert struct.unpack('>IIBB', f.read(10)) == (1024, 1024, 8, 2)
print('Pluki abstract note: three opaque 1024 x 1024 RGB masters')
PY
