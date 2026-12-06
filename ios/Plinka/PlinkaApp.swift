import SwiftUI

@main
struct PlinkaApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--release-media") {
                Color.clear.task { await VideoExportSmokeCheck.checkReleaseMedia() }
            } else if ProcessInfo.processInfo.arguments.contains("--check-playback-clock") {
                Color.clear.task { await PlinkaAudio.checkPlaybackClock() }
            } else if ProcessInfo.processInfo.arguments.contains("--check-video-export") ||
                        ProcessInfo.processInfo.arguments.contains("--check-staff-grid") {
                Color.clear.task {
                    await VideoExportSmokeCheck.runIfRequested()
                    StaffGridSmokeCheck.runIfRequested()
                }
            } else { ComposerView() }
            #else
            ComposerView()
            #endif
        }
    }
}
