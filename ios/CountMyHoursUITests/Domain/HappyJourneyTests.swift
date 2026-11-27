import XCTest

@MainActor
final class HappyJourneyTests: HoursUITestCase {
  func testTwoWeeksToPayStubNoteAndExport() {
    let app = launchHours(today: "2026-12-14")
    _ = text("Set up your hours", in: app)
    enter("15", in: "s02.rate", using: app)
    tap("s02.period", in: app)
    tap("Every 2 weeks", in: app)
    enter("Alex", in: "s02.own_name", using: app)
    enter("Payroll", in: "s02.employer_name", using: app)
    tap("s02.start", in: app)
    _ = text("Week", in: app)

    for line in ["2026-11-02 09:00 to 18:00", "2026-11-03 09:00 to 18:00",
                 "2026-11-09 09:00 to 18:00", "2026-11-10 09:00 to 17:30"] {
      tap("s03.add_shift", in: app)
      enter(line, in: "s04.line", using: app)
      tap("s04.read", in: app)
      tap("s04.save", in: app)
    }
    XCTAssertEqual(text("s03.week_total", in: app).label, "17.5")
    XCTAssertEqual(text("s03.next_period_start.value", in: app).label, "Nov 16")

    tap("s03.check_stub", in: app)
    tap("s08.paste", in: app)
    enter("2026-11-02 to 2026-11-15. Regular 32 hours. Overtime 0 hours.", in: "s08.paste_label", using: app)
    tap("s08.read", in: app)
    _ = text("Regular 32 hours", in: app)
    tap("s08.check", in: app)
    _ = text("Paid 32 h. You logged 35.5 h. $52.50 short.", in: app)
    tap("s09.note", in: app)
    tap("s10.write", in: app)
    _ = text("Hours for Nov 2 to Nov 15", in: app)
    let body = app.staticTexts["s10.rendered_body"]
    XCTAssertTrue(body.exists)
    XCTAssertTrue(body.label.contains("Nov 2 to Nov 15"))
    XCTAssertTrue(body.label.contains("$52.50"))
    XCTAssertTrue(app.buttons["s10.copy"].isEnabled)
    capture("S10-ready")

    tap("common.back", in: app)
    tap("common.back", in: app)
    tap("tab.record", in: app)
    tap("s11.csv", in: app)
    XCTAssertTrue(app.buttons["s11.export_ready"].waitForExistence(timeout: 5))
    capture("S11-export")
    tap("s11.pdf", in: app)
    XCTAssertTrue(app.buttons["s11.export_ready"].waitForExistence(timeout: 5))
  }
}
