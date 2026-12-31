import XCTest

final class InstrumentTrayTests: XCTestCase {
    @MainActor func testInstalledIconAndHome() {
        let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        XCTAssertTrue(app.buttons["Make Music"].waitForExistence(timeout: 20))
        capture("Pluki-main-menu")
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let icons = springboard.icons.matching(identifier: "Pluki")
        func visibleIcon() -> XCUIElement? {
            icons.allElementsBoundByIndex.first { !$0.frame.isEmpty && $0.isHittable }
        }
        // A fresh SE can put the app on a later page and expose offscreen duplicates.
        for _ in 0..<3 {
            if visibleIcon() != nil { break }
            springboard.swipeRight()
        }
        for _ in 0..<5 {
            if visibleIcon() != nil { break }
            springboard.swipeLeft()
        }
        guard let icon = visibleIcon() else { XCTFail("No visible installed Pluki icon"); return }
        capture("Pluki-installed-Home-Screen")
        icon.tap()
        XCTAssertTrue(app.buttons["Make Music"].waitForExistence(timeout: 12))
    }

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

    @MainActor func testMakeYourSound() {
        let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")
        app.launchArguments = ["--note-sound-check"]
        for orientation in [UIDeviceOrientation.portrait, .landscapeRight] {
            XCUIDevice.shared.orientation = orientation
            app.launch()
            let sticker = app.descendants(matching: .any)["staff-note-0-4"].firstMatch
            XCTAssertTrue(sticker.waitForExistence(timeout: 20))
            sticker.press(forDuration: 0.75)
            XCTAssertTrue(app.staticTexts["Make your sound"].waitForExistence(timeout: 5))
            let menu = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            menu.name = orientation == .portrait ? "Make-your-sound-portrait" : "Make-your-sound-landscape"
            menu.lifetime = .keepAlways
            add(menu)
            if orientation == .portrait {
                for choice in ["Big pitch change, Low", "Small pitch change, Higher", "Sound length, Long"] {
                    let button = app.buttons[choice]
                    button.tap()
                    XCTAssertTrue(button.isSelected)
                }
                capture("Panel-combined-settings")
                app.buttons["Use for next notes"].tap()
                app.buttons["Reset next notes"].tap()
                app.buttons["Reset sound"].tap()
                XCTAssertTrue(app.buttons["Small pitch change, Original"].isSelected)
            }
            app.buttons["Done"].tap()
            XCTAssertFalse(app.staticTexts["Make your sound"].exists)
            app.terminate()
        }
    }

    @MainActor private func capture(_ name: String) {
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    @MainActor func testIndicatorComposition() {
        let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")
        app.launchArguments = ["--indicator-check"]
        for orientation in [UIDeviceOrientation.portrait, .landscapeRight] {
            XCUIDevice.shared.orientation = orientation
            app.launch()
            XCTAssertTrue(app.descendants(matching: .any)["staff-note-0-4"].firstMatch.waitForExistence(timeout: 20))
            let mode = orientation == .portrait ? "portrait" : "landscape"
            capture("Indicators-" + mode)
            app.buttons["Play"].tap()
            capture("Playback-A-" + mode)
            Thread.sleep(forTimeInterval: 0.28)
            capture("Playback-B-" + mode)
            app.buttons["Pause"].tap()
            XCTAssertTrue(app.buttons["Resume"].exists)
            app.terminate()
        }
    }

    @MainActor func testOrchestra() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")
        app.launchArguments = ["--orchestra-check"]
        for orientation in [UIDeviceOrientation.portrait, .landscapeRight] {
            XCUIDevice.shared.orientation = orientation
            app.launch()
            for (id, pitched) in [("staff-note-0-4", false), ("staff-note-1-5", true)] {
                let note = app.descendants(matching: .any)[id].firstMatch
                XCTAssertTrue(note.waitForExistence(timeout: 15))
                note.press(forDuration: 0.75)
                XCTAssertTrue(app.staticTexts["Make your sound"].waitForExistence(timeout: 5))
                XCTAssertEqual(app.buttons["Big pitch change, Low"].exists, pitched)
                XCTAssertEqual(app.buttons["Small pitch change, Higher"].exists, pitched)
                app.buttons["Sound length, Short"].tap()
                XCTAssertTrue(app.buttons["Sound length, Short"].isSelected)
                app.buttons["Done"].tap()
            }
            app.buttons["Fun"].tap()
            let tray = app.scrollViews["sound-tray"]
            let robot = app.buttons["tile-robot"]
            for _ in 0..<12 {
                if robot.exists && tray.frame.contains(robot.frame) { break }
                tray.swipeLeft()
            }
            XCTAssertTrue(robot.isHittable)
            robot.tap()
            XCTAssertTrue(robot.isSelected)
            capture(orientation == .portrait ? "Orchestra-portrait" : "Orchestra-landscape")
            app.terminate()
        }
    }

