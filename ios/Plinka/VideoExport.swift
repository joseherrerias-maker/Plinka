import SwiftUI
import AVKit
import Photos

private enum VideoShape: String, CaseIterable, Identifiable {
    case vertical = "Vertical", landscape = "Landscape"
    var id: String { rawValue }
    var size: CGSize { self == .vertical ? CGSize(width: 720, height: 1280) : CGSize(width: 1280, height: 720) }
}

private enum SongVideoError: LocalizedError {
    case failed, photosDenied
    var errorDescription: String? {
        switch self {
        case .failed: return "The video could not be created. Check that your device has free space and try again."
        case .photosDenied: return "Allow Pluki to add videos to Photos in iPhone or iPad Settings, then try Save to Photos again."
        }
    }
}

struct SongVideoExportView: View {
    let song: Song
    @StateObject private var model = SongVideoExportModel()
    @State private var shape: VideoShape = .vertical
    @State private var showParentGate = false
    @State private var parentApproved = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Text(song.title).font(.title2.bold()).multilineTextAlignment(.center)
                    if let player = model.player {
                        VideoPlayer(player: player)
                            .aspectRatio(model.previewRatio, contentMode: .fit)
                            .frame(maxHeight: 420)
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                        Button(model.saved ? "Saved to Photos" : "Save to Photos", systemImage: model.saved ? "checkmark.circle.fill" : "square.and.arrow.down") {
                            model.player?.pause()
                            parentApproved = false
                            if PHPhotoLibrary.authorizationStatus(for: .addOnly) == .notDetermined {
                                showParentGate = true
                            } else {
                                model.saveToPhotos()
                            }
                        }
                        .buttonStyle(.borderedProminent).tint(PlukiStyle.green)
                        .disabled(model.saving || model.saved)
                        if model.saving { ProgressView("Saving…") }
                        Button("Make another format") { model.clearPreview() }
                            .disabled(model.saving)
                    } else if model.working {
                        ProgressView(value: model.progress)
                        Text(model.progress < 0.85 ? "Creating your music video…" : "Finishing your video…")
                        Text("Keep Pluki open while your video is created.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Button("Cancel", role: .cancel) { model.cancel() }
                    } else {
                        Image(systemName: "music.note.tv.fill")
                            .font(.system(size: 64)).foregroundStyle(PlukiStyle.green).padding()
                        Picker("Video format", selection: $shape) {
                            ForEach(VideoShape.allCases) { value in Text(value.rawValue).tag(value) }
                        }.pickerStyle(.segmented)
                        Text("Your animated music sheet and song, together in an HD video. Plays once from beginning to end.")
                            .multilineTextAlignment(.center).foregroundStyle(.secondary)
                        Button("Create video", systemImage: "video.fill") {
                            model.start(song: song, shape: shape)
                        }.buttonStyle(.borderedProminent).tint(PlukiStyle.green)
                            .disabled(song.notes.isEmpty)
                    }
                    if let message = model.message {
                        Text(message).font(.callout).multilineTextAlignment(.center)
                            .accessibilityLabel(message)
                    }
                }.padding(20).studioSurface(radius: 24).padding(14).frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .background(PlukiStyle.mint.ignoresSafeArea())
            .foregroundStyle(PlukiStyle.ink)
            .navigationTitle("Export video")
            .toolbar { ToolbarItem(placement: .principal) { StudioPageTitle(title: "Export video") } }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.disabled(model.saving)
                }
            }
        }
        .sheet(isPresented: $showParentGate, onDismiss: {
            let maySave = parentApproved && scenePhase == .active
            parentApproved = false
            if maySave { model.saveToPhotos(parentApproved: true) }
        }) {
            PlukiParentGate { parentApproved = true }
        }
        .task {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--visual-tour") || ProcessInfo.processInfo.arguments.contains("--parent-keypad-check") {
                var previewSong = song
                previewSong.notes = Array(song.notes.filter { $0.step < 4 })
                model.start(song: previewSong, shape: .vertical)
                while model.working { try? await Task.sleep(nanoseconds: 100_000_000) }
                if model.player != nil {
                    let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                    try? "ready".write(to: folder.appendingPathComponent("visual-preview-ready.txt"), atomically: true, encoding: .utf8)
                }
            }
            #endif
        }
        .interactiveDismissDisabled(model.saving)
        .onDisappear { model.close() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.player?.pause() }
            if phase == .background {
                parentApproved = false
                showParentGate = false
            }
            if phase == .background && model.working {
                model.cancel()
                model.message = "Export paused when Pluki closed. Tap Create video to try again."
            }
        }
    }
}

