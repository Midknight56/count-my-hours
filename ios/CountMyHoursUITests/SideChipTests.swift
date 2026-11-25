import XCTest

@MainActor
final class SideChipTests: HoursUITestCase {
  func testAddShiftShowsDeviceChip() throws {
    let app = launchHours("-hoursScreen", "S04")
    assertNoChip(app)
    enter("2026-11-02: Started at 09:00 and finished at 17:30", in: "s04.line", using: app)
    tap("s04.read", in: app)
    XCTAssertTrue(app.buttons["s04.save"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["s04.source_rules"].exists)
    XCTAssertFalse(app.staticTexts["Could not read that line. Pick the times by hand."].exists)
    try expectChip("On this device", in: app, picture: "S04")
    tap("s04.manual", in: app)
    assertNoChip(app)
  }

  func testSchedulePhotoShowsDeviceChip() throws {
    let app = launchHours("-hoursScreen", "S06-chip")
    assertNoChip(app)
    tap("s06.camera", in: app)
    tap("s06.read", in: app)
    XCTAssertTrue(app.buttons["s06.confirm"].waitForExistence(timeout: 5))
    try expectChip("On this device", in: app, picture: "S06")
  }

  func testStubCheckShowsDeviceChip() throws {
    let app = launchHours("-hoursScreen", "S08")
    assertNoChip(app)
    tap("s08.paste", in: app)
    enter("Regular 32 hours", in: "s08.paste_label", using: app)
    tap("s08.read", in: app)
    _ = text("Regular 32 hours", in: app)
    try expectChip("On this device", in: app, picture: "S08")
  }

  func testPayrollNoteShowsCloudChip() throws {
    let app = launchHours("-hoursScreen", "S10-chip")
    assertNoChip(app)
    tap("s10.write", in: app)
    tap("up.send", in: app)
    _ = text("s10.rendered_body", in: app)
    try expectChip("In the cloud", in: app, picture: "S10")
  }

  func testRulesCardShowsCloudChip() throws {
    let app = launchHours("-hoursScreen", "S12-chip")
    assertNoChip(app)
    tap("s12.add", in: app)
    enter("Keep a copy of the hours you worked.", in: "s12.page", using: app)
    tap("s12.read", in: app)
    tap("up.send", in: app)
    _ = text("Keep a copy of the hours you worked.", in: app)
    try expectChip("In the cloud", in: app, picture: "S12")
  }

  func testModelProbeShowsDeviceChip() throws {
    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel", "-offline", "-seed", "-screen", "S20", "-uiTest", "deviceSource",
                           "-AppleLanguages", "(en)"]
    app.launch()
    assertNoChip(app)
    tap("gate.try", in: app)
    _ = text("gate.result", in: app)
    try expectChip("On this device", in: app, picture: "S20")
  }

  private func expectChip(_ words: String, in app: XCUIApplication, picture: String,
                          file: StaticString = #filePath, line: UInt = #line) throws {
    let chip = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@", "source.chip", words)).firstMatch
    let found = chip.waitForExistence(timeout: 5)
    if let folder = ProcessInfo.processInfo.environment["PICS"], !folder.isEmpty {
      let directory = URL(fileURLWithPath: folder, isDirectory: true)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      try app.screenshot().pngRepresentation.write(to: directory.appending(path: picture + ".png"))
    }
    XCTAssertTrue(found, "Expected “\(words)”", file: file, line: line)
  }

  private func assertNoChip(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertFalse(app.staticTexts["source.chip"].firstMatch.exists, file: file, line: line)
  }
}
