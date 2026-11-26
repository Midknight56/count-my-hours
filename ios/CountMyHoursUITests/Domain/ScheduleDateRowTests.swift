import XCTest

@MainActor
final class ScheduleDateRowTests: HoursUITestCase {
  func testARowWithNoDateSaysSo() throws {
    let app = readSchedule("S06-without-date")
    try attachWindowScreenshot("Schedule row with no date", of: app, to: self)

    XCTAssertTrue(app.buttons["Type a real date"].exists, "A row with no date should say Type a real date")
    XCTAssertFalse(app.buttons["s06.confirm"].isEnabled)

    tap("Type a real date", in: app)
    tap("common.done", in: app)
    XCTAssertFalse(app.buttons["Type a real date"].exists)
    XCTAssertTrue(app.buttons["s06.confirm"].isEnabled)
    tap("s06.confirm", in: app)
    _ = text("Nov 2", in: app)
  }

  func testARowWithADateShowsIt() throws {
    let app = readSchedule("S06-with-date")
    try attachWindowScreenshot("Schedule row with a date", of: app, to: self)

    XCTAssertFalse(app.buttons["Type a real date"].exists)
    tap("s06.confirm", in: app)
    _ = text("Nov 30", in: app)
  }

  private func readSchedule(_ screen: String) -> XCUIApplication {
    let app = launchHours("-hoursScreen", screen)
    tap("s06.camera", in: app)
    tap("s06.read", in: app)
    let confirm = app.buttons["s06.confirm"]
    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
    for _ in 0..<4 where !confirm.isHittable { app.swipeUp() }
    return app
  }
}
