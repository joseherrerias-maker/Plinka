#!/bin/bash
set -euo pipefail
app="$1"
shard="$2"
output="$3"
mkdir -p "$output"
bundle=com.joseherrerias.plinka
id=$(xcrun simctl create 'Pluki Sample Exports' 'com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro')
trap 'xcrun simctl shutdown "$id" >/dev/null 2>&1 || true; xcrun simctl delete "$id" >/dev/null 2>&1 || true' EXIT
xcrun simctl boot "$id"
xcrun simctl bootstatus "$id" -b
xcrun simctl install "$id" "$app"
data=$(xcrun simctl get_app_container "$id" "$bundle" data)
pid=$(xcrun simctl launch "$id" "$bundle" --release-media "--$shard-samples" | awk '{print $NF}')
for i in {1..540}; do
    [[ -f "$data/Documents/release-media.txt" ]] && break
    ps -p "$pid" -o rss= >> "$output/rss-kib.txt" || { echo 'App terminated'; exit 1; }
    sleep 3
done
cp -R "$data/Documents/." "$output/"
cat "$output/release-media.txt"
grep '^PASS:' "$output/release-media.txt"