@MainActor
private final class SongVideoExportModel: ObservableObject {
    @Published var working = false
    @Published var saving = false
    @Published var saved = false
    @Published var progress = 0.0
    @Published var message: String?
    @Published var player: AVPlayer?
    var previewRatio: CGFloat = 9.0 / 16.0
    private var output: URL?
    private var task: Task<Void, Never>?

    func start(song: Song, shape: VideoShape) {
        guard !working, !saving else { return }
        clearPreview()
        working = true
        progress = 0
        message = nil
        previewRatio = shape.size.width / shape.size.height
        task = Task {
            let idleWasDisabled = UIApplication.shared.isIdleTimerDisabled
            UIApplication.shared.isIdleTimerDisabled = true
            defer {
                UIApplication.shared.isIdleTimerDisabled = idleWasDisabled
                working = false
                task = nil
            }
            do {
                let url = try await SongVideoRenderer.export(song: song, size: shape.size) { self.progress = $0 }
                if Task.isCancelled {
                    try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
                    return
                }
                output = url
                try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
                try AVAudioSession.sharedInstance().setActive(true)
                player = AVPlayer(url: url)
            } catch is CancellationError {
                // Cancellation is intentional; the renderer removes its partial files.
            } catch {
                message = error.localizedDescription
            }
        }
    }

    func cancel() { task?.cancel() }

    func clearPreview() {
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        if let output { try? FileManager.default.removeItem(at: output.deletingLastPathComponent()) }
        output = nil
        saved = false
        message = nil
    }

    func close() { cancel(); clearPreview() }

    func saveToPhotos(parentApproved: Bool = false) {
        guard let output, !saving, !saved else { return }
        player?.pause()
        saving = true
        message = nil
        Task {
            defer { saving = false }
            var permission = PHPhotoLibrary.authorizationStatus(for: .addOnly)
            if permission == .notDetermined {
                guard parentApproved else {
                    message = "Tap Save to Photos again to enable saving with a grown-up."
                    return
                }
                permission = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            }
            if permission == .restricted {
                message = "Photos access is restricted on this device. A grown-up can check Screen Time or device restrictions."
                return
            }
            guard permission == .authorized || permission == .limited else {
                message = SongVideoError.photosDenied.localizedDescription
                return
            }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: output)
                }
                saved = true
                message = "Your music video is now in Photos."
            } catch {
                message = "Could not save to Photos. Check available storage and try again."
            }
        }
    }
}

