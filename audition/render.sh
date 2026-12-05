#!/bin/bash
set -euo pipefail
device=$(xcrun simctl create 'Pluki Showcase' 'com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro')
xcrun simctl boot "$device"
bash ios/scripts/prepare-app-icon.sh
sed -i.bak "s/^@main$//" ios/Plinka/PlinkaApp.swift
cat audition/Render.swift >> ios/Plinka/VideoExport.swift
xcodebuild -quiet -project ios/Plinka.xcodeproj -scheme Plinka -configuration Debug -destination "id=$device" -derivedDataPath "$RUNNER_TEMP/Review" CODE_SIGNING_ALLOWED=NO build
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$RUNNER_TEMP/Review/Build/Products/Debug-iphonesimulator/Plinka.app"
dir=$(xcrun simctl get_app_container "$device" com.joseherrerias.plinka data)/Documents
mkdir -p "$dir"
set --
input=Originals
if [[ -f audition/Arrangements.zip ]]; then input=Arrangements; set -- --movies; fi
unzip -oq "audition/$input.zip" '*.pluki' -d "$dir"
xcrun simctl launch "$device" com.joseherrerias.plinka "$@"
for ((i=0;i<600;i++)); do
    if [[ -f "$dir/Results/Failed.txt" ]]; then cat "$dir/Results/Failed.txt"; exit 1; fi
    if [[ -f "$dir/Results/Verified.tsv" ]]; then
        cat "$dir/Results/Verified.tsv"
        cp -R "$dir/Results" "$RUNNER_TEMP/Showcase"
        exit 0
    fi
    sleep 2
done
exit 1
