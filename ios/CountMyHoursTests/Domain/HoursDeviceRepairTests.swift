import CountMyHoursLogic
import Foundation
import FoundationModels
import HybridKit
import HybridKitTesting
import Testing
@testable import CountMyHours

@MainActor
struct HoursDeviceRepairTests {
  private actor GuidedStubReplay: ModelBackend {
    let answer: RawAnswer
    private(set) var calls: [String] = []
    private(set) var routes: [Route] = []

    init(_ text: String) {
      answer = RawAnswer(text: text, modelVersion: AnswerSource.appleModelVersion)
    }

    nonisolated var knownAvailability: DeviceAvailability? { .available }
    func deviceAvailability() async -> DeviceAvailability { .available }
    func refreshCredentials() async {}

    func respond(_ request: ModelRequest) async throws -> RawAnswer {
      calls.append("text")
      routes.append(request.route)
      throw HybridError(.badOutput)
    }

    nonisolated func respond<T: Generable>(_ request: ModelRequest, generating type: T.Type) async throws -> (T, RawAnswer) {
      await record(String(describing: type), route: request.route)
      return (try T(GeneratedContent(json: answer.text)), answer)
    }

    private func record(_ call: String, route: Route) {
      calls.append(call)
      routes.append(route)
    }
  }

  @Test func deviceStubUsesGuidedAnswerAndKeepsAllSixQuotedFields() async throws {
    let source = """
      Pay period: Oct 1 - Oct 14, 2026
      Regular 72.00 hrs @ 18.50
      Overtime 4.00
      Gross $1,443.00
      """
    let answer = #"""
      {
        "period_start":{"value":"Oct 1","quote":"Oct 1 - Oct 14, 2026"},
        "period_end":{"value":"Oct 14, 2026","quote":"Oct 1 - Oct 14, 2026"},
        "regular_hours":{"value":72,"quote":"72.00 hrs"},
        "overtime_hours":{"value":4,"quote":"Overtime 4.00"},
        "rate":{"value":18.5,"quote":"@ 18.50"},
        "gross":{"value":1443,"quote":"Gross $1,443.00"}
      }
      """#
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let backend = GuidedStubReplay(answer)
    let app = fixture.makeApp(backend: backend)
    try #require(app.startTestWorkspace(name: "Studio"))

    let stub = await app.readStub(source)?.stub

    #expect(await backend.calls == ["HoursStubAnswer"])
    #expect(await backend.routes == [.device])
    #expect(!app.hoursSpec(.stub).deviceSalvage)
    #expect(stubValues(stub) == .array([.string("2026-10-01"), .string("2026-10-14"), .number(4320),
                                      .number(240), .number(1850), .number(144300)]))
    let quotes = [stub?.periodStart?.quote, stub?.periodEnd?.quote, stub?.regularMinutes?.quote,
                  stub?.overtimeMinutes?.quote, stub?.rateCents?.quote, stub?.grossCents?.quote]
    #expect(quotes.allSatisfy { $0.map { !$0.isEmpty && source.contains($0) } == true })
  }

  private struct Replay {
    let id: String
    let read: String
    let args: [String: String]
    let raw: [String]
    let expected: JSONValue
  }

  private static func shared(_ file: String) throws -> [Replay] {
    let url = AppInfo.sharedURL.appending(path: "fixtures/ai/\(file).json")
    let rows = try #require(JSONValue(data: Data(contentsOf: url))["cases"]?.arrayValue)
    return try rows.map { row in
      Replay(id: try #require(row["id"]?.stringValue), read: try #require(row["read"]?.stringValue),
             args: try #require(row["args"]?.objectValue).compactMapValues(\.stringValue),
             raw: try #require(row["raw"]?.arrayValue).compactMap(\.stringValue),
             expected: try #require(row["expected"]))
    }
  }

  private static func recorded() throws -> [JSONValue] {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let url = root.appending(path: "android/kit/src/test/resources/device-salvage/phone-answers.json")
    let rows = try #require(JSONValue(data: Data(contentsOf: url)).arrayValue)
    return rows.filter { $0["schema"]?.stringValue?.hasPrefix("count-my-hours/") == true }
  }

  private func stubValues(_ result: CheckedStub?) -> JSONValue {
    guard let result else { return .null }
    return .array([result.periodStart?.value, result.periodEnd?.value].map { $0.map(JSONValue.string) ?? .null }
      + [result.regularMinutes, result.overtimeMinutes, result.rateCents, result.grossCents]
        .map { $0.map { .number(Double($0.value)) } ?? .null })
  }

  private func days(_ result: [ScheduleAnswer.Day]) -> JSONValue {
    .array(result.map { .array([.string($0.day), .string($0.start), .string($0.end)]) })
  }

  private func stubFields(_ result: CheckedStub?) throws -> JSONValue {
    guard let result else { return .null }
    var fields = try #require(JSONValue(data: JSONEncoder().encode(result)).objectValue).filter { $0.value != .null }
    for (stored, shown) in [("regular_minutes", "regular_hours"), ("overtime_minutes", "overtime_hours"),
                            ("rate_cents", "rate"), ("gross_cents", "gross")] {
      fields[shown] = fields.removeValue(forKey: stored)
    }
    return .object(fields)
  }

  @Test(arguments: ["shift", "stub", "stubphoto", "schedule", "paynote"])
  func sharedPhoneBank(_ file: String) async throws {
    let url = AppInfo.sharedURL.appending(path: "fixtures/phone-bank/\(file).json")
    let bank = try JSONValue(data: Data(contentsOf: url))
    let answers = try #require(bank["answers"]?.objectValue)
    let rows = try #require(bank["cases"]?.arrayValue)
    for row in rows {
      let id = try #require(row["id"]?.stringValue)
      let catalog = try #require(answers[id]?.arrayValue)
      let indices = try #require(row["replies"]?.arrayValue)
      let raw = try indices.map { index in
        let number = try #require(index.numberValue.flatMap { Int(exactly: $0) })
        try #require(catalog.indices.contains(number))
        return try #require(catalog[number].stringValue)
      }
      let fixture = WorkspaceFixture()
      defer { fixture.cleanUp() }
      let steps = raw.map { reply in
        let text = file == "stub" || file == "stubphoto" ? Self.unfencedReply(reply) : reply
        return FakeBackend.Step.answer(text, source: .onDevice)
      }
      let backend = FakeBackend(steps + [.fail(.badOutput)])
      let app = fixture.makeApp(online: false, backend: backend)
      let input = try #require(row["input"]?.objectValue)
      let label = Comment(rawValue: "\(id) \(indices)")
      let actual = try await phoneAnswer(file, input: input, raw: raw, app: app)
      #expect(actual == row["expect"], label)
      if file != "paynote" {
        #expect(backend.requests.allSatisfy { $0.route == .device }, label)
        #expect(raw.isEmpty ? backend.requests.isEmpty : (1...(raw.count + 1)).contains(backend.requests.count), label)
      }
    }
  }

  private func phoneAnswer(_ file: String, input: [String: JSONValue], raw: [String], app: AppModel) async throws -> JSONValue {
    switch file {
    case "shift":
      let line = try #require(input["line"]?.stringValue)
      let date = try #require(input["date"]?.stringValue)
      let zone = try #require(input["zone"]?.stringValue)
      if raw.isEmpty, let local = ShiftRules.readShiftByRules(line, today: date, zone: zone) {
        return try JSONValue(data: JSONEncoder().encode(local))
      }
      let result = await app.runShift(CloudLine(line: line, date: date, weekday: ""),
                                      spec: app.hoursSpec(.shift), zone: zone)
      guard case let .answer(shifts, _, _, _) = result, !shifts.isEmpty else { return .null }
      return try JSONValue(data: JSONEncoder().encode(shifts))
    case "schedule":
      let date = try #require(input["date"]?.stringValue)
      // The schedule reader can validate recorded model text on a simulator.
      let result = await app.runScheduleRead("Read the schedule.")
      return .array((result?.days ?? []).map { day in
        let date = DayRef.scheduleDate(day.day, today: date) ?? ""
        var fields: [String: JSONValue] = ["date": .string(date), "start": .string(day.start), "end": .string(day.end)]
        if day.start.isEmpty || day.end.isEmpty {
          fields["hint"] = .string(S.t("s06.enter_times", ["day": plainAnswer(day.day)]))
        } else if date.isEmpty {
          fields["hint"] = .string(S.t("common.real_date"))
        }
        return .object(fields)
      })
    case "paynote":
      // Replay the note validator and template used once the iOS note writer has a model answer.
      let kind = try #require(input["kind"]?.stringValue)
      try #require(Slots.cloudBody(kind: kind, tone: "polite") != nil)
      let notes = raw.compactMap { try? JSONDecoder().decode(Note.self, from: Data(Self.unfencedReply($0).utf8)) }
      let template = try HoursNote.template(model: notes.first(where: Slots.checkNote), shared: AppInfo.sharedURL)
      return try JSONValue(data: JSONEncoder().encode(template))
    default:
      return try stubFields(await app.runStubRead(input["text"]?.stringValue)?.stub)
    }
  }

  private static func unfencedReply(_ raw: String) -> String {
    let fenced = raw.firstMatch(of: #/```json\s*([\s\S]*?)```/#)
    return fenced.map { String($0.1) } ?? raw
  }

  @Test func scheduleCanCheckThePrintedClocksItRequested() async {
    let answer = #"{"days":[{"day":"Mon 10/12","start_written":"10:00 PM","end_written":"6:00","start":"22:00","end":"06:00"}]}"#
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp(steps: [.answer(answer, source: .onDevice)], online: false)
    let result = await app.runScheduleRead("Copy the printed clocks.", writtenClocks: true)
    #expect(result?.days == [ScheduleAnswer.Day(day: "Mon 10/12", start: "22:00", end: "06:00")])
  }

  @Test func sharedDeviceAnswers() async throws {
    let cases = try Self.shared("device-read-sweep") + Self.shared("phone-recount")
    for row in cases {
      for raw in row.raw {
        let fixture = WorkspaceFixture()
        defer { fixture.cleanUp() }
        // The historical stub replies used Markdown fences. Replay the same fields as generated content.
        let isStub = row.read == "stub" || row.read == "stubphoto"
        let reply = isStub ? Self.unfencedReply(raw) : raw
        let app = fixture.makeApp(steps: Array(repeating: .answer(reply, source: .onDevice), count: 2))
        let actual: JSONValue
        switch row.read {
        case "shift":
          let line = try #require(row.args["line"])
          let date = try #require(row.args["date"])
          let zone = try #require(row.args["zone"])
          let input = CloudLine(line: line, date: date, weekday: "")
          let result = await app.runShift(input, spec: app.hoursSpec(.shift), zone: zone)
          let shifts: [ProposedShift]?
          if case let .answer(values, _, _, _) = result { shifts = values } else { shifts = nil }
          actual = shifts.map { .array($0.map {
            .array([.string($0.date), .string(String($0.start.prefix(16))), .string(String($0.end.prefix(16))),
                    .number(Double($0.unpaidBreakMinutes))])
          }) } ?? .null
        case "schedule":
          actual = days(await app.runScheduleRead("Read the schedule.")?.days ?? [])
        default:
          actual = stubValues(await app.runStubRead(row.args["text"])?.stub)
        }
        #expect(actual == row.expected, Comment(rawValue: row.id))
      }
    }
  }

  @Test func recordedScheduleNamesTheDroppedDay() async throws {
    let row = try #require(Self.recorded().first { $0["name"] == .string("schedule read with compact times") })
    let raw = try #require(row["raw"]).serialized()
    let rig = Rig(steps: [.answer(raw, source: .onDevice)])
    defer { rig.fixture.cleanUp() }
    let result = await rig.app.runScheduleRead("Read the schedule.")
    #expect(days(result?.days ?? []) == .array([
      .array([.string("12 Oct"), .string("07:00"), .string("15:30")]),
      .array([.string("14 Oct"), .string("14:00"), .string("22:00")]),
    ]))
    #expect(result?.droppedDays == ["13 Oct"])
    #expect(HoursScheduleScreen.droppedDayMessage("13 Oct").contains("13 Oct"))
    #expect(rig.app.hoursShifts.isEmpty)
  }

  @Test func recordedStubKeepsQuotedFactsAndAsksForBlanks() async throws {
    let row = try #require(Self.recorded().first { $0["name"] == .string("pay stub with missing quotes") })
    let raw = try #require(row["raw"]).serialized()
    let rig = Rig(steps: [.answer(raw, source: .onDevice)])
    defer { rig.fixture.cleanUp() }
    let source = "Period ending October 14, 2026\nHours 40\n$18.50/hr\nTotal earnings $740.00"
    let result = await rig.app.runStubRead(source)
    #expect(stubValues(result?.stub) == .array([.null, .string("2026-10-14"), .number(2400), .null, .number(1850), .number(74000)]))
    let draft = HoursStubDraft(try #require(result?.stub))
    #expect(HoursStubCheckScreen.missingFieldPrompt(.periodStart, in: draft) == "Enter period start if it appears on your stub.")
    #expect(HoursStubCheckScreen.missingFieldPrompt(.overtimeHours, in: draft) != nil)
    #expect(HoursStubCheckScreen.missingFieldPrompt(.gross, in: draft) == nil)
  }

  @Test func stubRejectsAnAnswerReportedAsCloud() async {
    let raw = #"{"gross":{"value":740,"quote":"Total earnings $740.00"}}"#
    let rig = Rig(steps: [.answer(raw, source: .inCloud)])
    defer { rig.fixture.cleanUp() }
    #expect(await rig.app.runStubRead("Total earnings $740.00") == nil)
  }

  @Test func deviceShiftExampleQuotesTheBreak() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let backend = FakeBackend([.fail(.deviceBusy)])
    let app = fixture.makeApp(online: false, backend: backend)
    let input = CloudLine(line: "From 7 AM to 3 PM", date: "2026-10-14", weekday: "Wednesday")
    _ = await app.runShift(input, spec: app.hoursSpec(.shift))

    let request = try #require(backend.requests.first)
    #expect(request.route == .device)
    let marker = try #require(request.prompt.range(of: "\nExample answer: "))
    let example = request.prompt[marker.upperBound...]
    let end = example.range(of: "\nLine: ")?.lowerBound ?? example.endIndex
    let answer = try JSONDecoder().decode(ShiftAnswer.self, from: Data(example[..<end].utf8))
    let shift = try #require(answer.shifts.first)
    let breakQuote = try #require(shift.quotes.breakMinutes)
    #expect(!breakQuote.isEmpty)
    #expect(shift.breakMinutes > 0)
    let exampleLine = try #require(request.prompt.firstMatch(of: /(?m)^Example line: (.+)$/))
    #expect(exampleLine.1.contains(breakQuote))
  }

  // iPad, 29 Nov: with the example after the line, Apple's model answered the example ("9 AM", "5 PM") every time.
  @Test func deviceShiftPromptEndsWithTheLine() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let backend = FakeBackend([.fail(.deviceBusy)])
    let app = fixture.makeApp(online: false, backend: backend)
    let input = CloudLine(line: "2026-11-02: Started at 09:00 and finished at 17:30", date: "2026-11-29", weekday: "Sunday")
    _ = await app.runShift(input, spec: app.hoursSpec(.shift))

    let prompt = try #require(backend.requests.first).prompt
    #expect(prompt.hasSuffix("Line: " + input.line))
    let example = try #require(prompt.range(of: "Example answer: ", options: .backwards))
    let line = try #require(prompt.range(of: "Line: " + input.line, options: .backwards))
    #expect(example.lowerBound < line.lowerBound)
  }

  @Test func repairDoesNotBypassShiftQuotesOrPermitDroppingAShift() async {
    let input = CloudLine(line: "From 7 AM to 3 PM", date: "2026-10-14", weekday: "Wednesday")
    let good = #"{"day_ref":"today","start":"7 AM","end":"1500","break_min":0,"quotes":{"start":"7 AM","end":"3 PM"}}"#
    let wrongQuote = good.replacingOccurrences(of: #""end":"3 PM""#, with: #""end":"4 PM""#)
    for (rows, valid) in [(good, true), (wrongQuote, false), (good + ",null", false)] {
      let raw = #"{"shifts":["# + rows + "]}"
      let rig = Rig(steps: [.answer(raw, source: .onDevice), .answer(raw, source: .onDevice)])
      defer { rig.fixture.cleanUp() }
      let result = await rig.app.runShift(input, spec: rig.app.hoursSpec(.shift))
      if case .answer = result {
        #expect(valid)
      } else {
        #expect(!valid)
      }
    }
  }

  @Test func scheduleRepairsOnlyCompactClocks() async {
    let raw = #"{"days":[{"day":"Mon","start":"09:00","end":"17:00"}],"unknown":true}"#
    for (reply, valid) in [(raw, false), (raw.replacingOccurrences(of: "09:00", with: "0900"), true)] {
      let rig = Rig(steps: [.answer(reply, source: .onDevice), .answer(reply, source: .onDevice)])
      defer { rig.fixture.cleanUp() }
      let result = await rig.app.runScheduleRead("Read the schedule.")
      #expect((result != nil) == valid)
    }
  }

  @Test func stubNumbersNeedTheirOwnUnitsAndSlashDatesNeedEvidence() async throws {
    let source = "Pay period 1/10/2026 (October 1, 2026) to 14/10/2026\nRegular 3 hrs\nOT 15 minutes\nRate $18.50/hr\nGross 1,332.OO"
    let raw = #"""
      {"period_start":{"value":"1/10/2026","quote":"Pay period 1/10/2026"},
       "period_end":{"value":"14/10/2026","quote":"14/10/2026"},
       "regular_hours":{"value":"3 hrs","quote":"Regular 3 hrs"},
       "overtime_hours":{"value":"15 minutes","quote":"OT 15 minutes"},
       "rate":{"value":"$18.50/hr","quote":"Rate $18.50/hr"},
       "gross":{"value":"1,332.OO","quote":"Gross 1,332.OO"},"unknown":"drop"}
      """#
    let rig = Rig(steps: [.answer(raw, source: .onDevice)])
    defer { rig.fixture.cleanUp() }
    let stub = await rig.app.runStubRead(source)?.stub
    #expect(stubValues(stub) == .array([.string("2026-10-01"), .string("2026-10-14"), .number(180), .null, .number(1850), .null]))
  }
}
