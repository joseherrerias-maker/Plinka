import Foundation

// Compile the same fixture driver against the shipping 1.1 and current models.
@main
struct LegacyUpgradeCheck {
    @MainActor static func main() throws {
        let output = URL(fileURLWithPath: CommandLine.arguments[2])
        let suite = "pluki-upgrade-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        if CommandLine.arguments[1] == "seed" {
            let store = SongStore(defaults: defaults)
            store.song = Song(title: "Legacy short", tempo: 87, loop: true, notes: [
                MusicNote(step: 0, row: 4, instrument: .piano),
                MusicNote(step: 2, row: 7, instrument: .cow),
                MusicNote(step: 2, row: 3, instrument: .boing)])
            precondition(store.saveSong(named: store.song.title))
            store.song.tempo = 94
            precondition(store.newSong()) // The unsaved changes become a Recovered draft.
            store.song = Song(title: "Legacy 500 beats", tempo: 156, loop: true, notes: [
                MusicNote(step: 0, row: 0, instrument: .flute),
                MusicNote(step: 998, row: 7, instrument: .kitten),
                MusicNote(step: 999, row: 8, instrument: .laser)], sheetSteps: 1000)
            precondition(store.saveSong(named: store.song.title))
            store.song.tempo = 135 // Unfinished edits to the active saved song.
            let bytes = try PropertyListSerialization.data(fromPropertyList: defaults.persistentDomain(forName: suite)!,
                                                           format: .binary, options: 0)
            try bytes.write(to: output, options: .atomic)
        } else {
            let source = try Data(contentsOf: output)
            let domain = try PropertyListSerialization.propertyList(from: source, format: nil) as! [String: Any]
            defaults.setPersistentDomain(domain, forName: suite)
            let store = SongStore(defaults: defaults)
            precondition(store.libraryError == nil && store.hasMeaningfulDraft && store.hasUnsavedChanges)
            precondition(store.song.tempo == 135 && store.song.notes.last?.step == 999)
            precondition(store.savedSongs.count == 3 && store.savedSongs.filter { $0.isRecovery == true }.count == 1)
            precondition(store.savedSongs.first { $0.isRecovery == true }?.song.tempo == 94)
            let expected = try JSONDecoder().decode([SavedSong].self, from: domain["pluki-saved-songs-v1"] as! Data)
            for item in expected {
                let entry = store.savedSongs.first { $0.id == item.id }!
                precondition(entry.song == item.song && entry.savedAt == item.savedAt && entry.isRecovery == item.isRecovery)
            }
            for entry in store.savedSongs { precondition(store.openSong(entry) && store.song == entry.song) }
            print("PASS: production 1.1 model fixture; IDs, dates, library, recovery, unfinished draft, notes, timing and loop.")
        }
    }
}
