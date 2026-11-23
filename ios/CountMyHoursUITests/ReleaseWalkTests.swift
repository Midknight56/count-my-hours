import XCTest

@MainActor
final class ReleaseWalkTests: XCTestCase {
  func testTourSetupWeekAndMore() throws {
    let app = XCUIApplication()
    continueAfterFailure = false
    // A fresh data folder each run, so the walk starts at the tour on a used simulator too.
    app.launchArguments = ["-fresh"]
    app.launch()
    let more = app.buttons["tab.more"]

    let skip = app.buttons["Skip"]
    if skip.waitForExistence(timeout: 5) { skip.tap() }

    let rate = app.textFields["s02.rate"]
    XCTAssertTrue(rate.waitForExistence(timeout: 5))
    rate.tap()
    rate.typeText("15")

    let start = app.buttons["s02.start"]
    if !start.isHittable { app.swipeUp() }
    start.tap()
    XCTAssertTrue(app.staticTexts["Week"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["tab.home"].exists)

    more.tap()
    XCTAssertTrue(app.staticTexts["more.title"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Link Google"].exists)
  }
}