/// Render frames from song time, not screen capture or a playback timer.
/// Audio and video begin at zero and share the same tempo calculation.
@MainActor
private enum SongVideoRenderer {
    static func export(song: Song, size: CGSize, progress: (Double) -> Void) async throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Pluki-video-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var succeeded = false
        defer { if !succeeded { try? FileManager.default.removeItem(at: folder) } }
        let soundURL = folder.appendingPathComponent("song.caf")
        let silentURL = folder.appendingPathComponent("frames.mp4")
        let resultURL = folder.appendingPathComponent("Pluki-song.mp4")
        try Task.checkCancellation()
        let (duration, intervals) = try PlinkaAudio().writeTimedExportAudio(song, to: soundURL)
        let writer = try AVAssetWriter(outputURL: silentURL, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 5_000_000]
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
            kCVPixelBufferWidthKey as String: Int(size.width),
            kCVPixelBufferHeightKey as String: Int(size.height),
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ])
        guard writer.canAdd(input) else { throw SongVideoError.failed }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? SongVideoError.failed }
        defer { if writer.status == .writing { writer.cancelWriting() } }
        writer.startSession(atSourceTime: .zero)
        let artwork = VideoArtwork(song: song, size: size, intervals: intervals)
        let frameCount = Int(ceil(duration * 30))
        for frame in 0..<frameCount {
            try Task.checkCancellation()
            let deadline = Date().addingTimeInterval(30)
            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing, Date() < deadline else { throw writer.error ?? SongVideoError.failed }
                try await Task.sleep(nanoseconds: 5_000_000)
            }
            try autoreleasepool {
                guard let pool = adaptor.pixelBufferPool else { throw SongVideoError.failed }
                var buffer: CVPixelBuffer?
                guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess,
                      let buffer else { throw SongVideoError.failed }
                CVPixelBufferLockBaseAddress(buffer, [])
                defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
                guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer),
                    width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                    bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue) else { throw SongVideoError.failed }
                context.translateBy(x: 0, y: size.height)
                context.scaleBy(x: 1, y: -1)
                UIGraphicsPushContext(context)
                artwork.draw(time: Double(frame) / 30, context: context)
                UIGraphicsPopContext()
                guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: 30)) else {
                    throw writer.error ?? SongVideoError.failed
                }
            }
            if frame % 3 == 0 {
                progress(Double(frame + 1) / Double(frameCount) * 0.85)
                try await Task.sleep(nanoseconds: 1_000_000)
            }
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(seconds: duration, preferredTimescale: 44_100))
        await writer.finishWriting()
        try Task.checkCancellation()
        guard writer.status == .completed else { throw writer.error ?? SongVideoError.failed }
        progress(0.88)
        let composition = AVMutableComposition()
        let video = AVURLAsset(url: silentURL)
        let sound = AVURLAsset(url: soundURL)
        guard let videoSource = try await video.loadTracks(withMediaType: .video).first,
              let audioSource = try await sound.loadTracks(withMediaType: .audio).first,
              let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let audioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw SongVideoError.failed }
        let range = CMTimeRange(start: .zero, duration: CMTime(seconds: duration, preferredTimescale: 44_100))
        try videoTrack.insertTimeRange(range, of: videoSource, at: .zero)
        try audioTrack.insertTimeRange(range, of: audioSource, at: .zero)
        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else { throw SongVideoError.failed }
        exporter.outputURL = resultURL
        exporter.outputFileType = .mp4
        exporter.shouldOptimizeForNetworkUse = true
        await withTaskCancellationHandler {
            await exporter.export()
        } onCancel: {
            exporter.cancelExport()
        }
        try Task.checkCancellation()
        guard exporter.status == .completed else { throw exporter.error ?? SongVideoError.failed }
        // Validate the final container before allowing Photos to import it.
        let result = AVURLAsset(url: resultURL)
        let finalDuration = try await result.load(.duration).seconds
        let videoTracks = try await result.loadTracks(withMediaType: .video)
        let audioTracks = try await result.loadTracks(withMediaType: .audio)
        guard !videoTracks.isEmpty, !audioTracks.isEmpty, abs(finalDuration - duration) < 0.1 else { throw SongVideoError.failed }
        try? FileManager.default.removeItem(at: silentURL)
        try? FileManager.default.removeItem(at: soundURL)
        progress(1)
        succeeded = true
        return resultURL
    }
}

@MainActor
private struct VideoArtwork {
    let song: Song
    let size: CGSize
    let reducedMotion = UIAccessibility.isReduceMotionEnabled
    let stickers: [Instrument: UIImage]
    let background: UIImage?
    let last: Double
    let notesByStep: [Int: [MusicNote]]
    private let ink = UIColor(red: 0.13, green: 0.22, blue: 0.34, alpha: 1)
    private let blue = UIColor(red: 0.13, green: 0.69, blue: 0.90, alpha: 1)

    let intervals: [UUID: SoundInterval]
    let spacing: [UUID: IndicatorSpacing]

    init(song: Song, size: CGSize, intervals: [UUID: SoundInterval]) {
        self.intervals = intervals
        self.song = song
        self.size = size
        last = Double(song.notes.map(\.step).max() ?? 0)
        notesByStep = Dictionary(grouping: song.notes, by: \.step)
        spacing = notesByStep.values.reduce(into: [:]) {
            $0.merge(IndicatorSpacing.column($1)) { first, _ in first }
        }
        stickers = Dictionary(uniqueKeysWithValues: Instrument.allCases.compactMap { instrument in
            UIImage(named: instrument.rawValue).map { (instrument, $0) }
        })
        background = UIImage(named: "studio-room")
    }

