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
    @MainActor private func landscape() {
        XCUIDevice.shared.orientation = .landscapeRight
        Thread.sleep(forTimeInterval:1.1)
    }
    @MainActor func testAGuitar() throws {
        landscape();boot(["--editor-check"])
        let more=app.buttons["expand-guitar"];let tr=app.scrollViews["sound-tray"]
        for _ in 0..<8 {
            if more.exists && more.isHittable && tr.frame.contains(more.frame) {break}
            tr.coordinate(withNormalizedOffset:CGVector(dx:0.73,dy:0.5)).press(forDuration:0.1,thenDragTo:tr.coordinate(withNormalizedOffset:CGVector(dx:0.42,dy:0.5)))
        }
        marker("start-guitar")
        if more.isHittable {more.tap()}
        settle(2.0)
        if app.buttons["variant-violin"].isHittable {app.buttons["variant-violin"].tap()}
        settle(2.0);marker("stop")
    }
    @MainActor func testBCompose() throws {
        landscape();boot(["--orchestra-check"])
        marker("start-compose")
        let animals=app.buttons["Animals"]
        if animals.waitForExistence(timeout:6) {animals.tap()}
        if app.buttons["tile-frog"].isHittable {app.buttons["tile-frog"].tap()}
        let first=app.descendants(matching:.any)["staff-note-0-4"].firstMatch
        if first.exists {
            let size=app.frame.size;let center=first.frame.midX,cy=first.frame.midY
            for (dx,dy) in [(0.14,0.04),(0.25,-0.05)] {
                app.coordinate(withNormalizedOffset:CGVector(dx:min(0.84,center/size.width+dx),dy:min(0.74,cy/size.height+dy))).tap();settle(0.7)
            }
        }
        if app.buttons["Fun"].isHittable {app.buttons["Fun"].tap()}
        settle(2);marker("stop")
    }
    @MainActor func testCExpression() throws {
        landscape();boot(["--note-sound-check"])
        let note=app.descendants(matching:.any)["staff-note-0-4"].firstMatch
        if note.waitForExistence(timeout:7) {
            marker("start-expression")
            for _ in 0..<3 {
                if app.buttons["Sound length, Long"].isHittable {break}
                note.press(forDuration:0.88);settle(0.55)
            }
            for name in ["Big pitch change, Low","Sound length, Long"] {
                if app.buttons[name].isHittable {app.buttons[name].tap();settle(0.6)}
            }
            settle(2);marker("stop")
        }
    }
    @MainActor func testDLibraries() {
        landscape();boot()
        marker("start-home");settle(7);marker("stop")
        boot(["--thumbnail-check"])
        marker("start-saved");settle(6);marker("stop")
    }
}
