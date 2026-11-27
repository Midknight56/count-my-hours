import XCTest

@MainActor
class HoursUITestCase: XCTestCase {
  func launchHours(today: String = "2026-11-02", _ flags: String...) -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel", "-screen", "S2", "-AppleLocale", "en_US",
                           "-hoursToday", today] + flags
    largestText(app)
    app.launch()
    return app
  }

  /// The largest text walk: TEST_RUNNER_LARGEST_TEXT=1 on xcodebuild.
  func largestText(_ app: XCUIApplication) {
    if ProcessInfo.processInfo.environment["LARGEST_TEXT"] == "1" {
      app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    }
  }

  func text(_ id: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
    let element = app.staticTexts[id].firstMatch
    XCTAssertTrue(element.waitForExistence(timeout: 4), id, file: file, line: line)
    return element
  }

  func tap(_ id: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
    let button = app.buttons[id].firstMatch
    XCTAssertTrue(button.waitForExistence(timeout: 4), id, file: file, line: line)
    for _ in 0..<4 where !button.isHittable { app.swipeUp() }
    XCTAssertTrue(button.isHittable, id, file: file, line: line)
    button.tap()
  }

  func enter(_ value: String, in id: String, using app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
    let field = app.textFields[id].exists ? app.textFields[id] : app.textViews[id]
    XCTAssertTrue(field.waitForExistence(timeout: 4), id, file: file, line: line)
    for _ in 0..<4 where !field.isHittable { app.swipeUp() }
    field.tap()
    field.typeText(value)
  }

  func capture(_ name: String) {
    let app = XCUIApplication()
    let labels = app.staticTexts.allElementsBoundByIndex.map(\.label)
      + app.buttons.allElementsBoundByIndex.map(\.label)
    let ranges = labels.filter { $0.contains(/\d\s+[-–—]\s+\d/) }
    let timestamps = labels.filter { $0.contains(/\d{4}-\d{2}-\d{2}/) }
    XCTAssertTrue(ranges.isEmpty, "\(name) shows dashed ranges \(ranges)")
    XCTAssertTrue(timestamps.isEmpty, "\(name) shows raw timestamps \(timestamps)")
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}

@MainActor
final class HoursScreenTests: HoursUITestCase {
  func testS02SetupRunsOnce() {
    show("S02-first", title: "Set up your hours", checks: ["Over 40 hours a week at 1.5 times"])
    show("S02-complete", title: "Week", checks: ["No shifts logged this week."])
  }

  func testS02RoundingChoicesUseSourceWords() {
    let app = show("S02-first", title: "Set up your hours", checks: [])
    tap("s02.rounding", in: app)
    for choice in ["No rounding", "nearest 5 minutes", "one-tenth", "quarter of an hour"] {
      XCTAssertTrue(app.buttons[choice].waitForExistence(timeout: 4), choice)
    }
    capture("S02-rounding")
  }

  func testS03Week() {
    show("S03-empty", title: "Week", checks: ["No shifts logged this week."])
    let logged = show("S03-logged", title: "Week", checks: ["Hours this week", "Hours this pay period", "Next pay period starts"])
    assertShiftRow(in: logged)
    XCTAssertEqual(text("s03.next_period_start.value", in: logged).label, "Nov 16")
    show("S03-short", title: "Week", checks: ["Hours this week", "Next pay period starts"])
  }

  func testS04AddShift() {
    // With no device model the line field still shows, and a common line is read by rules.
    let noModel = show("S04-no-model", title: "Add shift", checks: ["Start", "End"], extra: ["-modelMissing"])
    XCTAssertTrue(noModel.buttons["s04.read"].isEnabled, "a rules line reads with no model")
    tap("s04.read", in: noModel)
    _ = text("Read by rules", in: noModel)
    XCTAssertFalse(noModel.staticTexts["Pick the date and times."].exists)
    let proposal = show("S04-proposal", title: "Add shift", checks: ["Start", "End", "Read by rules"])
    XCTAssertTrue(proposal.descendants(matching: .any)["s04.break"].firstMatch.exists)
    show("S04-refused", title: "Add shift", checks: ["Could not read that line. Pick the times by hand."])
  }

  /// iPhone has no device model that reads pictures and F2 never goes to the cloud, so S06 says to type the shifts
  /// and still lists planned shifts.
  func testS06SchedulePhoto() {
    let planned = show("S06-planned", title: "Schedule",
                       checks: ["Type the shifts on this device.", "Planned"])
    XCTAssertTrue(planned.buttons["s06.type"].exists)
    XCTAssertTrue(planned.buttons["s06.edit"].exists)
    XCTAssertFalse(planned.buttons["s06.camera"].exists, "no photo pick without a model that reads it")
    tap("s06.worked", in: planned)
    XCTAssertTrue(planned.buttons["s06.worked"].waitForNonExistence(timeout: 4))
  }

  func testS05Shift() {
    let logged = show("S05-logged", title: "Shift", checks: ["Logged", "Entered at", "No edits yet."])
    XCTAssertEqual(text("s05.date.value", in: logged).label, "Nov 9")
    XCTAssertEqual(text("s05.start.value", in: logged).label, "9:00 AM")
    XCTAssertEqual(text("s05.end.value", in: logged).label, "5:30 PM")
    XCTAssertEqual(text("s05.entered.value", in: logged).label, "Nov 9, 6:00 PM")
    let edited = show("S05-edited", title: "Shift", checks: ["Edited", "History"])
    XCTAssertEqual(text("s11.col_changed.value", in: edited).label, "Nov 10, 6:00 PM")
  }