    func draw(time: Double, context: CGContext) {
        let vertical = size.height > size.width
        UIColor(red: 0.70, green: 0.87, blue: 0.89, alpha: 1).setFill()
        context.fill(CGRect(origin: .zero, size: size))
        if let background { drawImage(background, in: CGRect(origin: .zero, size: size), fill: true) }
        UIColor.white.withAlphaComponent(0.30).setFill()
        context.fill(CGRect(origin: .zero, size: size))
        // Keep the sheet dominant while reserving a compact header and two-line footer.
        let paper = CGRect(x: 24, y: vertical ? 170 : 120, width: size.width - 48, height: vertical ? 1010 : 500)
        UIColor(red: 1, green: 0.98, blue: 0.93, alpha: 1).setFill()
        UIBezierPath(roundedRect: paper, cornerRadius: 32).fill()
        let logo = CGRect(x: (size.width - 280) / 2, y: vertical ? 24 : 12, width: 280, height: vertical ? 72 : 60)
        UIColor.white.withAlphaComponent(0.82).setFill()
        UIBezierPath(roundedRect: logo, cornerRadius: 26).fill()
        PlukiCharacter.draw(in: context,
                            rect: CGRect(x: logo.minX + 12, y: logo.minY, width: 66, height: logo.height),
                            beat: time * max(65, min(160, song.tempo)) / 60,
                            blink: time.truncatingRemainder(dividingBy: 4.4) > 4.24,
                            reduced: reducedMotion)
        text("pluki!", rect: CGRect(x: logo.minX + 79, y: logo.midY - 29, width: 180, height: 60), font: 46, centered: false)
        text(song.title, rect: CGRect(x: 50, y: vertical ? 110 : 80, width: size.width - 100, height: 54), font: vertical ? 30 : 25, centered: true)
        text("Made with pluki!", rect: CGRect(x: 24, y: paper.maxY + 12, width: size.width - 48, height: 36), font: 28.75, centered: true)
        text("Available in the App Store", rect: CGRect(x: 24, y: paper.maxY + 51, width: size.width - 48, height: 30), font: 22, centered: true)
        let gutter: CGFloat = vertical ? 85 : 100
        let left = paper.minX + gutter
        let right = paper.maxX - 20
        let top = paper.minY + 95
        let bottom = paper.maxY - 75
        let rowHeight = (bottom - top) / 8
        let cell: CGFloat = vertical ? 140 : 145
        let step = time / (30 / max(65, min(160, song.tempo)))
        let playStep = min(step, last + 0.6)
        let firstX = left + cell * 0.5
        let visible = right - firstX
        let maxOffset = max(0, CGFloat(last) * cell - visible + cell * 0.5)
        let offset = min(maxOffset, max(0, CGFloat(playStep) * cell - visible * 0.33))
        context.saveGState()
        context.clip(to: CGRect(x: left, y: paper.minY + 15, width: right - left, height: paper.height - 30))
        let firstVisible = max(0, Int(floor((left - firstX + offset) / cell)) - 1)
        let endVisible = min(song.stepCount, Int(ceil((right - firstX + offset) / cell)) + 2)
        for beat in firstVisible..<endVisible {
            let x = firstX + CGFloat(beat) * cell - offset
            guard x >= left - cell, x <= right + cell else { continue }
            context.setStrokeColor(ink.withAlphaComponent(0.14).cgColor)
            context.setLineWidth(2)
            context.setLineDash(phase: 0, lengths: [8, 10])
            context.move(to: CGPoint(x: x, y: paper.minY + 65))
            context.addLine(to: CGPoint(x: x, y: paper.maxY - 35)); context.strokePath()
            if beat % 2 == 0 {
                text("\(beat / 2 + 1)", rect: CGRect(x: x - 30, y: paper.minY + 24, width: 60, height: 30), font: 22, centered: true)
            }
        }
        context.setLineDash(phase: 0, lengths: [])
        for row in stride(from: 0, through: 8, by: 2) {
            let y = top + CGFloat(row) * rowHeight
            context.setStrokeColor(ink.withAlphaComponent(0.85).cgColor); context.setLineWidth(2.5)
            context.move(to: CGPoint(x: left, y: y)); context.addLine(to: CGPoint(x: right, y: y)); context.strokePath()
        }
        let playX = firstX + CGFloat(playStep) * cell - offset
        context.setStrokeColor(blue.cgColor); context.setLineWidth(4)
        context.move(to: CGPoint(x: playX, y: paper.minY + 65))
        context.addLine(to: CGPoint(x: playX, y: paper.maxY - 35)); context.strokePath()
        for column in firstVisible..<endVisible {
            for note in notesByStep[column] ?? [] {
                let x = firstX + CGFloat(note.step) * cell - offset
                guard x > left - cell, x < right + cell, let image = stickers[note.instrument] else { continue }
                let age = step - Double(note.step)
                let pulse: CGFloat = !reducedMotion && age >= 0 && age < 1 ? 1 + 0.12 * CGFloat(sin(age * .pi)) : 1
                let length = min(cell * 0.80, rowHeight * 1.60) * pulse
                let rect = CGRect(x: x - length / 2, y: top + CGFloat(note.row) * rowHeight - length / 2, width: length, height: length)
                if age >= 0 && age < 1 {
                    blue.withAlphaComponent(0.18).setFill()
                    UIBezierPath(roundedRect: rect.insetBy(dx: -4, dy: -4), cornerRadius: 18).fill()
                }
                drawImage(image, in: rect)
            }
        }
        // Use the unpulsed artwork bounds, as on the live staff.
        let side = min(cell * 0.80, rowHeight * 1.60)
        for column in firstVisible..<endVisible {
            for note in notesByStep[column] ?? [] where note.settings != NoteSound() {
                let rect = CGRect(x: firstX + CGFloat(column) * cell - offset - side / 2,
                                  y: top + CGFloat(note.row) * rowHeight - side / 2, width: side, height: side)
                SoundMarks.sticker(note.settings, in: rect, row: rowHeight, spacing: spacing[note.id] ?? IndicatorSpacing(),
                                   progress: reducedMotion ? nil : intervals[note.id]?.progress(at: time), context: context)
            }
        }
        context.restoreGState()
        drawImage(ClefArtwork.image, in: CGRect(x: paper.minX + 10, y: top + rowHeight * 1.4, width: gutter - 17, height: rowHeight * 5.4))
    }

