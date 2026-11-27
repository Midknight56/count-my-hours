import CountMyHoursLogic
import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import CountMyHours

@MainActor
struct HoursRulesAskTests {
  @Test func featureIdsAreTheSharedIds() {
    let features: [HoursFeature] = [.shift, .schedule, .stub, .rules, .note]
    #expect(features.map(\.rawValue) == ["f1_shift", "f2_schedule", "f3_stub", "f4_rules", "f5_note"],
            "the ids of web, Android and shared/prompts")
    for feature in features {
      #expect(S.table.table["up.feature_\(feature.rawValue)"] != nil, "the send sheet label of \(feature.rawValue)")
    }
  }

  @Test func aRulePageGoesUpOnlyAfterTheSendSheet() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    let settings = HoursSettings(rate: 15, currency: "USD", periodKind: .weekly, periodAnchor: app.today(),
                                 weekStart: 1, overtime: .none, rounding: .none)
    try #require(app.startHours(settings, names: HoursNames(ownName: "Alex Lee", employerName: "Elm Street Diner",
                                                             nameOnSchedule: "Alex L")))
    app.remoteFresh = true
    app.answerEligibility(adult: true, country: app.cloudCountries.first)
    app.setCloudHelp(true)
    try #require(app.flags.isCloudOn)

    let page = "Overtime is paid at one and a half times after 40 hours in a week."
    let request = try #require(app.rulesSendRequest(page))
    #expect(request.feature == "f4_rules")
    #expect(request.text.contains(page), "the sheet shows the exact text that goes up")
    await app.refreshJobs()
    #expect(app.jobs.isEmpty, "nothing is queued before Send")

    #expect(app.rulesSendRequest("Alex Lee works at Elm Street Diner.") == nil, "names stay on the phone")

    try #require(await app.sendRules(request, page: page))
    await app.refreshJobs()
    let job = try #require(app.jobs.first { $0.feature == "f4_rules" })
    #expect(job.kind == "f4_rules")
    #expect(app.consent.fileGrants.contains { $0.workId == job.id && $0.payloadSha256 == AppModel.sha(job.payload) })
  }

  /// The shared golden cases of the rules reader (shared/fixtures/ai/f4_good.json and f4_bad.json), through the whole
  /// iOS path: send sheet, queued job, model answer, code check, saved cards.
  @Test(arguments: ["ai/f4_good.json", "ai/f4_bad.json"])
  func aQueuedRulePageSavesOnlyCheckedCards(fixture name: String) async throws {
    let url = AppInfo.sharedURL.appending(path: "fixtures/" + name)
    let golden = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let page = try #require(golden["text"] as? String)
    let answer = String(decoding: try JSONSerialization.data(withJSONObject: try #require(golden["answer"])), as: UTF8.self)
    let expected = try #require(golden["expected"] as? [[String: String]])

    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let backend = FakeBackend([.answer(answer, source: .inCloud)])
    let app = fixture.makeApp(backend: backend)
    let settings = HoursSettings(rate: 15, currency: "USD", periodKind: .weekly, periodAnchor: app.today(),
                                 weekStart: 1, overtime: .none, rounding: .none)
    try #require(app.startHours(settings, names: HoursNames(ownName: "Alex Lee", employerName: "Elm Street Diner",
                                                             nameOnSchedule: "Alex L")))
    app.remoteFresh = true
    app.answerEligibility(adult: true, country: app.cloudCountries.first)
    app.setCloudHelp(true)
    try #require(app.flags.isCloudOn)

    let request = try #require(app.rulesSendRequest(page))
    #expect(!request.text.contains("Example source"))
    try #require(await app.sendRules(request, page: page, sourceName: " Example source "))
    for _ in 0..<20 where app.jobs.contains(where: { $0.feature == "f4_rules" && $0.status != .done }) {
      await app.runQueue()
      try await Task.sleep(for: .milliseconds(50))
    }
    for job in app.jobs { _ = app.applyHoursRulesJob(job) }
    #expect(backend.requests.map(\.prompt) == [request.text])
    #expect(app.hoursCards.map { ["topic": $0.topic, "quote": $0.quote] } == expected)
    #expect(app.hoursCards.allSatisfy { $0.sourceName == "Example source" })
    #expect(app.telemetry.ring.contains { $0.name == "hours_rules_read" })
  }
}
