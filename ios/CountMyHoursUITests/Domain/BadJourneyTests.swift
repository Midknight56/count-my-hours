import XCTest

@MainActor
final class BadJourneyTests: HoursUITestCase {
  func testNoTimesAndNoModelFallBackToPickers() {
    let app = launchHours("-hoursSeed")
    tap("s03.add_shift", in: app)
    enter("Worked a shift", in: "s04.line", using: app)
    tap("s04.read", in: app)
    _ = text("Could not read that line. Pick the times by hand.", in: app)
    XCTAssertTrue(app.datePickers["s04.start"].exists)

    app.terminate()
    let missing = launchHours("-hoursSeed", "-modelMissing")
    tap("s03.add_shift", in: missing)
    // No model: a line the rules cannot read says so plainly, and the pickers stay.
    enter("Worked a shift", in: "s04.line", using: missing)
    tap("s04.read", in: missing)
    _ = text("Could not read that line. Pick the times by hand.", in: missing)
    XCTAssertTrue(missing.datePickers["s04.start"].exists)
  }

  func testOfflineRulesWaitAndNoteUsesTheTemplate() {
    let app = launchHours("-offline", "-hoursSeed", "-hoursScreen", "S12-pack")
    tap("s12.add", in: app)
    enter("Keep a copy of the hours you worked.", in: "s12.page", using: app)
    tap("s12.read", in: app)
    // The send sheet shows the exact page first; a queued page may go while offline.
    XCTAssertTrue(app.buttons["up.send"].waitForExistence(timeout: 4))
    capture("S12-send-sheet")
    tap("up.send", in: app)
    _ = text("Saved until you are online.", in: app)
    capture("S12-queued")

    app.terminate()
    let note = launchHours("-offline", "-hoursScreen", "S10-offline")
    tap("s10.write", in: note)
    let rendered = text("s10.rendered_body", in: note)
    XCTAssertTrue(rendered.label.hasPrefix("Hello Payroll, could you please check my hours"))
  }

  /// Online, a page waiting on the cloud says so; the no signal words are only for offline.
  func testAPageWaitingOnlineSaysItWaitsForTheCloud() {
    let app = launchHours("-hoursSeed", "-hoursScreen", "S12-waiting")
    tap("s12.add", in: app)
    enter("Keep a copy of the hours you worked.", in: "s12.page", using: app)
    tap("s12.read", in: app)
    XCTAssertTrue(app.buttons["up.send"].waitForExistence(timeout: 4))
    tap("up.send", in: app)
    XCTAssertTrue(app.staticTexts["Waiting for the cloud."].waitForExistence(timeout: 5), "no waiting line while online")
    XCTAssertFalse(app.staticTexts["Saved until you are online."].exists)
  }

  func testWeeklyOvertimeStartsAfterFortyHours() {
    let at = launchHours("-hoursScreen", "S09-forty")
    XCTAssertEqual(text("s09.overtime-value", in: at).label, "0")
    at.terminate()
    let over = launchHours("-hoursScreen", "S09-forty-plus")
    XCTAssertEqual(text("s09.overtime-value", in: over).label, "0.25")
  }
}
