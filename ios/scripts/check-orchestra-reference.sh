#!/bin/bash
# Compare with an isolated, unmodified Build 41 engine and its original recordings.
set -euo pipefail
device="$1"
docs="$2"
ref=7c46268cac5ad0cf121d527a1089df6c6f847267
checkout="$RUNNER_TEMP/orchestra-reference"
git fetch --depth=1 origin "$ref"
git worktree add --detach "$checkout" "$ref"
bash "$checkout/ios/scripts/prepare-app-icon.sh"
cat > "$checkout/ios/Plinka/PlinkaApp.swift" <<'SWIFT'
import SwiftUI
@main struct PlinkaApp: App {
    var body: some Scene {
        WindowGroup {
            Color.clear.task {
                let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                do {
                    let audio = PlinkaAudio()
                    for sound in [Instrument.puppy, .kitten, .chicken, .pig, .cow, .frog] {
                        let song = Song(notes: [MusicNote(step: 0, row: 5, instrument: sound)])
                        _ = try audio.writeExportAudio(song, to: folder.appendingPathComponent("Before-" + sound.rawValue + ".caf"))
                    }
                    let stable = Instrument.musicalInstruments + [.sparkle, .boing, .bubbles, .whistle, .laser]
                    let notes = stable.enumerated().map { MusicNote(step: $0.offset * 2, row: $0.offset % 9, instrument: $0.element) }
                    _ = try audio.writeExportAudio(Song(notes: notes), to: folder.appendingPathComponent("Stable-41.caf"))
                    try "PASS".write(to: folder.appendingPathComponent("baseline.txt"), atomically: true, encoding: .utf8)
                } catch {
                    try? String(describing: error).write(to: folder.appendingPathComponent("baseline.txt"), atomically: true, encoding: .utf8)
                }
            }
        }
    }
}
SWIFT
xcodebuild -quiet -project "$checkout/ios/Plinka.xcodeproj" -scheme Plinka -configuration Debug -destination "id=$device" -derivedDataPath "$RUNNER_TEMP/Orchestra41" CODE_SIGNING_ALLOWED=NO build
xcrun simctl install "$device" "$RUNNER_TEMP/Orchestra41/Build/Products/Debug-iphonesimulator/Plinka.app"
xcrun simctl launch "$device" com.joseherrerias.plinka
baseline_docs="$(xcrun simctl get_app_container "$device" com.joseherrerias.plinka data)/Documents"
for attempt in {1..60}; do [[ -f "$baseline_docs/baseline.txt" ]] && break; sleep 1; done
grep PASS "$baseline_docs/baseline.txt"
cp "$baseline_docs"/{Before-*,Stable-41}.caf "$docs/"
xcrun simctl terminate "$device" com.joseherrerias.plinka
