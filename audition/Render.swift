import SwiftUI

@main struct ShowcaseReview: App {
    var body: some Scene {
        WindowGroup { Color.clear.task { await render() } }
    }
    @MainActor private func render() async {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let out = docs.appendingPathComponent("Results")
        var report = [String]()
        do {
            try fm.createDirectory(at: out, withIntermediateDirectories: true)
            let store = SongStore(defaults: UserDefaults(suiteName: UUID().uuidString)!)
            let audio = PlinkaAudio()
            for file in try fm.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil).filter({$0.pathExtension == "pluki"}).sorted(by: {$0.lastPathComponent < $1.lastPathComponent}) {
                let input = try PlukiSongFile.decode(Data(contentsOf: file))
                guard store.importSong(input), store.saveSong(named: input.title),
                      let record = store.savedSongs.first(where: {$0.song.title == input.title}),
                      store.openSong(record), store.song.notes.count == input.notes.count,
                      zip(store.song.notes, input.notes).allSatisfy({ a,b in
                          a.step == b.step && a.row == b.row && a.instrument == b.instrument && a.sound == b.sound
                      }),
                      try PlukiSongFile.decode(PlukiSongFile.encode(store.song)) == store.song else { throw SongVideoError.failed }
                let song = store.song
                let prefix = file.deletingPathExtension().lastPathComponent
                let duration = try audio.writeExportAudio(song, to: out.appendingPathComponent(prefix + ".caf"))
                report.append([prefix,song.title,String(song.notes.count),song.representativeInstrument?.rawValue ?? "",String(duration)].joined(separator: "\t"))
                if ProcessInfo.processInfo.arguments.contains("--movies") {
                    let url = try await SongVideoRenderer.export(song: song, size: VideoShape.vertical.size) { _ in }
                    try fm.copyItem(at: url, to: out.appendingPathComponent(prefix + ".mp4"))
                    try fm.removeItem(at: url.deletingLastPathComponent())
                }
            }
            guard report.count == 7 else { throw SongVideoError.failed }
            try report.joined(separator: "\n").write(to: out.appendingPathComponent("Verified.tsv"), atomically: true, encoding: .utf8)
        } catch {
            try? String(describing:error).write(to: out.appendingPathComponent("Failed.txt"), atomically:true, encoding:.utf8)
        }
    }
}