  func testS07PayStubs() {
    show("S07-open", title: "Pay stubs", checks: ["Open", "Nov 2 to Nov 15"])
    show("S07-match", title: "Pay stubs", checks: ["Match"])
    show("S07-gap", title: "Pay stubs", checks: ["Gap"])
  }

  func testS08StubCheck() {
    show("S08-no-model", title: "Stub check", checks: ["Type the fields from your stub."], extra: ["-modelMissing"])
    let app = show("S08-blank", title: "Stub check", checks: ["Regular 32 hours"])
    XCTAssertEqual(app.textFields["s08.gross"].placeholderValue, "Blank")
  }

  func testS09Verdict() {
    show("S09-match", title: "Verdict", checks: ["Match.", "Nov 2 to Nov 15", "Week of Nov 2", "Week of Nov 9"])
    // As on web and the board: the stub's gross pay row, and the rounding line even with no rounding.
    let short = show("S09-short", title: "Verdict", checks: ["Paid 32 h. You logged 35.5 h. $52.50 short.", "Stub gross pay",
                                                             "With 0 min rounding: 35.5 h, $532.50."])
    XCTAssertEqual(short.staticTexts["s09.gross.value"].label, "$480.00")
    short.terminate()
    show("S09-over", title: "Verdict", checks: ["Paid 39 h. You logged 35.5 h. $52.50 over."])
    show("S09-cannot-tell", title: "Verdict", checks: ["Cannot tell."])
    show("S09-rounding", title: "Verdict", checks: ["With 6 min rounding: 35.5 h, $532.50. (one-tenth)"],
         extra: ["-hoursRounding", "6"])
  }

  func testS10WritesWithoutAnEmployer() throws {
    let app = launchHours("-offline", "-hoursScreen", "S10-no-employer")
    tap("s10.write", in: app)
    let body = text("s10.rendered_body", in: app).label
    try attachWindowScreenshot("S10-written-without-employer", of: app, to: self)
    continueAfterFailure = true
    XCTAssertTrue(body.hasPrefix("Hello, could you please check my hours"), body)
    XCTAssertTrue(app.buttons["s10.copy"].isEnabled)
    XCTAssertTrue(app.buttons["s10.share"].isEnabled)
  }

  func testS10SlotsBlockActions() {
    let app = show("S10-unfilled", title: "Note to payroll", checks: ["Fill every blank before you copy or share."])
    XCTAssertFalse(app.buttons["s10.copy"].isEnabled)
    XCTAssertFalse(app.buttons["s10.share"].isEnabled)
    XCTAssertFalse(app.buttons["s10.mark_sent"].isEnabled)
    let body = text("s10.rendered_body", in: app).label
    XCTAssertFalse(body.contains("{{"))
    for label in ["Employer name", "Pay period", "Hours logged", "Hours paid", "Hours difference", "Pay difference", "Your name"] {
      XCTAssertTrue(body.contains(label), label)
    }
    tap("s10.edit", in: app)
    let field = app.textFields["s10.slot_employer"]
    XCTAssertTrue(field.exists)
    XCTAssertEqual(field.placeholderValue, "Blank")
    XCTAssertFalse(app.textViews.allElementsBoundByIndex.contains { ($0.value as? String)?.contains("{{") == true })
    capture("S10-unfilled-edit")
    tap("common.cancel", in: app)
    tap("common.back", in: app)
    tap("common.back", in: app)
    tap("tab.record", in: app)
    XCTAssertTrue(app.buttons["s11.pdf"].exists)
    XCTAssertFalse(app.buttons["s11.pdf"].isEnabled)
  }

  func testS11Record() {
    show("S11-empty", title: "Record", checks: ["No shifts in your record yet."])
    let app = show("S11-list", title: "Record", checks: ["Entered at"])
    assertShiftRow(in: app)
    XCTAssertEqual(text("s11.col_entered.value", in: app).label, "Nov 9, 6:00 PM")
  }

  func testS12Rules() {
    show("S12-pack", title: "Rules", checks: ["Rule in use", "Over 40 hours a week at 1.5 times", "Read on Nov 22"])
    show("S12-cards", title: "Rules", checks: ["Rules from your pages", "Keep a copy of the hours you worked."])
  }

  private func assertShiftRow(in app: XCUIApplication) {
    let row = app.buttons["shift.demo-shift"]
    XCTAssertTrue(row.exists)
    XCTAssertTrue(row.label.contains("Nov 9"))
    XCTAssertTrue(row.label.contains("9:00 AM to 5:30 PM"))
  }

  @discardableResult
  private func show(_ state: String, title: String, checks: [String], extra: [String] = [],
                    file: StaticString = #filePath, line: UInt = #line) -> XCUIApplication {
    let app = XCUIApplication()
    continueAfterFailure = false
    app.launchArguments = ["-fresh", "-fakeModel", "-screen", "S2", "-AppleLocale", "en_US",
                           "-hoursToday", "2026-11-09", "-hoursScreen", state] + extra
    largestText(app)
    app.launch()
    _ = text(title, in: app, file: file, line: line)
    // Any element: at the largest text a picker's name is on the picker, not on a separate text.
    for check in checks {
      XCTAssertTrue(app.descendants(matching: .any)[check].firstMatch.waitForExistence(timeout: 4), check, file: file, line: line)
    }
    let strict = continueAfterFailure
    continueAfterFailure = true
    capture(state)
    continueAfterFailure = strict
    return app
  }
}
