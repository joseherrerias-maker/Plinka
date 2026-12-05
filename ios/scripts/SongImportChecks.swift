import Foundation

@main
struct SongImportChecks {
    @MainActor static func main() throws {
        let suite = "Pluki-Import-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let fixture = try Data(contentsOf: URL(fileURLWithPath: "ios/marketing/First-Little-Groove.pluki"))
        let valid = try PlukiSongFile.decode(fixture)
        precondition(valid.notes.count == 16)
        // Export files must round-trip with the original version-1 importer.
        let exported = try PlukiSongFile.encode(valid)
        let roundTrip = try PlukiSongFile.decode(exported)
        precondition(roundTrip == valid)
        let json = try JSONSerialization.jsonObject(with: exported) as! [String: Any]
        precondition(json["format"] as? String == "pluki-song")
        precondition(json["version"] as? Int == 1)
        // Existing songs may rely on an automatic, unstored sheet size.
        var automatic = valid
        automatic.sheetSteps = nil
        let automaticBackup = try PlukiSongFile.decode(PlukiSongFile.encode(automatic))
        precondition(automatic.sheetSteps == nil) // Must not mutate the open song.
        precondition(automaticBackup.sheetSteps == automatic.stepCount)
        precondition(automaticBackup.notes == automatic.notes)
        precondition(automaticBackup.tempo == automatic.tempo)
        do {
            _ = try PlukiSongFile.encode(Song())
            preconditionFailure("Empty songs must not be exported.")
        } catch PlukiSongFile.ImportError.invalid(_) { /* expected */ }
        func rejected(_ song: Song) {
            do { _ = try PlukiSongFile.validated(song); preconditionFailure("Invalid song accepted") }
            catch {}
        }
        var bad = valid; bad.tempo = .nan; rejected(bad)
        bad = valid; bad.tempo = 200; rejected(bad)
        bad = valid; bad.sheetSteps = 1001; rejected(bad)
        bad = valid; bad.sheetSteps = nil; rejected(bad)
        bad = valid; bad.title = "\n"; rejected(bad)
        bad = valid; bad.notes[0].row = 9; rejected(bad)
        bad = valid; bad.notes[0].step = -1; rejected(bad)
        bad = valid; bad.notes[0].step = 32; rejected(bad)
        bad = valid; bad.notes.append(bad.notes[0]); rejected(bad)
        bad = valid; bad.notes[1].id = bad.notes[0].id; rejected(bad)
        bad = valid; bad.notes = []; rejected(bad)
        for bytes in [Data("{}".utf8), Data(repeating: 32, count: PlukiSongFile.maximumBytes + 1),
                      Data(String(decoding: fixture, as: UTF8.self).replacingOccurrences(of: "\"version\": 1", with: "\"version\": 3").utf8),
                      Data(String(decoding: fixture, as: UTF8.self).replacingOccurrences(of: "\"piano\"", with: "\"unknown\"").utf8)] {
            do { _ = try PlukiSongFile.decode(bytes); preconditionFailure("Bad file accepted") } catch {}
        }
        let store = SongStore(defaults: defaults)
        let shaped = NoteSound(octave: .down, fine: .up, length: .long)
        precondition(shaped.semitones == -11 && SoundLength.short.gate(at: 120) == 0.25)
        store.choose(.violin)
        let first = store.tap(step: 0, row: 2)!
        store.editSound(id: first.id, settings: shaped)
        store.undo()
        precondition(store.song.notes == [first])
        store.redo()
        store.useForPlacement(shaped, instrument: .violin)
        precondition(store.tap(step: 2, row: 2)?.settings == shaped)
        store.choose(.harp)
        precondition(store.tap(step: 4, row: 2)?.sound == nil)
        let expressive = try PlukiSongFile.decode(PlukiSongFile.encode(store.song))
        precondition(expressive.notes == store.song.notes)
        precondition(store.importSong(expressive))
        precondition(store.song.notes[0].settings == shaped && store.placementSounds.isEmpty)
        let restoredSound = SongStore(defaults: defaults)
        precondition(restoredSound.song.notes == store.song.notes)
        store.editSound(id: store.song.notes[0].id, settings: NoteSound())
        precondition(store.song.notes[0].sound == nil)
        precondition(store.song.notes[1].settings == shaped)
        let moved = store.song.notes[1]
        store.move(id: moved.id, horizontal: 1, vertical: -1)
        precondition(store.song.notes[1].id == moved.id && store.song.notes[1].settings == shaped)
        precondition(store.song.notes[1].step == moved.step + 1 && store.song.notes[1].row == moved.row - 1)
        store.undo()
        precondition(store.song.notes[1] == moved)
        store.redo()
        let editedNotes = store.song.notes
        precondition(store.saveSong(named: "Expressive stickers"))
        let reopened = SongStore(defaults: defaults)
        let saved = reopened.savedSongs.first { $0.song.title == "Expressive stickers" }!
        precondition(reopened.openSong(saved) && reopened.song.notes == editedNotes)
        for sound in Instrument.animals + [.robot, .clap, .pop] {
            let options = sound.canShapeSound ? sound.soundLengths : [.normal]
            for length in options {
                let settings = NoteSound(length: length)
                let note = MusicNote(step: 0, row: 5, instrument: sound,
                                     sound: length == .normal ? nil : settings)
                let testSong = Song(notes: [note], sheetSteps: 32)
                let copy = try PlukiSongFile.decode(PlukiSongFile.encode(testSong))
                precondition(copy == testSong)
            }
        }
        for sound in Instrument.animals + [.clap, .pop] {
            let note = MusicNote(step: 0, row: 5, instrument: sound, sound: NoteSound(octave: .up))
            rejected(Song(notes: [note], sheetSteps: 32))
        }
        // Isolate the legacy import and recovery fixtures from the expressive project.
        defaults.removePersistentDomain(forName: suite)
        let legacyStore = SongStore(defaults: defaults)
        legacyStore.song = valid
        precondition(legacyStore.saveSong(named: valid.title))
        let original = legacyStore.savedSongs[0]
        legacyStore.song.tempo = 120
        let unsaved = legacyStore.song
        precondition(legacyStore.importSong(valid))
        precondition(legacyStore.savedSongs.count == 3)
        precondition(legacyStore.savedSongs.contains { $0.id == original.id && $0.song == original.song })
        precondition(legacyStore.savedSongs.contains { $0.song == unsaved })
        precondition(legacyStore.song.notes.map(\.id) != valid.notes.map(\.id))
        precondition(!legacyStore.hasUnsavedChanges && !legacyStore.canUndo && !legacyStore.canRedo)
        let restored = SongStore(defaults: defaults)
        precondition(restored.savedSongs.count == 3 && restored.song == legacyStore.song)
        precondition(restored.importSong(valid))
        precondition(restored.savedSongs.count == 4) // Clean current song needs no duplicate backup.
        let before = restored.song
        let count = restored.savedSongs.count
        precondition(!restored.importSong(bad))
        precondition(restored.song == before && restored.savedSongs.count == count)
        defaults.set(Data("broken".utf8), forKey: "pluki-saved-songs-v1")
        let broken = SongStore(defaults: defaults)
        precondition(!broken.importSong(valid))
        precondition(defaults.data(forKey: "pluki-saved-songs-v1") == Data("broken".utf8))
        print("PASS: import format, bounds, duplicates, draft preservation, saved-copy independence, reload and corrupt-library protection")
    }
}
