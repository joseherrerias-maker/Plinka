// Sample the native playback clock at successive video timestamps, even on a busy runner.
@MainActor enum PreviewClock {
    static var position: TimeInterval?
}
extension PlinkaAudio {
    func beginSequence(_ song: Song, time: TimeInterval) throws {
        stop()
        let rendered = try render(song: song)
        soundIntervals = rendered.intervals
        phraseDuration = rendered.duration
        stepSeconds = rendered.stepSeconds
        lastStep = rendered.lastStep
        looping = false
        PreviewClock.position = time
        isPlaying = true
        isPaused = false
        tick()
    }
    func positionSequence(_ time: TimeInterval) {
        PreviewClock.position = time
        tick()
    }
}
