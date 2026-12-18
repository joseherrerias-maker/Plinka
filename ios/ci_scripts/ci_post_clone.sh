#!/bin/bash
# Generate Pluki's approved app icon before Xcode Cloud builds.
# Codemagic continues to use its existing icon-preparation step.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
bash "$SCRIPT_DIR/../scripts/prepare-app-icon.sh"

# Exercise the packaged arrangements with Pluki's native decoder and song store.
(
    cd "$SCRIPT_DIR/../.."
    checks="$(mktemp -d)"
    trap 'rm -rf "$checks"' EXIT
    export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
    xcrun --sdk macosx swiftc -parse-as-library ios/Plinka/Song.swift ios/scripts/SongStoreChecks.swift -o "$checks/song-checks"
    "$checks/song-checks"
)

# The archive uses a newer Xcode than the GitHub device matrix. Exercise the
# owner’s device profile here if Apple has provisioned its simulator runtime.
if [[ "${CI_BUILD_NUMBER:-}" == 42 || "${CI_BUILD_NUMBER:-}" == 44 ]]; then
    ios_dir="$(cd "$SCRIPT_DIR/.." && pwd)"
    duo_type="$(xcrun simctl list devicetypes -j | python3 -c 'import json,sys; print(next((d["identifier"] for d in json.load(sys.stdin)["devicetypes"] if d["name"]=="iPhone Duo"), ""))')"
    if [[ -z "$duo_type" ]]; then
        echo 'DISCOVERY: no iPhone Duo device type installed'
        exit 0
    fi
    if ! duo_id="$(xcrun simctl create 'Pluki Discovery Duo' "$duo_type")"; then
        echo 'DISCOVERY: no usable iPhone Duo runtime'
        exit 0
    fi
    trap 'xcrun simctl shutdown "$duo_id" >/dev/null 2>&1 || true; xcrun simctl delete "$duo_id" >/dev/null 2>&1 || true' EXIT
    xcrun simctl boot "$duo_id"
    xcodebuild -quiet -project "$ios_dir/Plinka.xcodeproj" -scheme Plinka -configuration Debug -destination "id=$duo_id" -derivedDataPath "$TMPDIR/DiscoveryDuo" CODE_SIGNING_ALLOWED=NO build
    xcrun simctl bootstatus "$duo_id" -b
    xcrun simctl install "$duo_id" "$TMPDIR/DiscoveryDuo/Build/Products/Debug-iphonesimulator/Plinka.app"
    command -v xcodegen >/dev/null || HOMEBREW_NO_AUTO_UPDATE=1 brew install xcodegen
    xcodegen generate --spec "$ios_dir/VisualDriver/project.yml"
    xcodebuild -quiet test -project "$ios_dir/VisualDriver/VisualDriver.xcodeproj" -scheme VisualDriver -destination "id=$duo_id" -parallel-testing-enabled NO -only-testing:VisualDriver/InstrumentTrayTests/testOrchestra CODE_SIGNING_ALLOWED=NO
    echo 'DISCOVERY: iPhone Duo portrait and landscape Orchestra tests passed'
fi
