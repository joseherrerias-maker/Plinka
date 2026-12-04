import AVFoundation
import Foundation
import Combine

/// Offline-first sound engine for the first native prototype.
/// A complete PCM phrase is rendered before playback: notes have sample-accurate
/// timing and playing two instruments on the same beat works naturally.
@MainActor
final class PlinkaAudio: ObservableObject {
    @Published private(set) var isPlaying = false
    @Published private(set) var isPaused = false
    @Published private(set) var playheadStep: Double?
    @Published var audioError: String?

    @Published private(set) var previewID: String?
    @Published private(set) var homeIsPlaying = false
    @Published private(set) var finishedAt: Date?
    private var ident: AVAudioPlayer?
    private var homeBeatSeconds: Double = 1
    private var homeLoopSeconds: Double = 1
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let homePlayer = AVAudioPlayerNode()
    private var homeBuffer: AVAudioPCMBuffer?
    private var homeFadeTask: Task<Void, Never>?
    private let format = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                       sampleRate: 44_100, channels: 1, interleaved: false)!
    private var activeBuffer: AVAudioPCMBuffer?
    private var ticker: Timer?
    private var pausedStep: Double = 0
    private var clockOffset: Double = 0
    private var lastElapsed: Double = 0
    private var resumeFrame: AVAudioFrameCount?
    private var phraseDuration: TimeInterval = 0
    private var stepSeconds: TimeInterval = 0
    private var lastStep = 0
    private var looping = false
    private static let recordedInstruments: [Instrument] = [.puppy, .chicken, .pig, .cow, .frog]
    private var recordings: [Instrument: [Float]] = [:]

    init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.attach(homePlayer)
        engine.connect(homePlayer, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.72
        for instrument in Self.recordedInstruments {
            guard let url = Bundle.main.url(forResource: instrument.rawValue,
                                            withExtension: "wav", subdirectory: "Sounds"),
                  let file = try? AVAudioFile(forReading: url),
                  file.processingFormat.sampleRate == 44_100,
                  file.processingFormat.channelCount == 1,
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                 frameCapacity: AVAudioFrameCount(file.length)),
                  (try? file.read(into: buffer)) != nil,
                  let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { continue }
            recordings[instrument] = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        }
    }

    /// Use exactly the playback synthesis, including recorded animal sounds and gain.
    /// Export one pass even when the composer's Loop toggle is enabled.
    func writeExportAudio(_ song: Song, to url: URL) throws -> TimeInterval {
        guard !song.notes.isEmpty, recordings.count == Self.recordedInstruments.count else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var onePass = song
        onePass.loop = false
        let result = render(song: onePass)
        if let channel = result.buffer.floatChannelData?[0] {
            for i in 0..<Int(result.buffer.frameLength) { channel[i] *= 0.72 }
        }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: result.buffer)
        return result.duration
    }

    private func prepareAudio() throws {
        guard recordings.count == Self.recordedInstruments.count else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try AVAudioSession.sharedInstance().setActive(true)
        if !engine.isRunning { try engine.start() }
    }

    func playStudioIdent() {
        guard let url = Bundle.main.url(forResource: "pebblesoft-studio-ident", withExtension: "wav", subdirectory: "Sounds") else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            ident = try AVAudioPlayer(contentsOf: url)
            ident?.volume = 0.28
            ident?.prepareToPlay()
            ident?.play()
        } catch { stopStudioIdent() }
    }

    func stopStudioIdent() {
        ident?.stop()
        ident = nil
    }

    func homeBeat() -> Double? {
        guard homeIsPlaying, let renderTime = homePlayer.lastRenderTime,
              let time = homePlayer.playerTime(forNodeTime: renderTime), time.sampleRate > 0 else { return nil }
        let seconds = max(0, Double(time.sampleTime) / time.sampleRate)
        return seconds.truncatingRemainder(dividingBy: homeLoopSeconds) / homeBeatSeconds
    }

    func playbackBeat() -> Double? {
        guard isPlaying, !isPaused, stepSeconds > 0, let elapsed = elapsedAudioTime else { return nil }
        let local = looping ? elapsed.truncatingRemainder(dividingBy: phraseDuration) : elapsed
        return local / (2 * stepSeconds)
    }

    func toggleLibraryPreview(id: String, song: Song) {
        let stopping = previewID == id
        stop()
        guard !stopping, !song.notes.isEmpty else { return }
        var preview = song
        preview.loop = false
        start(preview)
        if isPlaying { previewID = id }
    }

    func stopLibraryPreview() {
        if previewID != nil { stop() }
    }

    // The home music uses the same notes and instruments as the editable sample.
    // Ambient audio respects the device's silent switch; editor sounds stay unchanged.
    func startHomeTheme() {
        guard !isPlaying, ident == nil else { return }
        homeFadeTask?.cancel()
        homeFadeTask = nil
        if homePlayer.isPlaying {
            homeIsPlaying = true
            homePlayer.volume = 0.23
            return
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            if !engine.isRunning { try engine.start() }
            var theme = SampleSong.plukiTheme.song
            theme.loop = true
            let rendered = render(song: theme, exactLoopSteps: theme.sheetSteps)
            homeLoopSeconds = rendered.duration
            homeBeatSeconds = 2 * rendered.stepSeconds
            homeBuffer = rendered.buffer
            homePlayer.volume = 0.23
            homePlayer.scheduleBuffer(rendered.buffer, at: nil, options: [.loops])
            homePlayer.play()
            homeIsPlaying = true
        } catch {
            homePlayer.stop()
            homeBuffer = nil
            // Home audio is optional; never block opening the music editor.
        }
    }

    func stopHomeTheme(fade: Bool = true) {
        homeIsPlaying = false
        homeFadeTask?.cancel()
        homeFadeTask = nil
        guard homePlayer.isPlaying else { homePlayer.stop(); homeBuffer = nil; return }
        guard fade else {
            homePlayer.stop()
            homeBuffer = nil
            return
        }
        homeFadeTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let startingVolume = self.homePlayer.volume
            for step in 1...8 {
                try? await Task.sleep(for: .milliseconds(32))
                guard !Task.isCancelled else { return }
                self.homePlayer.volume = startingVolume * Float(8 - step) / 8.0
            }
            self.homePlayer.stop()
            self.homeBuffer = nil
            self.homeFadeTask = nil
        }
    }

    func preview(_ instrument: Instrument, row: Int) {
        guard !isPlaying, SongStore.pitches.indices.contains(row) else { return }
        do {
            stopHomeTheme(fade: false)
            try prepareAudio()
            let preview = Song(notes: [MusicNote(step: 0, row: row, instrument: instrument)])
            let rendered = render(song: preview, minimumDuration: 0.48)
            player.stop()
            activeBuffer = rendered.buffer
            player.scheduleBuffer(rendered.buffer, at: nil, options: [])
            player.play()
            audioError = nil
        } catch {
            audioError = "Could not play sound. Check your device audio."
        }
    }

    func playOrPause(_ song: Song) {
        if isPlaying {
            if isPaused {
                do {
                    try prepareAudio()
                    if let frame = resumeFrame { try reschedule(from: frame) }
                }
                catch { audioError = "Pluki could not resume audio."; return }
                player.play()
                isPaused = false
                startTicker()
            } else {
                pause()
            }
        } else {
            start(song)
        }
    }

    func start(_ song: Song) {
        guard !song.notes.isEmpty else { return }
        do {
            finishedAt = nil
            clockOffset = 0
            lastElapsed = 0
            resumeFrame = nil
            stopHomeTheme(fade: false)
            try prepareAudio()
            player.stop()
            let rendered = render(song: song)
            activeBuffer = rendered.buffer
            phraseDuration = rendered.duration
            stepSeconds = rendered.stepSeconds
            lastStep = rendered.lastStep
            looping = song.loop
            player.scheduleBuffer(rendered.buffer, at: nil,
                                  options: looping ? [.loops] : [])
            player.play()
            pausedStep = 0
            isPlaying = true
            isPaused = false
            playheadStep = 0
            audioError = nil
            startTicker()
        } catch {
            audioError = "Pluki could not start audio on this device."
            stop()
        }
    }

    func stop() {
        previewID = nil
        resumeFrame = nil
        clockOffset = 0
        lastElapsed = 0
        finishedAt = nil
        stopTicker()
        player.stop()
        activeBuffer = nil
        isPlaying = false
        isPaused = false
        playheadStep = nil
        pausedStep = 0
    }

    func updateLoop(_ song: Song) {
        // A native audio buffer can be looped without timing drift.
        // Changing the toggle while playing restarts the phrase from beat one.
        if isPlaying { start(song) }
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    private func startTicker() {
        stopTicker()
        ticker = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func pause() {
        guard isPlaying, !isPaused else { return }
        pausedStep = currentPlaybackStep() ?? 0
        player.pause()
        isPaused = true
        stopTicker()
    }

    // An interruption can discard scheduled buffers even when the node was paused.
    // Retain the rendered phrase and restore the actual sample offset on the next Play.
    func suspendPlayback() {
        if previewID != nil { stop(); return }
        guard isPlaying, let buffer = activeBuffer, resumeFrame == nil else { return }
        let elapsed = max(lastElapsed, elapsedAudioTime ?? 0)
        let local = looping ? elapsed.truncatingRemainder(dividingBy: phraseDuration) : elapsed
        let frame = min(Int(buffer.frameLength) - 1, max(0, Int(local * format.sampleRate)))
        resumeFrame = AVAudioFrameCount(frame)
        pausedStep = min(Double(lastStep) + 0.8, local / stepSeconds)
        isPaused = true
        stopTicker()
        player.stop()
    }

    private func reschedule(from frame: AVAudioFrameCount) throws {
        guard let buffer = activeBuffer, frame < buffer.frameLength,
              let samples = buffer.floatChannelData?[0] else { throw CocoaError(.fileReadCorruptFile) }
        // Borrow the existing mono float samples. A long song needs no second PCM allocation.
        let remaining = buffer.frameLength - frame
        let view = UnsafeMutablePointer<AudioBufferList>.allocate(capacity: 1)
        view.initialize(to: AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(
            mNumberChannels: 1, mDataByteSize: remaining * 4, mData: samples.advanced(by: Int(frame)))))
        let tail = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: view) { _ in
            withExtendedLifetime(buffer) { view.deinitialize(count: 1); view.deallocate() }
        }
        guard let tail else {
            view.deinitialize(count: 1)
            view.deallocate()
            throw CocoaError(.fileReadCorruptFile)
        }
        tail.frameLength = remaining
        player.scheduleBuffer(tail)
        if looping { player.scheduleBuffer(buffer, at: nil, options: [.loops]) }
        clockOffset = Double(frame) / format.sampleRate
        lastElapsed = clockOffset
        resumeFrame = nil
    }

    // Use the audio player's sample timeline so pauses and render startup do
    // not introduce wall-clock drift into the playhead or scrolling.
    private var elapsedAudioTime: TimeInterval? {
        guard let nodeTime = player.lastRenderTime,
              let time = player.playerTime(forNodeTime: nodeTime), time.sampleRate > 0 else { return nil }
        return clockOffset + max(0, Double(time.sampleTime) / time.sampleRate)
    }

    func currentPlaybackStep() -> Double? {
        guard isPlaying, previewID == nil, stepSeconds > 0 else { return nil }
        if isPaused { return pausedStep }
        guard let elapsed = elapsedAudioTime else { return 0 }
        let local = looping ? elapsed.truncatingRemainder(dividingBy: phraseDuration) : elapsed
        return min(Double(lastStep) + 0.8, local / stepSeconds)
    }

    private func tick() {
        guard isPlaying, !isPaused, let elapsed = elapsedAudioTime else { return }
        lastElapsed = elapsed
        if !looping && elapsed >= phraseDuration {
            let editorFinished = previewID == nil
            stop()
            if editorFinished { finishedAt = Date() }
            return
        }
        // Only publish beat changes for sticker highlighting. The scroll view
        // reads the continuous sample position independently on each frame.
        if let step = currentPlaybackStep() {
            let beat = floor(step)
            if playheadStep != beat { playheadStep = beat }
        }
    }

    private struct RenderResult {
        let buffer: AVAudioPCMBuffer
        let duration: TimeInterval
        let stepSeconds: TimeInterval
        let lastStep: Int
    }

    private func render(song: Song, minimumDuration: TimeInterval = 0,
                        exactLoopSteps: Int? = nil) -> RenderResult {
        let bpm = max(65, min(160, song.tempo))
        let stepSeconds = 30.0 / bpm
        let last = song.notes.map(\.step).max() ?? 0
        // Natural ending after the last note. Repeat at least one measure
        // when looping, so a one-note melody doesn't stutter rapidly.
        let normalEnd = song.notes.map { note -> Double in
            let pitch = SongStore.pitches.indices.contains(note.row) ? SongStore.pitches[note.row] : 69
            let ratio = pow(2.0, Double(pitch - 69) / 12.0)
            let tail = recordings[note.instrument].map { Double($0.count) / format.sampleRate / ratio } ?? 0.60
            return Double(note.step) * stepSeconds + tail + 0.03
        }.max() ?? 0.63
        // Only the home theme needs a rhythmically exact loop; the editor and
        // exported songs retain their natural note tails and previous timing.
        let duration = exactLoopSteps.map { max(minimumDuration, Double($0) * stepSeconds) }
            ?? max(minimumDuration, song.loop
                ? max(8 * stepSeconds, normalEnd)
                : max(1.4 * stepSeconds, normalEnd))
        let frameCount = AVAudioFrameCount(ceil(duration * format.sampleRate))
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)!
        buffer.frameLength = frameCount
        let samples = buffer.floatChannelData![0]
        for i in 0..<Int(frameCount) { samples[i] = 0 }

        for note in song.notes {
            guard SongStore.pitches.indices.contains(note.row) else { continue }
            let frequency = 440.0 * pow(2.0,
                Double(SongStore.pitches[note.row] - 69) / 12.0)
            let offset = Int(Double(note.step) * stepSeconds * format.sampleRate)
            let remaining = Int(frameCount) - offset
            if remaining <= 0 { continue }
            let noteDuration = recordings[note.instrument].map {
                Double($0.count) / format.sampleRate / (frequency / 440.0)
            } ?? 0.60
            let sampleCount = min(remaining, Int(ceil(noteDuration * format.sampleRate)))
            addNote(note.instrument, frequency: frequency, into: samples,
                    offset: offset, count: sampleCount)
        }
        for i in 0..<Int(frameCount) {
            // Soft limit stacked notes without harsh clipping.
            samples[i] = Float(tanh(Double(samples[i]) * 0.8))
        }
        if exactLoopSteps != nil {
            // Fade only the final 15 ms to prevent a click at the home loop seam.
            let fadeFrames = min(Int(frameCount), Int(format.sampleRate * 0.015))
            if fadeFrames > 0 {
                for fadeIndex in 0..<fadeFrames {
                    let outputIndex = Int(frameCount) - fadeFrames + fadeIndex
                    samples[outputIndex] *= Float(fadeFrames - fadeIndex - 1) / Float(fadeFrames)
                }
            }
        }
        return RenderResult(buffer: buffer, duration: Double(frameCount) / format.sampleRate,
                            stepSeconds: stepSeconds, lastStep: last)
    }

    private func addNote(_ instrument: Instrument, frequency f: Double,
                         into output: UnsafeMutablePointer<Float>, offset: Int, count: Int) {
        let rate = format.sampleRate
        if let recording = recordings[instrument] {
            // Pitch follows the staff; sample tails are included in phrase length.
            let ratio = f / 440.0
            for i in 0..<count {
                let position = Double(i) * ratio
                let index = Int(position)
                guard index + 1 < recording.count else { break }
                let fraction = Float(position - Double(index))
                let sample = recording[index] * (1 - fraction) + recording[index + 1] * fraction
                output[offset + i] += sample * 0.28
            }
            return
        }
        let tau = Double.pi * 2
        var seed: UInt32 = UInt32(8_411 + Int(f * 53))
        func random() -> Double {
            seed = 1_664_525 &* seed &+ 1_013_904_223
            return Double(seed) / Double(UInt32.max) * 2 - 1
        }

        // Simple Karplus–Strong string: a plucked guitar behaves differently
        // from a piano oscillator, even before we add recorded samples.
        let period = max(12, Int((rate / f).rounded()))
        var string = [Double](repeating: 0, count: period)
        if instrument == .guitar {
            for j in 0..<period {
                let position = Double(j) / Double(period)
                let pluck = position < 0.23 ? position / 0.23 : (1 - position) / 0.77
                string[j] = (pluck * 2 - 1) * 0.7 + random() * 0.18
            }
        }

        for i in 0..<count {
            let t = Double(i) / rate
            let fundamental = sin(tau * f * t)
            var value: Double
            switch instrument {
            case .piano:
                value = (fundamental * 0.78 + sin(tau * f * 2 * t) * 0.18)
                    * exp(-5.5 * t)
            case .xylophone:
                value = (fundamental * 0.72 + sin(tau * f * 3 * t) * 0.22)
                    * exp(-10.0 * t)
            case .guitar:
                let j = i % period
                let next = (j + 1) % period
                value = (string[j] + string[next]) * 0.5
                string[j] = value * 0.996
                value *= exp(-4.0 * t)
            case .trumpet:
                value = (sin(tau * f * t) * 0.55 +
                         sin(tau * 2 * f * t) * 0.28 +
                         sin(tau * 3 * f * t) * 0.11)
                    * min(1, t * 33) * exp(-2.9 * t)
            case .flute:
                value = (fundamental * 0.90 + sin(tau * 2 * f * t) * 0.07)
                    * min(1, t * 28) * exp(-2.9 * t)
            case .bells:
                value = (fundamental * 0.65 +
                         sin(tau * 2.76 * f * t) * 0.24 +
                         sin(tau * 4.05 * f * t) * 0.12) * exp(-4.3 * t)
            case .synth:
                value = (fundamental * 0.65 +
                         sin(tau * f * 1.01 * t) * 0.35) * exp(-3.8 * t)
            case .puppy, .chicken, .pig, .cow, .frog:
                // Recorded sounds return above. Never substitute a drum oscillator.
                value = 0
            case .kitten:
                // A voiced meow: rising then falling pitch and a nasal overtone.
                let phase = tau * f * (0.85 * t + 0.9 * t * t - t * t * t)
                let envelope = min(1, t * 22) * exp(-5 * t)
                value = (sin(phase) * 0.60 + sin(2 * phase) * 0.28
                    + sin(3 * phase) * 0.12) * envelope
            case .sparkle:
                // Three overlapping bright chimes form a tiny upward flourish.
                value = 0
                for partial in 0..<3 {
                    let local = t - Double(partial) * 0.055
                    if local >= 0 {
                        let pitch = f * pow(1.5, Double(partial))
                        value += sin(tau * pitch * local)
                            * min(1, local * 500) * exp(-12 * local) * 0.48
                    }
                }
            case .boing:
                // Integrating the wobbling pitch keeps the waveform continuous.
                let wobble = (1 - cos(tau * 11 * t)) / (tau * 11)
                let phase = tau * f * (0.65 * t + 0.25 * wobble)
                value = (sin(phase) * 0.78 + sin(2 * phase) * 0.18)
                    * exp(-6 * t)
            case .bubbles:
                value = 0
                for bubble in 0..<3 {
                    let local = t - Double(bubble) * 0.14
                    if local >= 0 && local < 0.11 {
                        let pitch = f * (1.1 + Double(bubble) * 0.3)
                        let phase = tau * pitch * (local + 5 * local * local)
                        value += sin(phase) * sin(Double.pi * local / 0.11) * exp(-18 * local)
                    }
                }
            case .whistle:
                let phase = tau * f * (t + 1.1 * t * t)
                value = sin(phase) * min(1, t * 30) * exp(-3 * t)
            case .laser:
                // Continuous exponential down-glide: a soft cartoon "pew".
                let phase = tau * f * 2.4 * (1 - exp(-9 * t)) / 9
                value = (sin(phase) * 0.8 + sin(phase * 2) * 0.12) * exp(-8 * t)
            case .drums:
                if f < 420 {
                    let phase = tau * (90 - 58 * min(t, 0.20)) * t
                    let body = sin(phase) * exp(-18 * t)
                    let knock = (0.35 * sin(3 * phase) + 0.20 * sin(5 * phase)) * exp(-29 * t)
                    let beater = 0.22 * sin(tau * 970 * t) * exp(-95 * t)
                    value = body + knock + beater
                } else {
                    value = random() * exp(-23 * t)
                }
            }
            // A brief anti-click fade, then quick decay appropriate for
            // toy-like musical stickers.
            let attack = min(1.0, t * 500.0)
            let release = min(1.0, Double(count - 1 - i) / (rate * 0.015))
            output[offset + i] += Float(value * attack * release * 0.24)
        }
    }
}

