import UIKit
import XCTest

@MainActor
final class IPadTopScreenTests: XCTestCase {
  func testWeekClearsTheIPadWindowControls() throws {
    let app = try launch(screen: "S3")
    try assertClearance("Week", in: app, headers: [app.staticTexts["Week"].firstMatch])
  }

  func testPayStubsClearsTheIPadWindowControls() throws {
    let app = try launch(screen: "S3")
    app.buttons["tab.stubs"].tap()
    try assertClearance("Pay stubs", in: app, headers: [app.staticTexts["Pay stubs"]])
  }

  func testRecordClearsTheIPadWindowControls() throws {
    let app = try launch(screen: "S3")
    app.buttons["tab.record"].tap()
    try assertClearance("Record", in: app, headers: [app.staticTexts["Record"].firstMatch])
  }

  func testMoreClearsTheIPadWindowControls() throws {
    let app = try launch(screen: "S19")
    try assertClearance("More", in: app, headers: [app.buttons["s12.title"], app.staticTexts["more.title"]])
  }

  private func launch(screen: String) throws -> XCUIApplication {
    #if targetEnvironment(simulator)
    // Check the destination model because the app runs with the phone idiom in compatibility mode.
    let isPad = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"]?.hasPrefix("iPad") == true
      || UIDevice.current.userInterfaceIdiom == .pad
    #else
    let isPad = UIDevice.current.userInterfaceIdiom == .pad
    #endif
    try XCTSkipUnless(isPad, "Window controls are tested on iPad.")

    let app = XCUIApplication()
    app.launchArguments = ["-fresh", "-fakeModel", "-offline", "-seed", "-screen", screen, "-AppleLanguages", "(en)"]
    app.launch()
    return app
  }

  private func assertClearance(_ screen: String, in app: XCUIApplication, headers: [XCUIElement]) throws {
    let title = app.descendants(matching: .any)["bar.title"].firstMatch
    let elements = [title] + headers
    for element in elements {
      guard element.waitForExistence(timeout: 5) else {
        return XCTFail("Missing header element on \(screen): \(element).")
      }
    }
    let window = app.windows.firstMatch.frame
    XCTAssertFalse(window.isEmpty)
    let controls = CGRect(x: window.minX, y: window.minY, width: 72, height: 84)
    try attachWindowScreenshot("iPad window controls on \(screen)", of: app, to: self)

    for element in elements {
      let frame = element.frame
      XCTAssertFalse(frame.isEmpty, "\(screen) header \(element.label) has an empty frame.")
      XCTAssertTrue(window.contains(frame), "\(screen) header \(element.label) frame \(frame) is outside the app window \(window).")
      XCTAssertFalse(frame.intersects(controls), "\(screen) header \(element.label) frame \(frame) overlaps window controls \(controls).")
    }
  }
}
