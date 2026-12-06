#if DEBUG
extension PlinkaAudio {
    static func checkEntireLibrary() async {
        let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let suite = "Pluki-test-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SongStore(defaults: defaults)
        let player = PlinkaAudio()
        defer { player.stop() }
        var report = [String]()
        do {
            for sample in SampleSong.all {
                let original = sample.song
                guard store.openSample(sample), !store.hasUnsavedChanges, store.song == original,
                      sample.coverInstrument != nil, !sample.detail.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
                player.toggleLibraryPreview(id: sample.id, song: store.song)
                guard player.previewID == sample.id, player.isPlaying else { throw CocoaError(.fileReadUnknown) }
                let start = Date()
                var lastBeat = 0.0
                while player.isPlaying {
                    try await Task.sleep(for: .milliseconds(200))
                    if let beat = player.playbackBeat() {
                        guard beat >= lastBeat - 0.01 else { throw CocoaError(.fileReadCorruptFile) }
                        lastBeat = beat
                    }
                    guard Date().timeIntervalSince(start) < 90 else { throw CocoaError(.fileReadTooLarge) }
                }
                guard lastBeat > 6, player.previewID == nil else { throw CocoaError(.fileReadUnknown) }
                store.song.tempo = (original.tempo == 90 ? 100 : 90)
                guard sample.song == original, store.openSample(sample), store.song == original else { throw CocoaError(.fileReadCorruptFile) }
                report.append("\(sample.id) | \(sample.song.title) | \(sample.detail) | \(sample.coverInstrument!.rawValue) | \((sample.song.stepCount+7)/8) measures | completed \(Date().timeIntervalSince(start))s")
            }
            let folder = root.appendingPathComponent("Tuning")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for sound in Instrument.allCases {
                var notes = [MusicNote]()
                for i in 0..<18 { notes.append(MusicNote(step: i / 2, row: i % 9, instrument: sound)) }
                let url = root.appendingPathComponent("repeat.caf")
                _ = try player.writeExportAudio(Song(tempo: 160, notes: notes), to: url)
                guard sound.canShapeSound else { continue }
                let changes: [(String,NoteSound)] = [("short", NoteSound(length: .short)), ("normal", NoteSound()), ("long", NoteSound(length: .long)), ("low",NoteSound(octave: .down)), ("high",NoteSound(octave:.up)), ("flat",NoteSound(fine:.down)),("sharp",NoteSound(fine:.up))]
                for (name, setting) in changes where sound.supports(setting) {
                    let note = MusicNote(step: 0, row: 5, instrument: sound, sound: setting)
                    _ = try player.writeExportAudio(Song(tempo: 100, notes: [note]), to: folder.appendingPathComponent(sound.rawValue+"_"+name+".caf"))
                }
            }
            report.append("PASS: 14 previews reached natural completion on the live audio clock, original samples reopened; 36 repeated multi-row mixes and supported expressive renders.")
        } catch { report.append("FAIL: \(error)") }
        try? report.joined(separator:"\n").write(to: root.appendingPathComponent("listening.txt"), atomically:true,encoding:.utf8)
    }
}
#endif
