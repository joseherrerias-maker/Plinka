import XCTest

final class InstrumentTrayTests: XCTestCase {
    @MainActor func testFiveExpandableTiles() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")
        app.launchArguments = ["--editor-check"]
        for orientation in [UIDeviceOrientation.portrait, .landscapeRight] {
            XCUIDevice.shared.orientation = orientation
            app.launch()
            let tray = app.scrollViews["sound-tray"]
            XCTAssertTrue(tray.waitForExistence(timeout: 20))
            for (root, choice) in [("piano", "music-box"), ("guitar", "violin"), ("trumpet", "saxophone"),
                                   ("synth", "synth-pad"), ("drums", "kick")] {
                let more = app.buttons["expand-" + root]
                for _ in 0..<12 {
                    if more.isHittable && tray.frame.contains(more.frame) { break }
                    tray.swipeLeft(velocity: .slow)
                }
                more.tap()
                let item = app.buttons["variant-" + choice]
                XCTAssertTrue(item.waitForExistence(timeout: 4))
                let picture = XCTAttachment(screenshot: app.screenshot())
                picture.name = (orientation == .portrait ? "portrait-" : "landscape-") + root
                picture.lifetime = .keepAlways
                add(picture)
                item.tap()
                let primary = app.buttons["tile-" + root]
                XCTAssertFalse(item.exists)
                primary.tap()
                XCTAssertTrue(primary.isSelected)
                more.tap()
                XCTAssertTrue(item.isSelected)
                item.tap()
            }
            app.terminate()
        }
    }
}