    private func text(_ value: String, rect: CGRect, font: CGFloat, centered: Bool) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = centered ? .center : .left
        paragraph.lineBreakMode = .byTruncatingTail
        let base = UIFont.systemFont(ofSize: font, weight: .bold)
        let rounded = UIFont(descriptor: base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor, size: font)
        (value as NSString).draw(in: rect, withAttributes: [.font: rounded, .foregroundColor: ink, .paragraphStyle: paragraph])
    }

    private func drawImage(_ image: UIImage, in rect: CGRect, fill: Bool = false) {
        guard image.size.width > 0, image.size.height > 0 else { return }
        let x = rect.width / image.size.width, y = rect.height / image.size.height
        let scale = fill ? max(x, y) : min(x, y)
        let width = image.size.width * scale, height = image.size.height * scale
        image.draw(in: CGRect(x: rect.midX - width / 2, y: rect.midY - height / 2, width: width, height: height))
    }
}

#if DEBUG
/// Opt-in media smoke check; never runs in a distributed build or normal launch.
@MainActor
enum VideoExportSmokeCheck {
    private static func exportDiscovery(in documents: URL) async throws {
        let audio = PlinkaAudio()
        for name in ["Musical-Adventure", "Little-Orchestra", "Pluki-Rocks"] {
            let file = documents.appendingPathComponent(name + ".pluki")
            let song = try PlukiSongFile.decode(Data(contentsOf: file))
            let movie = try await SongVideoRenderer.export(song: song, size: VideoShape.vertical.size) { _ in }
            defer { try? FileManager.default.removeItem(at: movie.deletingLastPathComponent()) }
            try FileManager.default.copyItem(at: movie, to: documents.appendingPathComponent(name + ".mp4"))
        }
        for (name, settings) in [
            ("Octave", SoundStep.allCases.map { NoteSound(octave: $0) }),
            ("Fine-tune", SoundStep.allCases.map { NoteSound(fine: $0) }),
            ("Duration", SoundLength.allCases.map { NoteSound(length: $0) })
        ] {
            let notes = settings.enumerated().map {
                MusicNote(step: $0.offset * 8, row: 5, instrument: .violin, sound: $0.element)
            }
            _ = try audio.writeExportAudio(Song(tempo: 100, notes: notes),
                to: documents.appendingPathComponent(name + ".caf"))
        }
        let start = Date()
        let pitched = Instrument.musicalInstruments.filter { $0.canShapeSound }
        for instrument in pitched {
            var notes = [MusicNote]()
            for octave in SoundStep.allCases {
                for fine in SoundStep.allCases {
                    for row in 0..<9 {
                        let sound = NoteSound(octave: octave, fine: fine, length: SoundLength.allCases[row % 3])
                        notes.append(MusicNote(step: notes.count, row: row, instrument: instrument, sound: sound))
                    }
                }
            }
            let seconds = try audio.writeExportAudio(Song(tempo: 160, notes: notes),
                                                     to: documents.appendingPathComponent("stress.caf"))
            guard seconds.isFinite && seconds >= 15 else { throw SongVideoError.failed }
        }
        try FileManager.default.removeItem(at: documents.appendingPathComponent("stress.caf"))
        let report = "Rendered 81 row/octave/fine combinations per pitched instrument, across all three lengths. " +
            "Total renderer wall time for \(pitched.count) phrases: \(Date().timeIntervalSince(start)) seconds."
        try report.write(to: documents.appendingPathComponent("discovery-check.txt"), atomically: true, encoding: .utf8)
    }