#if DEBUG
extension PlinkaAudio {
    /// Runs on a disposable simulator through the real sample clock. It never opens a song store.
    static func checkPlaybackClock() async {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let engine = PlinkaAudio()
        struct Failure: Error { let message: String }
        func check(_ value: Bool, _ message: String) throws {
            if !value { throw Failure(message: message) }
        }
        func waitUntil(_ ready: () -> Bool, seconds: Double = 5) async throws {
            let deadline = Date().addingTimeInterval(seconds)
            while !ready() {
                if Date() > deadline { throw Failure(message: "Timed out waiting for the player clock") }
                try await Task.sleep(for: .milliseconds(15))
            }
        }
        var result = ""
        do {
            engine.startHomeTheme()
            try await waitUntil { (engine.homeBeat() ?? 0) > 0.4 }
            try check(engine.homeIsPlaying, "Home theme did not start")
            var song = Song(notes: [MusicNote(step: 0, row: 4, instrument: .piano),
                                    MusicNote(step: 7, row: 3, instrument: .bells)])
            for bpm in [65.0, 160.0] {
                song.tempo = bpm
                engine.start(song)
                try await waitUntil { (engine.playbackBeat() ?? 0) > 0.4 }
                let beat = engine.playbackBeat() ?? -1
                let step = engine.currentPlaybackStep() ?? -1
                try check(abs(step / 2 - beat) < 0.04, "Editor and mascot clocks differ at \(bpm)")
                try check(!engine.homeIsPlaying, "Overlapping home and editor audio")
                engine.pause()
                let paused = engine.currentPlaybackStep()
                try await Task.sleep(for: .milliseconds(120))
                try check(paused == engine.currentPlaybackStep() && engine.playbackBeat() == nil, "Pause moved")
                engine.playOrPause(song)
                try await waitUntil { (engine.currentPlaybackStep() ?? 0) > (paused ?? 0) }
                engine.suspendPlayback()
                let suspended = engine.currentPlaybackStep() ?? 0
                try check(engine.isPaused && suspended > 0 && engine.playbackBeat() == nil, "Interruption lost position")
                engine.playOrPause(song)
                try await waitUntil { (engine.currentPlaybackStep() ?? 0) > suspended + 0.1 }
                engine.stop()
            }
            song.loop = true
            engine.start(song)
            try await waitUntil { (engine.playbackBeat() ?? 0) > 3 }
            try await waitUntil { (engine.playbackBeat() ?? 100) < 0.4 }
            engine.toggleLibraryPreview(id: "a", song: song)
            try check(engine.previewID == "a" && song.loop, "Preview changed the composition")
            engine.toggleLibraryPreview(id: "b", song: song)
            try check(engine.previewID == "b" && engine.currentPlaybackStep() == nil, "Preview reached editor")
            try await waitUntil { (engine.playbackBeat() ?? 0) > 0.4 }
            engine.toggleLibraryPreview(id: "b", song: song)
            try check(!engine.isPlaying && engine.previewID == nil, "Stop left a preview running")
            for _ in 0..<8 { engine.start(song); engine.stop() }
            engine.start(Song())
            try check(!engine.isPlaying, "Empty composition started")
            song.loop = false
            engine.start(song)
            try await waitUntil { engine.finishedAt != nil }
            try check(!engine.isPlaying && engine.playbackBeat() == nil, "Natural finish retained player state")
            result = "PASS: native home/editor/preview clocks, 65/160 BPM, pause/resume, interruption rescheduling, loop wrap, rapid restarts, empty song and natural finish."
        } catch { result = "FAIL: \(error)" }
        engine.stop()
        engine.stopHomeTheme(fade: false)
        try? result.write(to: folder.appendingPathComponent("clock-check.txt"), atomically: true, encoding: .utf8)
    }
}
#endif
