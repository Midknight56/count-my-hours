import Foundation
import HybridKit
import Testing
@testable import CountMyHours

@MainActor @Suite(.serialized)
struct HoursAskTests {
  @Test func aSecondNoteWaitsForApprovalEvenWithRememberedConsent() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    let feature = HoursFeature.note
    app.consent.textFeatures = [feature.rawValue]
    try #require(app.saveConsent())

    for text in ["A payroll draft", "A second payroll draft"] {
      let request = AppModel.SendRequest(feature: feature.rawValue, title: feature.title, modelName: "light", text: text)
      let count = app.payloads.count
      let approval = Task { await app.askBeforeCloud(request) }
      for _ in 0..<1000 where HoursAsk.shared.request == nil { await Task.yield() }
      #expect(HoursAsk.shared.request?.id == request.id)
      #expect(app.payloads.count == count)
      let send = count == 0
      if send { #expect(app.recordSend(request)) }
      HoursAsk.shared.finish(send)
      #expect(await approval.value == send)
    }
    #expect(app.payloads.map(\.displayText) == ["A payroll draft"])
  }

  /// A send with a picture shows on the sheet every time (the sheet holds Send until the image tick), and its Send
  /// never becomes a saved yes for the feature.
  @Test func aPictureAsksOnTheSheetEveryTimeAndKeepsNoYes() async {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    let request = AppModel.SendRequest(feature: "f2_shift", title: "Read a shift", modelName: "light", text: "The exact picture",
                                       files: [FilePart(mimeType: "image/png", data: Data([0x89, 0x50]))])
    for _ in 0..<2 {
      let ask = Task { await app.askBeforeCloud(request) }
      for _ in 0..<1000 where HoursAsk.shared.request == nil { await Task.yield() }
      #expect(HoursAsk.shared.request?.files.count == 1)
      HoursAsk.shared.finish(true)
      #expect(await ask.value)
    }
    #expect(app.consent.textFeatures.isEmpty)
  }
}
