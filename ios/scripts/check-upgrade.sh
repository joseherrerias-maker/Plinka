#!/bin/bash
set -euo pipefail
candidate="$1"
output="$2"
mkdir -p "$output"
bundle=com.joseherrerias.plinka
old="$RUNNER_TEMP/PlukiV1"
git fetch --depth=1 origin e85495f554eb71113504f98dc99120aa3e8dfbd1
git worktree add --detach "$old" FETCH_HEAD
xcrun swiftc -parse-as-library "$old/ios/Plinka/Song.swift" ios/scripts/LegacyUpgradeCheck.swift -o "$RUNNER_TEMP/legacy-model"
"$RUNNER_TEMP/legacy-model" seed "$output/v1.plist"
xcrun swiftc -parse-as-library ios/Plinka/Song.swift ios/scripts/LegacyUpgradeCheck.swift -o "$RUNNER_TEMP/current-model"
"$RUNNER_TEMP/current-model" verify "$output/v1.plist"
bash "$old/ios/scripts/prepare-app-icon.sh"
id=$(xcrun simctl create 'Pluki Upgrade' 'com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro')
trap 'xcrun simctl shutdown "$id" >/dev/null 2>&1 || true; xcrun simctl delete "$id" >/dev/null 2>&1 || true' EXIT
xcrun simctl boot "$id"
xcodebuild -quiet -project "$old/ios/Plinka.xcodeproj" -scheme Plinka -configuration Release -destination "id=$id" -derivedDataPath "$RUNNER_TEMP/OldApp" CODE_SIGNING_ALLOWED=NO build
xcrun simctl bootstatus "$id" -b
xcrun simctl install "$id" "$RUNNER_TEMP/OldApp/Build/Products/Release-iphonesimulator/Plinka.app"
data=$(xcrun simctl get_app_container "$id" "$bundle" data)
xcrun simctl shutdown "$id"
mkdir -p "$data/Library/Preferences"
cp "$output/v1.plist" "$data/Library/Preferences/$bundle.plist"
xcrun simctl boot "$id"
xcrun simctl bootstatus "$id" -b
for version in 33 44; do
    if [[ "$version" == 44 ]]; then xcrun simctl install "$id" "$candidate"; fi
    xcrun simctl launch "$id" "$bundle"
    sleep 5
    xcrun simctl io "$id" screenshot "$output/home-$version.png"
    xcrun simctl terminate "$id" "$bundle"
    data=$(xcrun simctl get_app_container "$id" "$bundle" data)
    cp "$data/Library/Preferences/$bundle.plist" "$output/installed-$version.plist"
done
python3 - "$output" <<'PY'
import pathlib, plistlib, sys
root = pathlib.Path(sys.argv[1])
original = plistlib.loads((root/'v1.plist').read_bytes())
for version in (33, 44):
    state = plistlib.loads((root/f'installed-{version}.plist').read_bytes())
    for key in ('plinka-native-song-v1', 'pluki-saved-songs-v1', 'pluki-active-saved-song'):
        assert state[key] == original[key], (version, key)
print("PASS: installed simulator 1.1 (33) → 2.0 (44), identical saved library, draft and active ID after both launches.")
PY
"$RUNNER_TEMP/current-model" verify "$output/installed-44.plist"
