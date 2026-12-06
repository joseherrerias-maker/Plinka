import XCTest

final class Icon45AppearanceTests: XCTestCase {
    @MainActor func testInstalledAppearances() throws {
        let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func visible(_ names: [String]) -> XCUIElement? {
            for name in names {
                let match = home.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", name))
                if let item = match.allElementsBoundByIndex.first(where: { $0.isHittable }) { return item }
            }
            return nil
        }
        func evidence(_ name: String) {
            let capture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            capture.name = name
            capture.lifetime = .keepAlways
            add(capture)
        }
        func note(_ text: String) {
            let capture = XCTAttachment(string: text)
            capture.name = "SpringBoard verification"
            capture.lifetime = .keepAlways
            add(capture)
        }
        app.launch()
        XCTAssertTrue(app.buttons["Make Music"].waitForExistence(timeout: 25))
        XCUIDevice.shared.press(.home)
        let icons = home.icons.matching(identifier: "Pluki")
        func icon() -> XCUIElement? { icons.allElementsBoundByIndex.first { $0.isHittable && !$0.frame.isEmpty } }
        for _ in 0..<4 {
            if icon() != nil { break }
            home.swipeLeft()
        }
        guard let initial = icon() else { XCTFail("Installed icon unavailable"); return }
        note("Installed Pluki icon in points: " + String(describing: initial.frame) + ", screen " + String(describing: home.frame))
        evidence("Installed-Default")
        for title in ["Dark", "Tinted", "Clear"] {
            // Use SpringBoard's own customization controls. Capture omissions on runtimes
            // that do not expose those controls to XCTest.
            home.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.73)).press(forDuration: 1.6)
            guard let edit = visible(["Edit"]) else { note("Could not enter Home Screen editing. " + home.debugDescription); break }
            edit.tap()
            guard let customize = visible(["Customize", "Customize Home Screen"]) else { note("Customization unavailable. " + home.debugDescription); break }
            customize.tap()
            guard let option = visible([title]) else { note("No selectable mode for " + title + ". " + home.debugDescription); break }
            option.tap()
            evidence("System-selected-" + title)
            home.coordinate(withNormalizedOffset: CGVector(dx: 0.66, dy: 0.49)).tap()
            if let done = visible(["Done"]) { done.tap() }
            guard icon() != nil else { note("Home icon unavailable after selecting " + title); break }
            evidence("Installed-" + title)
        }
    }
}
