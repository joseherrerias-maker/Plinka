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
    private var pausedSeconds: Double = 0
    private(set) var soundIntervals: [UUID: SoundInterval] = [:]
    private var pausedStep: Double = 0
    private var clockOffset: Double = 0
    private var lastElapsed: Double = 0
    private var resumeFrame: AVAudioFrameCount?
    private var phraseDuration: TimeInterval = 0
    private var stepSeconds: TimeInterval = 0
    private var lastStep = 0
    private var looping = false
    // Decode each one-shot once. All preview, transport and export paths use this bank.
    private static let recordingKeys = Instrument.animals.flatMap { animal in
        animal.soundLengths.map { recordingKey(animal, $0) }
    } + ["clap"]

    private static func recordingKey(_ instrument: Instrument, _ length: SoundLength) -> String {
        length == .normal ? instrument.rawValue : instrument.rawValue + "-" + length.rawValue
    }

    private static let recordings: [String: [Float]] = {
        var result = [String: [Float]]()
        for key in recordingKeys {
            guard let url = Bundle.main.url(forResource: key, withExtension: "wav", subdirectory: "Sounds"),
                  let file = try? AVAudioFile(forReading: url),
                  file.processingFormat.sampleRate == 44_100, file.processingFormat.channelCount == 1,
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
                  (try? file.read(into: buffer)) != nil, let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { continue }
            result[key] = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        }
        return result
    }()

    // Render-only clients and view construction must not initialize RemoteIO.
    // Connect the live graph only after activating the requested audio session.
    private var graphConnected = false

    private func startLiveEngine() throws {
        if !graphConnected {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            engine.attach(homePlayer)
            engine.connect(homePlayer, to: engine.mainMixerNode, format: format)
            engine.mainMixerNode.outputVolume = 0.72
            graphConnected = true
        }
        if !engine.isRunning { try engine.start() }
    }

    /// Use exactly the playback synthesis, including recorded animal sounds and gain.
    /// Export one pass even when the composer's Loop toggle is enabled.
    func writeExportAudio(_ song: Song, to url: URL) throws -> TimeInterval {
        try writeTimedExportAudio(song, to: url).duration
    }

    func writeTimedExportAudio(_ song: Song, to url: URL) throws -> (duration: Double, intervals: [UUID: SoundInterval]) {
        guard !song.notes.isEmpty, Self.recordings.count == Self.recordingKeys.count else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var onePass = song
        onePass.loop = false
        let result = try render(song: onePass)
        if let channel = result.buffer.floatChannelData?[0] {
            for i in 0..<Int(result.buffer.frameLength) { channel[i] *= 0.72 }
        }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: result.buffer)
        return (result.duration, result.intervals)
    }

    private func prepareAudio() throws {
        guard Self.recordings.count == Self.recordingKeys.count else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try AVAudioSession.sharedInstance().setActive(true)
        try startLiveEngine()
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

    // The approved six-bar ensemble recording supplies an exact loop and mascot clock.
    // Ambient audio respects the device's silent switch; editor sounds stay unchanged.
    func startHomeTheme() {
        guard !isPlaying, ident == nil else { return }
        homeFadeTask?.cancel()
        homeFadeTask = nil
        if graphConnected && homePlayer.isPlaying {
            homeIsPlaying = true
            homePlayer.volume = 0.23
            return
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            try startLiveEngine()
            guard let url = Bundle.main.url(forResource: "HomeTheme", withExtension: "m4a", subdirectory: "Sounds")
            else { throw CocoaError(.fileNoSuchFile) }
            let buffer: AVAudioPCMBuffer
            if let cached = homeBuffer { buffer = cached }
            else { buffer = try InstrumentSamples.buffer(at: url) }
            homeLoopSeconds = Double(buffer.frameLength) / format.sampleRate
            homeBeatSeconds = homeLoopSeconds / 24
            homeBuffer = buffer
            homePlayer.volume = 0.23
            homePlayer.scheduleBuffer(buffer, at: nil, options: [.loops])
            homePlayer.play()
            homeIsPlaying = true
        } catch {
            if graphConnected { homePlayer.stop() }
            homeBuffer = nil
            // Home audio is optional; never block opening the music editor.
        }
    }

    func stopHomeTheme(fade: Bool = true) {
        homeIsPlaying = false
        homeFadeTask?.cancel()
        homeFadeTask = nil
        guard graphConnected else { return }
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
        preview(MusicNote(step: 0, row: row, instrument: instrument), tempo: 110)
    }

    func preview(_ note: MusicNote, tempo: Double) {
        guard !isPlaying, !homeIsPlaying, previewID == nil, SongStore.pitches.indices.contains(note.row) else { return }
        do {
            stopHomeTheme(fade: false)
            try prepareAudio()
            var audition = note
            audition.step = 0
            let preview = Song(tempo: tempo, notes: [audition])
            let rendered = try render(song: preview, minimumDuration: 0.48)
            player.stop()
            soundIntervals = rendered.intervals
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
            let rendered = try render(song: song)
            soundIntervals = rendered.intervals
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
        if graphConnected { player.stop() }
        activeBuffer = nil
        soundIntervals.removeAll()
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
        pausedSeconds = compositionSeconds() ?? 0
        pausedStep = currentPlaybackStep() ?? 0
        player.pause()
        isPaused = true
        stopTicker()
    }

    // An interruption can discard scheduled buffers even when the node was paused.
    // Retain the rendered phrase and restore the actual sample offset on the next Play.
    func suspendPlayback() {
        if previewID != nil || !isPlaying { stop(); return }
        guard isPlaying, let buffer = activeBuffer, resumeFrame == nil else { return }
        let elapsed = max(lastElapsed, elapsedAudioTime ?? 0)
        let local = looping ? elapsed.truncatingRemainder(dividingBy: phraseDuration) : elapsed
        let frame = min(Int(buffer.frameLength) - 1, max(0, Int(local * format.sampleRate)))
        resumeFrame = AVAudioFrameCount(frame)
        pausedSeconds = local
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

    // Unlike the scrolling playhead, this clock continues through the final note’s tail.
    func compositionSeconds() -> Double? {
        guard isPlaying, previewID == nil else { return nil }
        if isPaused { return pausedSeconds }
        guard let elapsed = elapsedAudioTime else { return nil }
        return looping ? elapsed.truncatingRemainder(dividingBy: phraseDuration) : elapsed
    }

    func beatOverlaps(_ interval: SoundInterval) -> Bool {
        guard let beat = playheadStep else { return false }
        return interval.start < (beat + 1) * stepSeconds && interval.end > beat * stepSeconds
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
        let intervals: [UUID: SoundInterval]
        let duration: TimeInterval
        let stepSeconds: TimeInterval
        let lastStep: Int
    }

    private func render(song: Song, minimumDuration: TimeInterval = 0) throws -> RenderResult {
        let bpm = max(65, min(160, song.tempo))
        let stepSeconds = 30.0 / bpm
        let last = song.notes.map(\.step).max() ?? 0
        // Natural ending after the last note. Repeat at least one measure
        // when looping, so a one-note melody doesn't stutter rapidly.
        var counters: [Instrument: Int] = [:]
        let ordered = song.notes.enumerated().sorted { ($0.element.step, $0.offset) < ($1.element.step, $1.offset) }
        // Mix each event as it is decoded. Long projects retain one mix and a bounded
        // voice cache, rather than keeping every distinct pitch and gate alive.
        let rate = format.sampleRate
        var mix = [Float]()
        mix.reserveCapacity(Int((Double(last) * stepSeconds + 3) * rate))
        var intervals: [UUID: SoundInterval] = [:]
        var normalEnd = 0.0
        for entry in ordered {
            let note = entry.element
            guard SongStore.pitches.indices.contains(note.row) else { continue }
            let settings = note.settings
            let pitch = SongStore.pitches[note.row] + settings.semitones
            let ratio = note.instrument == .clap ? 1.0 : pow(2.0, Double(pitch - 69) / 12)
            let voice = try InstrumentSamples.shared.voice(note.instrument, pitch: pitch,
                gate: settings.length.gate(at: bpm), counters: &counters)
            let recording = Self.recordings[Self.recordingKey(note.instrument, settings.length)]
            let count: Int
            if let voice { count = voice.count }
            else if let recording { count = Int(ceil(Double(recording.count) / ratio)) }
            else { count = Int(effectSeconds(note.instrument, length: settings.length, tempo: bpm) * rate) }
            let start = Double(note.step) * stepSeconds
            let offset = Int(start * rate)
            if settings.length != .normal {
                intervals[note.id] = SoundInterval(start: Double(offset) / rate, end: Double(offset + count) / rate)
            }
            let needed = offset + count - mix.count
            if needed > 0 { mix.append(contentsOf: repeatElement(0, count: needed)) }
            normalEnd = max(normalEnd, start + Double(count) / rate + 0.03)
            if let voice {
                for i in voice.indices { mix[offset + i] += voice[i] }
            } else {
                mix.withUnsafeMutableBufferPointer { output in
                    if let base = output.baseAddress {
                        addNote(note.instrument, recording: recording, frequency: 440 * ratio, into: base, offset: offset, count: count)
                    }
                }
            }
        }
        let duration = max(minimumDuration, max((song.loop ? 8 : 1.4) * stepSeconds, normalEnd))
        let frameCount = AVAudioFrameCount(ceil(duration * rate))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let samples = buffer.floatChannelData?[0] else { throw CocoaError(.fileReadTooLarge) }
        buffer.frameLength = frameCount
        for i in 0..<Int(frameCount) {
            samples[i] = i < mix.count ? Float(tanh(Double(mix[i]) * 0.8)) : 0
        }
        return RenderResult(buffer: buffer, intervals: intervals, duration: Double(frameCount) / format.sampleRate,
                            stepSeconds: stepSeconds, lastStep: last)
    }

    private func effectSeconds(_ instrument: Instrument, length: SoundLength, tempo: Double) -> Double {
        if instrument == .pop { return 0.112 }
        guard instrument == .robot else { return 0.60 }
        switch length {
        case .short: return 0.12
        case .normal: return 0.225
        case .long: return 120 / tempo + 0.025
        }
    }

    private func addNote(_ instrument: Instrument, recording: [Float]?, frequency f: Double,
                         into output: UnsafeMutablePointer<Float>, offset: Int, count: Int) {
        let rate = format.sampleRate
        if let recording {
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
        for i in 0..<count {
            let t = Double(i) / rate
            var value: Double
            switch instrument {
            case .pop:
                // A single rounded pressure pulse with a fast falling pitch.
                let phase = tau * (175 * t + 290 * (1 - exp(-75 * t)) / 75)
                value = sin(phase) * exp(-47 * t) * 1.05
            case .robot:
                // A vowel-like change of timbre on one stable musical fundamental.
                let phase = tau * f * t
                let vowel = (1 + tanh((t - 0.065) * 65)) / 2
                let voice = sin(phase) + (0.32 - 0.19 * vowel) * sin(2 * phase)
                    + (0.08 + 0.22 * vowel) * sin(3 * phase) + 0.07 * sin(5 * phase)
                let release = min(1, Double(count - 1 - i) / (rate * 0.025))
                value = voice * (0.53 + 0.20 * exp(-14 * t)) * release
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
            default:
                // Recorded instruments have already been mixed above.
                return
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
            var song = Song(notes: [MusicNote(step: 0, row: 4, instrument: .violin),
                                    MusicNote(step: 7, row: 3, instrument: .kick)])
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

/// Immutable PCM voices are reused across previews, playback and movie export.
/// Only roots used by a song are decoded. Every playable pitch/take has one cached voice.
@MainActor
private final class InstrumentSamples {
    static let shared = InstrumentSamples()
    struct Zone: Decodable {
        let file: String
        let root: Int?
        let loopStart: Int?
        let loopEnd: Int?
    }
    struct Patch: Decodable {
        let zones: [Zone]
        let extensions: [Zone]?
        let release: Double?
        let transpose: Int
    }
    private struct Key: Hashable {
        let instrument: Instrument
        let pitch: Int
        let take: Int
        let gateFrames: Int?
    }
    private var patches: [String: Patch]?
    private var voices: [Key: [Float]] = [:]
    private var cachedFrames = 0
    private let rate = 44_100.0

    static func buffer(at url: URL) throws -> AVAudioPCMBuffer {
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        guard file.processingFormat.sampleRate == 44_100, file.processingFormat.channelCount == 1,
              file.length > 0, let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                frameCapacity: AVAudioFrameCount(file.length)) else { throw CocoaError(.fileReadCorruptFile) }
        try file.read(into: buffer)
        guard buffer.frameLength > 0 else { throw CocoaError(.fileReadCorruptFile) }
        return buffer
    }

    func voice(_ instrument: Instrument, pitch: Int, gate explicitGate: Double? = nil, counters: inout [Instrument: Int]) throws -> [Float]? {
        guard Instrument.musicalInstruments.contains(instrument) else { return nil }
        let piece: Instrument = instrument == .drums ? (pitch < 69 ? .kick : .snare) : instrument
        if patches == nil {
            guard let url = Bundle.main.url(forResource: "Bank", withExtension: "json", subdirectory: "Sounds/Instruments")
            else { throw CocoaError(.fileNoSuchFile) }
            patches = try JSONDecoder().decode([String: Patch].self, from: Data(contentsOf: url))
        }
        guard let patch = patches?[piece.rawValue], !patch.zones.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        let target = pitch + patch.transpose
        let percussion = patch.zones[0].root == nil
        let take = percussion ? counters[piece, default: 0] % patch.zones.count : 0
        if percussion { counters[piece, default: 0] += 1 }
        let key = Key(instrument: piece, pitch: percussion ? 0 : target, take: take, gateFrames: explicitGate.map { Int($0 * rate) })
        if let cached = voices[key] { return cached }
        let zones = (64...77).contains(pitch) ? patch.zones : patch.zones + (patch.extensions ?? [])
        let zone = percussion ? patch.zones[take] : zones.min {
            abs(($0.root ?? target) - target) < abs(($1.root ?? target) - target)
        }!
        guard let url = Bundle.main.url(forResource: zone.file, withExtension: nil, subdirectory: "Sounds/Instruments")
        else { throw CocoaError(.fileNoSuchFile) }
        let buffer = try Self.buffer(at: url)
        let input = buffer.floatChannelData![0]
        let length = Int(buffer.frameLength)
        let ratio = pow(2.0, Double(target - (zone.root ?? target)) / 12.0)
        let gate = explicitGate ?? 0.60
        let release = explicitGate == nil ? patch.release : min(patch.release ?? 0.06, gate * 0.16)
        let loopStart = zone.loopStart ?? 0
        let loopEnd = zone.loopEnd ?? 0
        let loops = explicitGate != nil && instrument.holdsTone && loopEnd > loopStart && loopEnd + 1102 < length
        var frames = Int(ceil(Double(length) / ratio))
        if let release {
            let requested = Int((gate + release) * rate)
            frames = loops ? requested : min(frames, requested)
        }
        var samples = [Float](repeating: 0, count: frames)
        for i in samples.indices {
            let cursor = Double(i) * ratio
            var position = cursor
            if loops && cursor >= Double(loopEnd) {
                position = Double(loopStart) + (cursor - Double(loopEnd)).truncatingRemainder(dividingBy: Double(loopEnd - loopStart))
            }
            position = min(Double(length - 1), position)
            let left = Int(position)
            let fraction = Float(position - Double(left))
            var value = input[left] + (input[min(left + 1, length - 1)] - input[left]) * fraction
            if loops && cursor >= Double(loopEnd) && position < Double(loopStart + 1102) {
                let tail = loopEnd + left - loopStart
                let other = input[tail] + (input[tail + 1] - input[tail]) * fraction
                let weight = Float((1 - cos(.pi * (position - Double(loopStart)) / 1102)) / 2)
                value = other + (value - other) * weight
            }
            if let release, Double(i) > gate * rate {
                let phase = min(1, (Double(i) / rate - gate) / release)
                value *= Float(pow((1 + cos(.pi * phase)) / 2, 1.3))
            }
            samples[i] = value
        }
        if cachedFrames + frames > 6_000_000 {
            voices.removeAll(keepingCapacity: true)
            cachedFrames = 0
        }
        cachedFrames += frames
        voices[key] = samples
        return samples
    }
}
