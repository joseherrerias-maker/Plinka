import XCTest
final class VisualDriver: XCTestCase {
    @MainActor func testLandscape() {
        let app = XCUIApplication(bundleIdentifier: "com.joseherrerias.plinka")
        XCUIDevice.shared.orientation = .landscapeRight
        app.launchEnvironment = ["DISCOVER": "tablet"]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeRight
        // The parent runner stops the driver as soon as the frames are on disk.
        Thread.sleep(forTimeInterval: 1000)
    }
}
