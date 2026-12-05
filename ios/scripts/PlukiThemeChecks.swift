import Foundation

@main
struct PlukiThemeChecks {
    @MainActor static func main() {
        let sounds = Instrument.musicalInstruments
        precondition(sounds.count == 22 && Set(sounds).count == 22)
        let inventory = sounds + Instrument.animals + Instrument.fun
        precondition(Instrument.animals.count == 6 && Instrument.fun.count == 8 && inventory.count == 36)
        precondition(Set(inventory) == Set(Instrument.allCases) && Set(inventory).count == inventory.count)
        for sound in inventory {
            let notes = [MusicNote(step: 0, row: 3, instrument: .bells),
                         MusicNote(step: 2, row: 4, instrument: sound),
                         MusicNote(step: 4, row: 5, instrument: sound)]
            let saved = try! JSONEncoder().encode(Song(notes: notes))
            precondition((try! JSONDecoder().decode(Song.self, from: saved)).representativeInstrument == sound)
        }
        let suite = "PlukiTrayChecks-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SongStore(defaults: defaults)
        for (index, sound) in inventory.enumerated() {
            store.choose(sound)
            precondition(store.tap(step: index, row: index % 9)?.instrument == sound)
        }
        precondition(store.saveSong(named: "All 36"))
        precondition(SongStore(defaults: defaults).savedSongs.first?.song.notes == store.song.notes)
        let sample = SampleSong.plukiTheme
        let song = sample.song
        precondition(sample.id == "pluki-theme" && song.title == "Pluki Theme")
        precondition(song.tempo == 132 && song.sheetSteps == 48)
        precondition((10...12).contains(Double(song.sheetSteps ?? 0) * 30 / song.tempo))
        precondition(song.notes.count == 42)
        let melody = song.notes.filter { $0.instrument == .piano }
        let rhythm = song.notes.filter { $0.instrument != .piano }
        precondition(melody.count == 30 && rhythm.count == 12)
        precondition(melody.sorted { $0.step < $1.step }.last?.row == 3) // C5 resolution
        let onsets = melody.map(\.step).sorted()
        precondition(onsets.first == 0 && onsets.last == 46)
        precondition(zip(onsets, onsets.dropFirst()).allSatisfy { previous, next in
            next - previous <= 2
        })
        precondition(song.notes.allSatisfy { [.piano, .cello, .harp, .ukulele].contains($0.instrument) })
        precondition(song.notes.allSatisfy { (0..<song.stepCount).contains($0.step) && (0..<9).contains($0.row) })
        precondition(Set(song.notes.map { "\($0.step):\($0.row)" }).count == song.notes.count)
        precondition(SampleSong.all.contains { $0.id == "pluki-theme" })
        print("Pluki Theme: upbeat C-major cadence, 132 BPM, no long gaps, 48-step seamless loop.")
    }
}
