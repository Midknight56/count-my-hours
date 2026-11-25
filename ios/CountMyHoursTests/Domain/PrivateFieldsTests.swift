import CountMyHoursLogic
import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import CountMyHours

@MainActor
struct PrivateFieldsTests {
  @Test func deviceFieldsStayLocalAndOnlyAReviewedLineGoesToCloud() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let account = RecordingAccount()
    let app = fixture.makeApp(account: account)
    let backend = try #require(app.ai.backend as? FakeBackend)
    let settings = HoursSettings(rate: 15, currency: "USD", periodKind: .weekly, periodAnchor: app.today(),
                                 weekStart: 1, overtime: .none, rounding: .none)
    let names = HoursNames(ownName: "Alex", employerName: "Payroll", nameOnSchedule: "Alex L")
    try #require(app.startHours(settings, names: names))
    app.setSync(true)
    app.remoteFresh = true
    app.answerEligibility(adult: true, country: app.cloudCountries.first)
    app.setCloudHelp(true)
    try #require(app.flags.isCloudOn)

    let privateStub = "Private stub pinwheel. Regular 32 hours."
    try #require(app.saveHoursNames(names))
    backend.push(.answer(#"{"regular_hours":{"value":32,"quote":"Regular 32 hours"}}"#, source: .onDevice))
    let read = try #require(await app.readStub(privateStub))
    let stub = read.stub
    #expect(stub.regularMinutes?.value == 1920)
    #expect(stub.grossCents == nil)
    let saved = try #require(app.saveStub(HoursStubDraft(stub)))
    #expect(app.stubQuotes(saved.id)["regular_hours"] == "Regular 32 hours")
    #expect(backend.requests.count == 1)
    #expect(backend.requests.first?.route.startsOnDevice == true)
    #expect(backend.requests.first?.prompt.contains(privateStub) == true)

    backend.push(.fail(.deviceBusy))
    let line = "\(names.ownName) at \(names.employerName), signed \(names.nameOnSchedule), 09:00 to 17:00"
    guard case let .preview(preview) = await app.readShiftLine(line) else {
      Issue.record("A failed device read should offer a redacted preview")
      return
    }
    #expect(backend.requests.allSatisfy { $0.route.startsOnDevice })
    #expect(preview.line.contains("09:00 to 17:00"))
    backend.push(.answer(#"{"shifts":[{"day_ref":"today","start":"09:00","end":"17:00","break_min":0,"quotes":{"start":"09:00","end":"17:00"}}]}"#, source: .inCloud))
    guard case let .proposals(shifts, _) = await app.sendShiftLine(preview) else {
      Issue.record("A reviewed line should return a checked proposal")
      return
    }
    #expect(shifts.count == 1)
    let cloud = backend.requests.filter { !$0.route.startsOnDevice }
    #expect(cloud.count == 1)
    #expect(cloud.first?.prompt.contains(preview.line) == true)

    await app.syncAccount()
    #expect(account.ops.contains { $0.path.hasSuffix("/stubs/" + saved.id) })
    #expect(account.ops.contains { $0.path == "users/uid-test/" + AppModel.workspacePath })
    let payloads = account.ops.compactMap { $0.data?.serialized() } + cloud.map(\.prompt)
    for value in [names.ownName, names.employerName, names.nameOnSchedule, privateStub, "Regular 32 hours",
                  "own_name", "employer_name", "name_on_schedule", "stub_text"] {
      #expect(!preview.line.contains(value))
      #expect(payloads.allSatisfy { !$0.contains(value) })
    }
  }
}