    private static func exportOrchestra(in documents: URL) async throws {
        let audio = PlinkaAudio()
        let stable = Instrument.musicalInstruments + [.sparkle, .boing, .bubbles, .whistle, .laser]
        let notes = stable.enumerated().map { MusicNote(step: $0.offset * 2, row: $0.offset % 9, instrument: $0.element) }
        func save(_ song: Song, _ name: String) throws {
            _ = try audio.writeExportAudio(song, to: documents.appendingPathComponent(name + ".caf"))
        }
        try save(Song(notes: notes), "Stable-42")
        for instrument in Instrument.animals + [.clap, .pop, .robot] {
            let lengths = instrument.canShapeSound ? instrument.soundLengths : [.normal]
            for length in lengths {
                let note = MusicNote(step: 0, row: 5, instrument: instrument, sound: NoteSound(length: length))
                try save(Song(notes: [note]), instrument.rawValue + "-" + length.rawValue)
            }
        }
        let settings = [NoteSound(octave: .down), NoteSound(), NoteSound(octave: .up),
                        NoteSound(fine: .down), NoteSound(), NoteSound(fine: .up)]
        try save(Song(tempo: 110, notes: settings.enumerated().map {
            MusicNote(step: $0.offset * 3, row: 5, instrument: .robot, sound: $0.element)
        }), "Robot-pitches")
        let suite = "OrchestraMedia-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SongStore(defaults: defaults)
        for name in ["Chicken-Groove", "Plukis-Animal-Orchestra", "Robot-Party"] {
            let bytes = try Data(contentsOf: documents.appendingPathComponent(name + ".pluki"))
            let song = try PlukiSongFile.decode(bytes)
            guard store.importSong(song), store.saveSong(named: song.title),
                  let record = store.savedSongs.first(where: { $0.song.title == song.title }),
                  store.openSong(record), store.song.notes.count == song.notes.count,
                  try PlukiSongFile.decode(PlukiSongFile.encode(store.song)) == store.song else {
                throw SongVideoError.failed
            }
            try save(store.song, name)
            let url = try await SongVideoRenderer.export(song: store.song, size: VideoShape.vertical.size) { _ in }
            defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
            try FileManager.default.copyItem(at: url, to: documents.appendingPathComponent(name + ".mp4"))
            if name == "Chicken-Groove" {
                for bpm in [65, 110, 160] {
                    var phrase = song
                    phrase.notes = song.notes.filter { $0.step < 16 }
                    phrase.tempo = Double(bpm)
                    try save(phrase, "Rhythm-" + String(bpm))
                }
            }
        }
    }

    private static func verifyShowcase(in documents: URL) throws {
        let covers: [(String, Instrument)] = [
            ("pluki-space-adventure", .robot), ("swan-lake", .piano),
            ("turkish-march", .piano), ("clair-de-lune", .piano),
            ("flight-of-the-bumblebee", .xylophone), ("moonlight-sonata", .piano),
            ("frog-hop", .frog), ("jingle-bells", .bells),
            ("mary-had-a-little-lamb", .flute), ("sleepy-moon", .musicBox),
            ("plukis-little-orchestra", .violin), ("pluki-rocks", .electricGuitar),
            ("rainbow-dance", .synth), ("chicken-groove", .chicken), ("robot-party", .robot),
            ("fur-elise", .piano), ("sidewalk-stereo", .electricPiano)
        ]
        let library = SampleSong.all
        guard library.count == 24 else { throw SongVideoError.failed }
        let folder = documents.appendingPathComponent("Showcase")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let suite = "ShowcaseCheck-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SongStore(defaults: defaults)
        let audio = PlinkaAudio()
        for (id, cover) in covers {
            guard let sample = library.first(where: { $0.id == id }),
                  sample.coverInstrument == cover, store.openSample(sample),
                  store.song == sample.song, !store.hasUnsavedChanges,
                  try PlukiSongFile.decode(PlukiSongFile.encode(store.song)) == sample.song else {
                throw SongVideoError.failed
            }
            _ = try audio.writeExportAudio(store.song, to: folder.appendingPathComponent(sample.id + ".caf"))
        }
    }

