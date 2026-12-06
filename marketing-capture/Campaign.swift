import XCTest
final class Campaign: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")
    @MainActor private func marker(_ name: String) {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("PlukiFilm")
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try! name.write(to: folder.appendingPathComponent("waiting.txt"), atomically:true, encoding:.utf8)
        for _ in 0..<100 {
            if !FileManager.default.fileExists(atPath:folder.appendingPathComponent("waiting.txt").path) {return}
            Thread.sleep(forTimeInterval:0.1)
        }
    }
    @MainActor private func settle(_ t: Double) {Thread.sleep(forTimeInterval:t)}
    @MainActor private func boot(_ args: [String] = []) {
        app.terminate()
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
    @MainActor func testMotion() throws {
        continueAfterFailure=false
        let tablet=UIDevice.current.userInterfaceIdiom == .pad
        XCUIDevice.shared.orientation=tablet ? .landscapeRight : .portrait
        boot()
        XCTAssertTrue(app.buttons["Make Music"].waitForExistence(timeout:15))
        marker("start-home");settle(6);marker("stop")
        app.buttons["Sample Songs"].tap()
        XCTAssertTrue(app.buttons["Preview Frère Jacques"].waitForExistence(timeout:10))
        marker("start-library");settle(2);app.swipeUp();settle(3);marker("stop")
        XCTAssertTrue(song("Sidewalk Stereo"))
        let play=app.buttons["Play"]
        XCTAssertTrue(play.waitForExistence(timeout:8))
        marker("start-playback");settle(0.65);play.tap();settle(12);marker("stop")
        boot(["--note-sound-check"])
        let note=app.descendants(matching:.any)["staff-note-0-4"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout:10))
        marker("start-expression");note.press(forDuration:0.75);settle(1)
        app.buttons["Big pitch change, Low"].tap();settle(0.6);app.buttons["Sound length, Long"].tap()
        settle(3.2);marker("stop")
        boot(["--editor-check"])
        let more=app.buttons["expand-guitar"];let tray=app.scrollViews["sound-tray"]
        for _ in 0..<10 {
            if more.exists && more.isHittable && tray.frame.contains(more.frame) {break}
            let start=tray.coordinate(withNormalizedOffset:CGVector(dx:0.73,dy:0.5))
            start.press(forDuration:0.1,thenDragTo:tray.coordinate(withNormalizedOffset:CGVector(dx:0.42,dy:0.5)))
        }
        marker("start-guitar");more.tap();settle(2.2);app.buttons["variant-violin"].tap();settle(1);marker("stop")
        boot(["--orchestra-check"])
        let first=app.descendants(matching:.any)["staff-note-0-4"].firstMatch
        XCTAssertTrue(app.buttons["Animals"].waitForExistence(timeout:8))
        marker("start-compose");app.buttons["Animals"].tap();settle(0.4)
        let frog=app.buttons["tile-frog"]
        if frog.isHittable {frog.tap()}
        if first.exists {
            let size=app.frame.size
            let center=first.frame.midX, cy=first.frame.midY
            for (dx,dy) in [(0.16,0.05),(0.31,-0.025)] {
                app.coordinate(withNormalizedOffset:CGVector(dx:min(0.84,center/size.width+dx),dy:min(0.78,cy/size.height+dy))).tap()
                settle(0.8)
            }
        }
        app.buttons["Fun"].tap();settle(1.6);marker("stop")
        boot(["--thumbnail-check"])
        marker("start-saved");settle(5);marker("stop")
    }
}
