import XCTest

final class InstrumentTrayTests: XCTestCase {
    @MainActor func testSavedSongThumbnailsAndPreview() {
        let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["--thumbnail-check"]
        app.launch()
        let preview = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Preview ' AND label CONTAINS 'Moonlit Strings'")).firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "My-Songs-Violin-and-Kick"
        shot.lifetime = .keepAlways
        add(shot)
        preview.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Stop preview,'")).firstMatch.exists)
    }

    @MainActor func testTrayOverview() {
        let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")
        app.launchArguments = ["--editor-check"]
        for orientation in [UIDeviceOrientation.portrait, .landscapeRight] {
            XCUIDevice.shared.orientation = orientation
            app.launch()
            XCTAssertTrue(app.buttons["tile-piano"].waitForExistence(timeout: 20))
            for category in ["Instruments", "Animals", "Fun"] {
                app.buttons[category].tap()
                let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                image.name = (orientation == .portrait ? "portrait-" : "landscape-") + category
                image.lifetime = .keepAlways
                add(image)
            }
            app.terminate()
        }
    }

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
                    let towardLeft = !more.exists || more.frame.midX > tray.frame.midX
                    let start = tray.coordinate(withNormalizedOffset: CGVector(dx: towardLeft ? 0.72 : 0.35, dy: 0.5))
                    let end = tray.coordinate(withNormalizedOffset: CGVector(dx: towardLeft ? 0.40 : 0.67, dy: 0.5))
                    start.press(forDuration: 0.1, thenDragTo: end)
                }
                more.tap()
                let item = app.buttons["variant-" + choice]
                XCTAssertTrue(item.waitForExistence(timeout: 4))
                let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                picture.name = (orientation == .portrait ? "portrait-" : "landscape-") + root
                picture.lifetime = .keepAlways
                add(picture)
                item.tap()
                let primary = app.buttons["tile-" + root]
                XCTAssertTrue(item.waitForNonExistence(timeout: 5))
                primary.tap()
                XCTAssertTrue(primary.isSelected)
                more.tap()
                XCTAssertTrue(item.waitForExistence(timeout: 4))
                XCTAssertTrue(item.isSelected)
                item.tap()
            }
            app.terminate()
        }
    }
}
