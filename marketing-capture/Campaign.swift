import XCTest
final class Campaign: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")
    @MainActor private func shot(_ name: String) throws {
        Thread.sleep(forTimeInterval: 0.38)
        let out = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("PlukiCapture")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let attachment=XCTAttachment(screenshot:XCUIScreen.main.screenshot());attachment.name="Pluki-"+name;attachment.lifetime = .keepAlways;add(attachment)
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: out.appendingPathComponent(name+".png"), options: .atomic)
        let request = out.appendingPathComponent("waiting.txt")
        try name.write(to: request, atomically: true, encoding: .utf8)
        for _ in 0..<40 {
            if !FileManager.default.fileExists(atPath: request.path) {break}
            Thread.sleep(forTimeInterval: 0.16)
        }
    }
    @MainActor private func boot(_ args: [String] = []) {
        if app.state == .runningForeground { XCUIDevice.shared.press(.home) }
        app.launchArguments = args
        app.launch()
        Thread.sleep(forTimeInterval: 2.5)
    }
    @MainActor private func song(_ name: String) -> Bool {
        let row = app.buttons.containing(.staticText, identifier: name).firstMatch
        for _ in 0..<6 {
            if row.exists && row.isHittable { row.tap(); return true }
            app.swipeUp()
        }
        return false
    }
    @MainActor func testAPlayback() throws {
        continueAfterFailure = false
        let tablet = UIDevice.current.userInterfaceIdiom == .pad
        XCUIDevice.shared.orientation = tablet ? .landscapeRight : .portrait
        boot()
        XCTAssertTrue(app.buttons["Make Music"].waitForExistence(timeout:15))
        try shot("08")
        app.buttons["Sample Songs"].tap()
        XCTAssertTrue(app.buttons["Preview Frère Jacques"].waitForExistence(timeout:10))
        try shot("06")
        if song("Sidewalk Stereo") {
            let play = app.buttons["Play"]
            if play.waitForExistence(timeout:8) {
                play.tap()
                try shot("01")
                Thread.sleep(forTimeInterval:0.4)
                try shot("01b")
                if app.buttons["Stop"].isHittable { app.buttons["Stop"].tap() }
            }
        }
    }
    @MainActor func testBEditor() throws {
        boot(["--editor-check"])
        XCTAssertTrue(app.buttons["tile-piano"].waitForExistence(timeout:12))
        app.buttons["tile-piano"].tap()
        
        try shot("03")
        let tray = app.scrollViews["sound-tray"]
        let more = app.buttons["expand-guitar"]
        for _ in 0..<10 {
            if more.exists && more.isHittable && tray.frame.contains(more.frame) {break}
            let start=tray.coordinate(withNormalizedOffset:CGVector(dx:0.73,dy:0.5))
            start.press(forDuration:0.10, thenDragTo:tray.coordinate(withNormalizedOffset:CGVector(dx:0.42,dy:0.5)))
        }
        if more.isHittable {
            more.tap()
            if app.buttons["variant-violin"].waitForExistence(timeout:4) { try shot("02") }
        }
    }
    @MainActor func testCExpression() throws {
        boot(["--note-sound-check"])
        let note=app.descendants(matching:.any)["staff-note-0-4"].firstMatch
        if note.waitForExistence(timeout:10) {
            note.press(forDuration:0.75)
            for name in ["Big pitch change, Low","Small pitch change, Higher","Sound length, Long"] {
                let b=app.buttons[name];if b.isHittable {b.tap()}
            }
            if app.staticTexts["Make your sound"].exists {try shot("04")}
        }
    }
    @MainActor func testDAnimals() throws {
        boot()
        app.buttons["Sample Songs"].tap()
        if song("Chicken Groove") {
            let animals=app.buttons["Animals"]
            if animals.waitForExistence(timeout:8) {
                animals.tap()
                try shot("05")
                app.buttons["Fun"].tap()
                try shot("05b")
            }
        }
    }
    @MainActor func testESaved() throws {
        boot(["--thumbnail-check"])
        let saved=app.buttons.matching(NSPredicate(format:"label BEGINSWITH 'Preview ' AND label CONTAINS 'Moonlit Strings'")).firstMatch
        if saved.waitForExistence(timeout:12) {try shot("07")}
    }
}
