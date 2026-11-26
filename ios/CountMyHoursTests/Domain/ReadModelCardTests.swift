import Foundation
import HybridKit
import Testing
@testable import CountMyHours

@MainActor
struct ReadModelCardTests {
  @Test(arguments: [
    ("HoursShiftScreens", "shift"),
    ("HoursScheduleScreen", "schedule"),
    ("HoursStubScreens", "stub"),
    ("HoursNoteRecordScreens", "note"),
  ])
  func eachReadScreenUsesTheModelCard(_ file: String, _ feature: String) throws {
    let ios = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    let source = ios.appending(path: "CountMyHours/Domain/Screens/\(file).swift")
    let screen = try String(contentsOf: source, encoding: .utf8)
    #expect(screen.contains("app.hoursReadModelCard(for: .\(feature)"))
  }

  @Test(arguments: [HoursFeature.shift, .schedule, .stub, .note])
  func eachReadOffersTypingWhenNeitherRouteCanRead(_ feature: HoursFeature) {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(online: false)
    app.gateState = .missing(.appleIntelligenceOff)

    #expect(app.hoursReadModelCard(for: feature))
  }

  @Test(arguments: [HoursFeature.shift, .schedule, .stub, .note])
  func onlyCloudEligibleReadsOmitTheCardWhenThePhoneModelIsMissing(_ feature: HoursFeature) throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    app.setSync(true)
    app.remoteFresh = true
    app.answerEligibility(adult: true, country: app.cloudCountries.first)
    app.setCloudHelp(true)
    app.gateState = .missing(.appleIntelligenceOff)
    try #require(app.flags.isCloudOn)

    let deviceOnly = feature == .schedule || feature == .stub
    #expect(app.hoursReadModelCard(for: feature, line: "Worked 09:00 to 17:00") == deviceOnly)
  }

  @Test(arguments: [HoursFeature.shift, .stub, .note])
  func aReadyModelOmitsTheCardForTextReads(_ feature: HoursFeature) {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(online: false)
    app.gateState = .ready

    #expect(!app.hoursReadModelCard(for: feature))
  }
}