    @MainActor func testEditorSongTitle() throws {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")
        app.launchArguments = ["--editor-check"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        defer { app.terminate() }
        let title = app.buttons["editor-song-title"]
        let menu = app.buttons["Song menu"]
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        XCTAssertEqual(title.label, "Pluki Theme")
        XCTAssertTrue(title.isHittable)
        app.buttons["Play"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Pluki Theme")
        capture("Song-title-playing")
        title.tap()
        let field = app.textFields["rename-song-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "Pluki Theme")
        app.navigationBars["Rename song"].buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Pluki Theme")
        app.buttons["Stop"].tap()
        title.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(" with a long piano and xylophone ending")
        let name = try XCTUnwrap(field.value as? String)
        XCTAssertTrue(name.contains("xylophone"))
        app.navigationBars["Rename song"].buttons["Done"].tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        for orientation in [UIDeviceOrientation.portrait, .landscapeRight] {
            XCUIDevice.shared.orientation = orientation
            XCTAssertEqual(title.label, name)
            XCTAssertTrue(title.isHittable && menu.isHittable && app.buttons["Play"].isHittable)
            XCTAssertGreaterThanOrEqual(title.frame.height, 43)
            XCTAssertTrue(app.frame.contains(title.frame))
            XCTAssertFalse(title.frame.intersects(app.buttons["Undo"].frame))
            capture(orientation == .portrait ? "Song-title-portrait" : "Song-title-landscape")
        }
        menu.tap()
        let rename = app.buttons["rename-song"]
        XCTAssertTrue(rename.waitForExistence(timeout: 5))
        XCTAssertTrue(rename.label.contains(name))
    }

    @MainActor func testSpaceAdventureChallenge() throws {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        defer { app.terminate() }
        let samples = app.buttons["Sample Songs"]
        XCTAssertTrue(samples.waitForExistence(timeout: 20))
        samples.tap()
        let theme = app.buttons["open-song-pluki-theme"]
        XCTAssertTrue(theme.waitForExistence(timeout: 10))
        XCTAssertTrue(theme.isHittable)
        let space = app.buttons["open-song-pluki-space-adventure"]
        XCTAssertFalse(space.exists && space.isHittable)
        capture("Sample-songs-first")
        // The challenge rows load lazily. Scroll within the sheet on both phone and tablet.
        let list = app.scrollViews.containing(.button, identifier: "open-song-pluki-theme").firstMatch
        XCTAssertTrue(list.exists)
        let bounds = list.frame
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(CGVector(dx: bounds.midX, dy: bounds.minY + bounds.height * 0.82))
        let end = origin.withOffset(CGVector(dx: bounds.midX, dy: bounds.minY + bounds.height * 0.32))
        for _ in 0..<14 {
            if space.exists && space.isHittable && space.frame.maxY <= bounds.maxY { break }
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(space.isHittable)
        XCTAssertTrue(space.label.contains("robot stickers"))
        capture("Musical-challenges")
        let name = "Pluki’s Space Adventure"
        app.buttons["Preview " + name].tap()
        let stop = app.buttons["Stop preview, " + name]
        XCTAssertTrue(stop.waitForExistence(timeout: 8))
        stop.tap()
        space.tap()
        let title = app.buttons["editor-song-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertEqual(title.label, name)
        app.buttons["Song menu"].tap()
        let hint = app.descendants(matching: .any)["song-challenge"]
        XCTAssertTrue(hint.waitForExistence(timeout: 8))
        XCTAssertTrue(hint.label.contains("robot stickers"))
        capture("Space-adventure-reminder")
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
