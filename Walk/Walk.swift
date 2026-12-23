import XCTest

/// Taps through the app the way a person would, while the screen is recorded.
final class Walk: XCTestCase {
    func testWalk() {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-splash", "-aurae.look.motion", "NO"]
        func mark(_ s: String) { print("WALK \(Date().timeIntervalSince1970) \(s)") }
        mark("launch"); app.launch()
        let card = app.descendants(matching: .any).matching(identifier: "hero-card").firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 40)); sleep(4)
        mark("swipe"); card.swipeLeft(); sleep(2)
        mark("open"); app.descendants(matching: .any).matching(identifier: "hero-card").element(boundBy: 1).tap(); sleep(12)
        mark("scroll"); app.swipeUp(); sleep(2); app.swipeDown(); sleep(2)
        mark("close"); app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.092)).tap(); sleep(3)
        mark("home"); XCTAssertTrue(app.descendants(matching: .any)["tab-collection"].exists)
        app.swipeUp(); sleep(2)
        for t in ["search", "notes", "collection", "more"] {
            mark(t); app.descendants(matching: .any)["tab-\(t)"].tap(); sleep(3)
        }
        mark("end")
    }
}
