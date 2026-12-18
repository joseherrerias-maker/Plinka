// Capture actual UIKit windows, including SwiftUI, the native staff and the library sheet.
// This file is appended only inside the scratch simulator checkout.
private extension UIView {
    var captureScrollViews: [UIScrollView] {
        let own = (self as? UIScrollView).map { [$0] } ?? []
        return own + subviews.flatMap { $0.captureScrollViews }
    }
}

private extension ComposerView {
    @MainActor func recordDiscover(_ mode: String) async {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let folder = docs.appendingPathComponent("Film")
        @MainActor func finish(_ message: String) {
            try? message.write(to: docs.appendingPathComponent("finished.txt"), atomically: true, encoding: .utf8)
        }
        @MainActor func wait(_ ms: Int) async { try? await Task.sleep(nanoseconds: UInt64(ms) * 1_000_000) }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            await wait(2600)
            guard let scene = UIApplication.shared.connectedScenes.compactMap({$0 as? UIWindowScene}).first,
                  let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first else {
                finish("No active window"); return
            }
            if mode == "tablet" {
                for _ in 0..<90 {
                    if window.bounds.width > window.bounds.height { break }
                    await wait(150)
                }
                await wait(800)
            } else if mode == "wide" {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
                await wait(2100)
                if window.bounds.height > window.bounds.width {
                    scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeLeft))
                    await wait(2000)
                }
            }
            let format = UIGraphicsImageRendererFormat()
            format.scale = mode == "tablet" ? 1.35 : 2
            format.opaque = true
            format.preferredRange = .standard
            let renderer = UIGraphicsImageRenderer(bounds: window.bounds, format: format)
            @MainActor func shot(_ name: String, _ index: Int) throws {
                try autoreleasepool {
                    let jpg = renderer.jpegData(withCompressionQuality: 0.94) { _ in
                        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                    }
                    try jpg.write(to: folder.appendingPathComponent(String(format: "%@-%03d.jpg", name, index)))
                }
            }
            @MainActor func output(_ song: Song, _ name: String) throws {
                if mode == "phone" {
                    _ = try audio.writeExportAudio(song, to: folder.appendingPathComponent(name + ".caf"))
                }
            }
            @MainActor func take(_ name: String, start: Double, count: Int) async throws {
                try output(store.song, name)
                try audio.beginSequence(store.song, time: start)
                await wait(350)
                for i in 0..<count {
                    audio.positionSequence(start + Double(i)/30.0)
                    await wait(39)
                    try shot(name,i)
                }
                audio.stop()
                PreviewClock.position = nil
                await wait(310)
            }
            @MainActor func sample(_ id: String) -> SampleSong { SampleSong.all.first { $0.id == id }! }
            @MainActor func log(_ text: String) {
                try? text.write(to: folder.appendingPathComponent("geometry.txt"), atomically: true, encoding: .utf8)
            }
            let meta = "Window \(window.bounds) Insets \(window.safeAreaInsets)"
            log(meta)
            var libraryInfo = meta
            if mode != "wide" {
            openSample(sample("frog-hop"))
            await wait(860)
            try await take("frog", start: 0, count: 133)
            showSamples = true
            await wait(1250)
            let lists = window.captureScrollViews.filter { $0.contentSize.height > $0.bounds.height + 70 && $0.bounds.width > 180 }
            let list = lists.max { $0.contentSize.height < $1.contentSize.height }
            let scrollLimit = max(0, (list?.contentSize.height ?? 0) - (list?.bounds.height ?? 0))
            let distance = min(scrollLimit, mode == "wide" ? 510 : 425)
            libraryInfo = meta + " list \(String(describing: list?.bounds)) limit \(scrollLimit)"
            log(libraryInfo)
            for i in 0..<105 {
                let t = min(1.0, max(0.0, Double(i - 10)/78.0))
                let y = distance * CGFloat(0.5 - 0.5*cos(t * .pi))
                list?.setContentOffset(CGPoint(x: 0, y: y), animated: false)
                await wait(39)
                try shot("library",i)
            }
            }
            openSample(sample("mary-had-a-little-lamb"))
            await wait(1200)
            if mode != "wide" { try await take("mary", start: 0, count: 146) }
            let tray = window.captureScrollViews.filter {
                $0.contentSize.width > $0.bounds.width + 350 && $0.bounds.height < 210 && $0.bounds.width > 150
            }.max { $0.convert($0.bounds, to: window).midY < $1.convert($1.bounds, to: window).midY }
            log(libraryInfo + " tray \(String(describing: tray?.bounds))")
            for i in 0..<21 {
                let t = max(0.0,min(1.0,Double(i-3)/14.0))
                let advance = CGFloat(0.5 - 0.5*cos(.pi*t)) * (window.bounds.height < 500 ? 130 : 166) * 8
                tray?.setContentOffset(CGPoint(x: advance, y: 0), animated: false)
                await wait(42)
                try shot("tray",i)
            }
            await wait(350)
            try shot("edit",0)
            let accents: [(Instrument,Int,Int)] = [(.puppy,1,2),(.kitten,2,8)]
            for (k,entry) in accents.enumerated() {
                let (animal,step,row) = entry
                store.choose(animal)
                try output(Song(tempo: 105, notes: [MusicNote(step: 0,row: 5,instrument: animal)]), "select-\(k)")
                await wait(250)
                try shot("edit",k*2+1)
                if var n = store.tap(step: step, row: row) {
                    n.step = 0
                    try output(Song(tempo: 105, notes: [n]), "place-\(k)")
                }
                await wait(200)
                try shot("edit",k*2+2)
            }
            try await take("friends", start: 0, count: 142)
            if mode != "wide" {
            tray?.setContentOffset(.zero, animated: false)
            store.choose(.piano)
            openSample(sample("plukis-little-orchestra"))
            await wait(700)
            try await take("orchestra", start: 76 * 30.0/92.0, count: 213)
            }
            finish("PASS: " + meta)
        } catch { finish("Capture error: \(error)") }
    }
}
