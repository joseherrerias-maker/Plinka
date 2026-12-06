import Foundation

@main struct StressReview {
    @MainActor static func main() throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SongStore(defaults: defaults)
        let start = Date()
        let sounds = Instrument.musicalInstruments + Instrument.animals + Instrument.fun
        precondition(Set(sounds).count == 36 && sounds.count == 36)
        var song = Song(title: "Dense fixture", tempo: 65, loop: true, sheetSteps: 1000)
        var cells = [MusicNote]()
        for step in 0..<1000 {
            for row in 0..<9 {
                cells.append(MusicNote(step: step, row: row, instrument: sounds[(step * 9 + row) % sounds.count]))
            }
        }
        song.notes = cells
        try PlukiSongFile.validateStructure(song)
        store.song = song
        precondition(store.saveSong(named: song.title))
        precondition(SongStore(defaults: defaults).song == song)
        store.newSong()
        for i in 0..<240 {
            store.choose(sounds[i % sounds.count])
            let note = store.tap(step: i % 24, row: i % 9)!
            store.remove(id: note.id)
        }
        store.choose(.violin)
        let added = store.tap(step: 4, row: 5)!
        for i in 0..<100 {
            let settings = NoteSound(octave: i.isMultiple(of: 2) ? .up : .down, fine: .down, length: .long)
            store.editSound(id: added.id, settings: settings)
            precondition(store.saveSong(named: "Small song " + String(i)))
        }
        let loaded = SongStore(defaults: defaults)
        precondition(loaded.savedSongs.count == 101)
        for item in loaded.savedSongs.prefix(25) {
            precondition(loaded.openSong(item) && loaded.song == item.song)
        }
        var expressive = Song(title: "All 36", tempo: 160, sheetSteps: 160)
        for (i,sound) in sounds.enumerated() {
            let set = NoteSound(octave: sound.canShapePitch ? .down : .center, fine: .center, length: .short)
            expressive.notes.append(MusicNote(step: i, row: i % 9, instrument: sound, sound: sound.supports(set) ? set : nil))
        }
        let roundTrip = try PlukiSongFile.decode(PlukiSongFile.encode(expressive))
        precondition(loaded.importSong(roundTrip) && loaded.song == expressive)
        print("PASS: 9,000 legal cells, 1,000 steps, all 36 sounds, 240 placement/deletion pairs, 100 expressive edits and saves, 101-entry library, 25 opens, full all-sound project round-trip. Elapsed",Date().timeIntervalSince(start),"s.")
    }
}
