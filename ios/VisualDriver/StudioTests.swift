import XCTest

final class StudioTests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")

    @MainActor private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor func testPlayableLibraryAndEditorTransport() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        app.buttons["Sample Songs"].tap()
        let preview = app.buttons["Preview Frère Jacques"]
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        preview.tap()
        let playing = app.buttons["Stop preview, Frère Jacques"]
        XCTAssertTrue(playing.exists)
        // Observe enough beats to distinguish continued preview from a one-shot sound.
        try await Task.sleep(for: .seconds(6))
        XCTAssertTrue(playing.exists)
        let row = app.buttons.containing(.staticText, identifier: "Frère Jacques").firstMatch
        row.tap()
        let play = app.buttons["Play"]
        XCTAssertTrue(play.waitForExistence(timeout: 8))
        play.tap()
        let pause = app.buttons["Pause"]
        XCTAssertTrue(pause.exists)
        try await Task.sleep(for: .seconds(6))
        pause.tap()
        app.buttons["Resume"].tap()
        app.buttons["Loop"].tap()
        app.buttons["Restart"].tap()
        app.buttons["Stop"].tap()
        XCTAssertTrue(play.isEnabled)
        XCTAssertFalse(app.buttons["Stop"].isEnabled)
        app.buttons["Song menu"].tap()
        let export = app.buttons["Export video"]
        if !export.isHittable { app.scrollViews.firstMatch.swipeUp() }
        export.tap()
        XCTAssertTrue(app.buttons["Create video"].waitForExistence(timeout: 8))
        capture("video-export")
    }

    @MainActor func testPreviewSwitchingRecoveryAndParents() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        let samples = app.buttons["Sample Songs"]
        XCTAssertTrue(samples.waitForExistence(timeout: 15))
        samples.tap()
        let theme = app.buttons["Preview Pluki Theme"]
        XCTAssertTrue(theme.waitForExistence(timeout: 8))
        theme.tap()
        XCTAssertTrue(app.buttons["Stop preview, Pluki Theme"].exists)
        app.buttons["Preview Frère Jacques"].tap()
        XCTAssertTrue(theme.exists)
        XCTAssertTrue(app.buttons["Stop preview, Frère Jacques"].exists)
        app.buttons["Stop preview, Frère Jacques"].tap()
        app.buttons["Done"].tap()
        app.buttons["My Songs"].tap()
        let search = app.textFields["Search my songs"]
        XCTAssertTrue(search.waitForExistence(timeout: 8))
        search.tap()
        search.typeText("UnmatchedSearch")
        XCTAssertTrue(app.staticTexts["No matching songs"].exists || app.staticTexts["No saved songs yet"].exists)
        app.buttons["Clear search"].tap()
        app.buttons["Done"].tap()
        verifyParents()
    }

    @MainActor func testSavedPreviewManagementAndSearch() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["--editor-check"]
        app.launch()
        let menu = app.buttons["Song menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 12))
        menu.tap()
        app.buttons["Save song"].tap()
        let title = " QA " + String(UUID().uuidString.prefix(6))
        let field = app.textFields["save-song-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 6))
        field.tap()
        field.typeText(title)
        app.navigationBars["Save song"].buttons["Save"].tap()
        menu.tap()
        app.buttons["Open song"].tap()
        let search = app.textFields["Search my songs"]
        XCTAssertTrue(search.waitForExistence(timeout: 6))
        search.tap()
        search.typeText(String(title.suffix(6)) + "\n")
        let preview = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Preview ' AND label CONTAINS %@", title)).firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 6))
        preview.tap()
        let active = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Stop preview,'")).firstMatch
        XCTAssertTrue(active.exists)
        let manage = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Manage ' AND label CONTAINS %@", title)).firstMatch
        manage.tap()
        app.buttons["Delete song"].tap()
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(manage.exists)
        manage.tap()
        app.buttons["Delete song"].tap()
        app.alerts.buttons["Delete"].tap()
        XCTAssertFalse(manage.exists)
        XCTAssertFalse(active.exists)
        app.buttons["Done"].tap()
        XCTAssertTrue(menu.exists)
    }

    @MainActor func testParentScreensFromHome() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        verifyParents()
    }

    @MainActor private func verifyParents() {
        let help = app.buttons["Help & About"]
        XCTAssertTrue(help.waitForExistence(timeout: 15))
        help.tap()
        app.buttons["For parents"].tap()
        let prompt = app.staticTexts["parent-prompt"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 8))
        capture("parent-check")
        let tokens = prompt.label.lowercased().split { !$0.isLetter }.map(String.init)
        let words = ["zero","one","two","three","four","five","six","seven","eight","nine"]
        let digits = tokens.compactMap { words.firstIndex(of: $0) }
        XCTAssertEqual(digits.count, 4)
        for digit in digits { app.buttons["parent-digit-\(digit)"].tap() }
        app.buttons["parent-continue"].tap()
        XCTAssertTrue(app.buttons["Import Pluki Project"].waitForExistence(timeout: 10))
        capture("for-parents")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertFalse(app.buttons["Import Pluki Project"].exists)
        XCTAssertFalse(app.images["Pebblesoft Apps"].isHittable && !app.buttons["For parents"].exists)
    }
}

final class ExportPermissionTests: XCTestCase {
    @MainActor func testAuthorizedPhotoSave() {
        let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["--parent-keypad-check"]
        app.launch()
        let save = app.buttons["Save to Photos"]
        XCTAssertTrue(save.waitForExistence(timeout: 90))
        save.tap()
        XCTAssertTrue(app.staticTexts["Your music video is now in Photos."].waitForExistence(timeout: 15))
    }
    @MainActor func testDeniedPhotoSave() {
        let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")
        app.launchArguments = ["--parent-keypad-check"]
        app.launch()
        let save = app.buttons["Save to Photos"]
        XCTAssertTrue(save.waitForExistence(timeout: 90))
        save.tap()
        let message = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Allow Pluki to add videos'")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 10))
    }
}

final class ChildFlowTests: XCTestCase {
    @MainActor func testFirstStickerToPlayback() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")
        app.launch()
        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        XCTAssertTrue(app.buttons["Sample Songs"].waitForExistence(timeout: 15))
        app.buttons["Sample Songs"].tap()
        XCTAssertTrue(app.buttons["Preview Pluki Theme"].waitForExistence(timeout: 6))
        capture("Sample-Songs-accessibility")
        app.buttons["Done"].tap()
        app.buttons["Help & About"].tap()
        capture("Help-About-accessibility")
        app.buttons["Done"].tap()
        app.buttons["home-primary-action"].tap()
        let piano = app.buttons["tile-piano"]
        XCTAssertTrue(piano.waitForExistence(timeout: 10))
        piano.tap()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.53, dy: 0.48)).tap()
        let play = app.buttons["Play"]
        XCTAssertTrue(play.isEnabled)
        play.tap()
        XCTAssertTrue(app.buttons["Pause"].exists)
        capture("Child-playback-accessibility")
    }
}
