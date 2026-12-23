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
        // By position, not by lookup: a lookup would also walk through the web pages loading behind the app.
        func tab(_ i: Int) { app.coordinate(withNormalizedOffset: CGVector(dx: 0.14 + 0.18 * Double(i), dy: 0.925)).tap() }
        for (i, t) in ["home", "search", "notes", "shelf", "more"].enumerated() where i > 0 {
            mark(t); tab(i); sleep(4)
        }
        mark("home"); tab(0); sleep(3)
        mark("homescroll"); app.swipeUp(); sleep(4)
        mark("end")
    }
}
