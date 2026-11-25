import XCTest

/// The largest text walk faults of 24 Nov 2026, each at AccessibilityXXXL on the test phone.
@MainActor
final class LargeTextWalkTests: HoursUITestCase {
  private func launchLarge(_ flags: String...) -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel", "-screen", "S2", "-AppleLocale", "en_US", "-hoursToday", "2026-11-09",
                           "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] + flags
    app.launch()
    return app
  }

  /// With the number pad up, the setup form still scrolls to its next control: the pinned bar does not take the space.
  func testSetupFormReachesThePayPeriodWithTheKeypadUp() {
    let app = launchLarge()
    enter("15", in: "s02.rate", using: app)
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4))
    tap("s02.period", in: app)
  }

  /// Every tab shows its whole word.
  func testEveryTabWordIsWhole() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    // The tab layout scene reports each label's frame and whole word; here at the phone's full width.
    app.launchArguments = ["-fresh", "-offline", "-fakeModel", "-uiTest", "tabLayout", "-screen", "S19", "-AppleLanguages", "(en)",
                           "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    app.launch()
    for id in ["tab.home", "tab.stubs", "tab.record", "tab.more"] {
      let tab = app.buttons[id]
      XCTAssertTrue(tab.waitForExistence(timeout: 4), id)
      let frame = tab.frame
      XCTAssertTrue(app.windows.firstMatch.frame.insetBy(dx: -1, dy: -1).contains(frame), id)
      // The tab reports its label frame and the size of the whole word (debug builds).
      let parts = ((tab.value as? String) ?? "").split(separator: " ").compactMap { Double($0) }
      XCTAssertEqual(parts.count, 6, id)
      if parts.count == 6 { XCTAssertEqual(parts[2], parts[4], accuracy: 1, "\(id) word is cut") }
    }
  }

  /// Two buttons side by side would break their words, so they stack.
  func testButtonPairsStack() {
    let record = launchLarge("-hoursScreen", "S11-list")
    let pdf = record.buttons["s11.pdf"], csv = record.buttons["s11.csv"]
    XCTAssertTrue(pdf.waitForExistence(timeout: 4))
    XCTAssertLessThanOrEqual(pdf.frame.maxY, csv.frame.minY + 1, "Export PDF over Export CSV")
    record.terminate()

    let note = launchLarge("-hoursScreen", "S10-unfilled")
    let copy = note.buttons["s10.copy"], share = note.buttons["s10.share"]
    XCTAssertTrue(copy.waitForExistence(timeout: 4))
    XCTAssertLessThanOrEqual(copy.frame.maxY, share.frame.minY + 1, "Copy over Share")
  }
}
