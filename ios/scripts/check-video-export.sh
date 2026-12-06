#!/bin/bash
# A small media-render check using the already compiled app, not UI automation.
set -euo pipefail
app_path="$1"
video_device=$(xcrun simctl create 'Pluki Video Check' 'com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro')
trap 'xcrun simctl shutdown "$video_device" >/dev/null 2>&1 || true; xcrun simctl delete "$video_device" >/dev/null 2>&1 || true' EXIT
xcrun simctl boot "$video_device"
xcrun simctl bootstatus "$video_device" -b
if [[ "${PLUKI_ORCHESTRA_CHECK:-0}" == 1 ]]; then
    mkdir -p "$RUNNER_TEMP/OrchestraBefore"
    bash ios/scripts/check-orchestra-reference.sh "$video_device" "$RUNNER_TEMP/OrchestraBefore"
fi
xcrun simctl install "$video_device" "$app_path"
args=(--check-video-export)
if [[ "${PLUKI_INDICATOR_CHECK:-0}" == 1 ]]; then args+=(--indicator-media); fi
if [[ "${PLUKI_EXTENDED_CHECK:-0}" == 1 ]]; then args+=(--check-long-export); fi
video_data=$(xcrun simctl get_app_container "$video_device" com.joseherrerias.plinka data)
if [[ "${PLUKI_ORCHESTRA_CHECK:-0}" == 1 ]]; then
    mkdir -p "$video_data/Documents"
    cp ios/marketing/Orchestra/*.pluki "$RUNNER_TEMP/OrchestraBefore/"*.caf "$video_data/Documents/"
    args+=(--orchestra-media)
fi
if [[ "${PLUKI_DISCOVERY_CHECK:-0}" == 1 ]]; then
    mkdir -p "$video_data/Documents"
    cp ios/marketing/Discovery/*.pluki "$video_data/Documents/"
    args+=(--discovery-media)
fi
xcrun simctl launch "$video_device" com.joseherrerias.plinka "${args[@]}"
for attempt in {1..600}; do
    if [ -f "$video_data/Documents/video-check.txt" ]; then
        mkdir -p "$RUNNER_TEMP/PlukiVideoCheck"
        cp "$video_data/Documents/"*.mp4 "$video_data/Documents/"*.png "$video_data/Documents/video-check.txt" "$RUNNER_TEMP/PlukiVideoCheck/" 2>/dev/null || true
        if [[ "${PLUKI_DISCOVERY_CHECK:-0}" == 1 ]]; then
            cp "$video_data/Documents/"{*.caf,*.pluki,discovery-check.txt} "$RUNNER_TEMP/PlukiVideoCheck/"
        fi
        if [[ "${PLUKI_ORCHESTRA_CHECK:-0}" == 1 ]]; then
            mkdir -p "$RUNNER_TEMP/PlukiVideoCheck/Orchestra"
            cp "$video_data/Documents/"{*.caf,*.pluki} "$RUNNER_TEMP/PlukiVideoCheck/Orchestra/"
            for build in 41 42; do
                afconvert -f WAVE -d LEI16 "$video_data/Documents/Stable-$build.caf" "$RUNNER_TEMP/Stable-$build.wav"
            done
            python3 - "$RUNNER_TEMP" <<'PYCOMPARE'
import pathlib, sys, wave
def pcm(build):
    with wave.open(str(pathlib.Path(sys.argv[1]) / f"Stable-{build}.wav")) as f:
        return f.readframes(f.getnframes())
assert pcm(41) == pcm(42), "A previously approved instrument or Fun sound changed"
print("PASS: Build 41 and 42 produce identical 16-bit PCM for the 22 instruments and five existing Fun sounds.")
PYCOMPARE
        fi
        if [[ -d "$video_data/Documents/Showcase" ]]; then
            cp -R "$video_data/Documents/Showcase" "$RUNNER_TEMP/PlukiVideoCheck/"
        fi
        if [[ -f "$video_data/Documents/long-export.txt" ]]; then
            cp "$video_data/Documents/long-export.txt" "$RUNNER_TEMP/PlukiVideoCheck/"
            cat "$video_data/Documents/long-export.txt"
        fi
        cat "$video_data/Documents/video-check.txt"
        grep -q '^PASS:' "$video_data/Documents/video-check.txt"
        if [[ "${PLUKI_EXTENDED_CHECK:-0}" == 1 ]]; then
            xcrun simctl terminate "$video_device" com.joseherrerias.plinka
            xcrun simctl launch "$video_device" com.joseherrerias.plinka --check-playback-clock
            for attempt in {1..90}; do
                [[ -f "$video_data/Documents/clock-check.txt" ]] && break
                sleep 2
            done
            cp "$video_data/Documents/clock-check.txt" "$RUNNER_TEMP/PlukiVideoCheck/"
            grep '^PASS:' "$video_data/Documents/clock-check.txt"
        fi
        exit 0
    fi
    sleep 2
done
printf 'Video export check timed out\n' >&2
exit 1