    static func checkReleaseMedia() async {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let audio = PlinkaAudio()
        var report = [String]()
        do {
            let all = SampleSong.all
            guard all.count == 24, Instrument.allCases.count == 36 else { throw SongVideoError.failed }
            let shard = ProcessInfo.processInfo.arguments.contains("--odd-samples") ? 1 : 0
            for (index, sample) in all.enumerated() where index % 2 == shard {
                let start = Date()
                let shape: VideoShape = index.isMultiple(of: 2) ? .vertical : .landscape
                let url = try await SongVideoRenderer.export(song: sample.song, size: shape.size) { _ in }
                defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
                let file = docs.appendingPathComponent(sample.id + ".mp4")
                try FileManager.default.copyItem(at: url, to: file)
                let asset = AVURLAsset(url: file)
                guard let track = try await asset.loadTracks(withMediaType: .video).first,
                      try await track.load(.naturalSize) == shape.size else { throw SongVideoError.failed }
                let seconds = try await asset.load(.duration).seconds
                report.append("\(sample.id) | \(sample.song.tempo) BPM | \(sample.song.notes.count) notes | \(seconds) s | render \(Date().timeIntervalSince(start)) s")
            }
            if shard == 0 {
                for (index, sound) in Instrument.allCases.enumerated() {
                    let note = MusicNote(step: 0, row: 5, instrument: sound)
                    let song = Song(tempo: 120, notes: [note], sheetSteps: 32)
                    let url = docs.appendingPathComponent(sound.rawValue + ".caf")
                    _ = try audio.writeExportAudio(song, to: url)
                    guard UIImage(named: sound.rawValue) != nil else { throw SongVideoError.failed }
                    report.append("Sound \(index + 1): \(sound.rawValue)")
                }
                let song = Song(title: "Pluki sound library", tempo: 90, notes: Instrument.allCases.enumerated().map {
                    MusicNote(step: $0.offset * 4, row: 5, instrument: $0.element)
                }, sheetSteps: 160)
                let url = try await SongVideoRenderer.export(song: song, size: VideoShape.landscape.size) { _ in }
                defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
                try FileManager.default.copyItem(at: url, to: docs.appendingPathComponent("36-sounds.mp4"))
            }
            let leftovers = try FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)
            guard !leftovers.contains(where: { $0.hasPrefix("Pluki-video-") }) else { throw SongVideoError.failed }
            report.append("PASS: sequential native movie exports and temporary-folder cleanup.")
        } catch { report.append("FAIL: \(error)") }
        try? report.joined(separator: "\n").write(to: docs.appendingPathComponent("release-media.txt"), atomically: true, encoding: .utf8)
    }

    static func runIfRequested() async {
        guard ProcessInfo.processInfo.arguments.contains("--check-video-export") else { return }
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        do {
            try verifyShowcase(in: documents)
            if ProcessInfo.processInfo.arguments.contains("--orchestra-media") {
                try await exportOrchestra(in: documents)
            }
            if ProcessInfo.processInfo.arguments.contains("--discovery-media") {
                try await exportDiscovery(in: documents)
            }
            if ProcessInfo.processInfo.arguments.contains("--indicator-media") {
                let url = try await SongVideoRenderer.export(song: .indicatorExample, size: VideoShape.landscape.size) { _ in }
                defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
                try FileManager.default.copyItem(at: url, to: documents.appendingPathComponent("See-Your-Sound.mp4"))
                let frames = AVAssetImageGenerator(asset: AVURLAsset(url: url))
                frames.requestedTimeToleranceBefore = .zero
                frames.requestedTimeToleranceAfter = .zero
                for tick in [6, 30] {
                    let (frame, _) = try await frames.image(at: CMTime(value: Int64(tick), timescale: 30))
                    try UIImage(cgImage: frame).pngData()?.write(to: documents.appendingPathComponent("Sound-frame-\(tick).png"))
                }
            }
            let notes = [MusicNote(step: 0, row: 4, instrument: .piano),
                         MusicNote(step: 2, row: 2, instrument: .chicken),
                         MusicNote(step: 4, row: 6, instrument: .frog),
                         MusicNote(step: 6, row: 4, instrument: .cow),
                         MusicNote(step: 12, row: 4, instrument: .pig),
                         MusicNote(step: 34, row: 4, instrument: .puppy)]
            let instruments = Instrument.musicalInstruments.enumerated().map { index, sound in
                MusicNote(step: index + 1, row: index % 9, instrument: sound)
            }
            let song = Song(title: "Export check", tempo: 160, loop: true, notes: notes + instruments, sheetSteps: 64)
            for shape in VideoShape.allCases {
                let url = try await SongVideoRenderer.export(song: song, size: shape.size) { _ in }
                defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
                let asset = AVURLAsset(url: url)
                guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw SongVideoError.failed }
                let dimensions = try await track.load(.naturalSize)
                guard dimensions == shape.size else { throw SongVideoError.failed }
                let destination = documents.appendingPathComponent("\(shape.rawValue).mp4")
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.copyItem(at: url, to: destination)
                let generator = AVAssetImageGenerator(asset: asset)
                generator.appliesPreferredTrackTransform = true
                let (frame, _) = try await generator.image(at: CMTime(seconds: 6, preferredTimescale: 30))
                try UIImage(cgImage: frame).pngData()?.write(to: documents.appendingPathComponent("\(shape.rawValue).png"))
            }
            if ProcessInfo.processInfo.arguments.contains("--check-full-songs"),
               let twinkle = SampleSong.all.first(where: { $0.id == "twinkle" }) {
                let url = try await SongVideoRenderer.export(song: twinkle.song, size: VideoShape.vertical.size) { _ in }
                defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
                let destination = documents.appendingPathComponent("Twinkle.mp4")
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.copyItem(at: url, to: destination)
            }
            if ProcessInfo.processInfo.arguments.contains("--check-long-export") {
                var longSong = Song(title: "500 beat export", tempo: 160, sheetSteps: Song.maximumSteps)
                longSong.notes = (0..<Song.maximumSteps).map { step in
                    MusicNote(step: step, row: step % 9, instrument: Instrument.musicalInstruments[step % Instrument.musicalInstruments.count])
                }
                let audit = documents.appendingPathComponent("long-export.txt")
                let pcm = documents.appendingPathComponent("long-reference.caf")
                defer { try? FileManager.default.removeItem(at: pcm) }
                let reference = try PlinkaAudio().writeExportAudio(longSong, to: pcm)
                var stage = -1
                let url = try await SongVideoRenderer.export(song: longSong, size: VideoShape.landscape.size) { progress in
                    let percent = Int(progress * 10)
                    if percent != stage {
                        stage = percent
                        try? "Rendering \(percent * 10)% of \(reference)s".write(to: audit, atomically: true, encoding: .utf8)
                    }
                }
                defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
                let asset = AVURLAsset(url: url)
                let seconds = try await asset.load(.duration).seconds
                try "Movie \(seconds)s, PCM \(reference)s".write(to: audit, atomically: true, encoding: .utf8)
                let lastOnset = Double(Song.maximumSteps - 1) * 30 / longSong.tempo
                guard reference > lastOnset, abs(seconds - reference) < 0.1 else { throw SongVideoError.failed }
                let generator = AVAssetImageGenerator(asset: asset)
                generator.requestedTimeToleranceBefore = .zero
                generator.requestedTimeToleranceAfter = .zero
                for (index, t) in [0.0, 93.75, 187.25].enumerated() {
                    let (frame, _) = try await generator.image(at: CMTime(seconds: t, preferredTimescale: 30))
                    try UIImage(cgImage: frame).pngData()?.write(to: documents.appendingPathComponent("long-\(index).png"))
                }
                try "PASS: 1,000 notes / 500 beats, \(seconds)s, native PCM \(reference)s, audio/video tracks and start/middle/end frames."
                    .write(to: documents.appendingPathComponent("long-export.txt"), atomically: true, encoding: .utf8)
            }
            // Cancel only after the real writer has appended a frame.
            let temp = FileManager.default.temporaryDirectory
            let before = try Set(FileManager.default.contentsOfDirectory(atPath: temp.path))
            let cancelled = Task {
                try await SongVideoRenderer.export(song: song, size: VideoShape.vertical.size) { progress in
                    if progress > 0 { withUnsafeCurrentTask { $0?.cancel() } }
                }
            }
            do { _ = try await cancelled.value; throw SongVideoError.failed }
            catch is CancellationError { }
            let after = try Set(FileManager.default.contentsOfDirectory(atPath: temp.path))
            guard !after.subtracting(before).contains(where: { $0.hasPrefix("Pluki-video-") }) else { throw SongVideoError.failed }
            try "PASS: portrait and landscape movies, audio/video tracks, duration, late note, cancellation".write(to: documents.appendingPathComponent("video-check.txt"), atomically: true, encoding: .utf8)
        } catch {
            try? "FAIL: \(error)".write(to: documents.appendingPathComponent("video-check.txt"), atomically: true, encoding: .utf8)
        }
    }
}
#endif
