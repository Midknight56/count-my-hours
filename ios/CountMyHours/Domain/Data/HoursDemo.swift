#if DEBUG
import CountMyHoursLogic
import Foundation
import HybridKit
import HybridKitTesting

enum HoursDemo {
  static var screen: String? { Launch.fresh && Launch.fakeModel ? Launch.value("-hoursScreen") : nil }

  static func prepare(_ app: AppModel) {
    guard Launch.fresh, Launch.fakeModel else { return }
    if let today = Launch.value("-hoursToday") { app.today = { today } }
    if Launch.value("-hoursScreen") == "S02-first" { return }
    let shouldSeed = ProcessInfo.processInfo.arguments.contains("-hoursSeed") || screen != nil
    guard shouldSeed, app.workspace == nil, let rule = app.hoursData?.federalRules.first else { return }
    let period = Period(start: "2026-11-02", end: "2026-11-15")
    let rounding = Launch.value("-hoursRounding").flatMap(Int.init).flatMap(RoundingMinutes.init(rawValue:)) ?? .none
    let settings = HoursSettings(rate: 15, currency: "USD", periodKind: .biweekly, periodAnchor: period.start,
                                 weekStart: 1, overtime: rule.rule, rounding: rounding)
    let employer = screen == "S10-no-employer" ? "" : "Payroll"
    let names = HoursNames(ownName: "Alex", employerName: employer, nameOnSchedule: "Alex L")
    guard app.startHours(settings, names: names) else { return }

    switch screen {
    case "S03-logged", "S05-logged", "S05-edited", "S11-list":
      _ = app.addShift(shift("demo-shift", date: app.today(), start: "09:00", end: "17:30", breakMinutes: 30),
                       at: "2026-11-09T18:00:00.000Z")
      if screen == "S05-edited" {
        _ = app.editShift("demo-shift", patch: ShiftPatch(unpaidBreakMinutes: 45), at: "2026-11-10T18:00:00.000Z")
      }
    case "S06-planned":
      // One planned shift from a schedule, already past, so Worked as planned shows.
      let day = (try? DayRef.addDays(app.today(), -1)) ?? app.today()
      _ = app.addShifts([ShiftInput(id: "demo-planned", date: day, start: "\(day)T09:00-05:00", end: "\(day)T17:00-05:00",
                                    unpaidBreakMinutes: 0, source: .schedule, planned: true, note: "", struck: false)],
                        at: "2026-11-01T18:00:00.000Z")
    case "S03-short", "S07-match", "S07-gap", "S09-match", "S09-short", "S09-over", "S09-cannot-tell", "S09-rounding",
         "S10-unfilled", "S10-offline", "S10-no-employer", "S10-chip", "S09-forty", "S09-forty-plus":
      let atThreshold = screen == "S09-forty" || screen == "S09-forty-plus"
      let days = atThreshold ? ["02", "03", "04", "05", "06"] : ["02", "03", "09", "10"]
      let inputs = days.enumerated().map { index, day in
        let end: String
        if atThreshold {
          end = index == 4 && screen == "S09-forty-plus" ? "17:15" : "17:00"
        } else {
          end = index == 3 ? "17:30" : "18:00"
        }
        return shift("demo-shift-\(index)", date: "2026-11-" + day, start: "09:00", end: end)
      }
      _ = app.addShifts(inputs, at: "2026-11-11T18:00:00.000Z")
      var stub = HoursStubDraft(period: period)
      stub.values[.regularHours] = switch screen {
      case "S07-match", "S09-match": "35.5"
      case "S09-over": "39"
      case "S09-cannot-tell": nil
      case "S09-forty", "S09-forty-plus": "40"
      default: "32"
      }
      stub.values[.overtimeHours] = "0"
      // The board's short stub: 32 hours at the demo rate, with its gross pay.
      if screen == "S09-short" { stub.values[.gross] = "480" }
      if let saved = app.saveStub(stub), screen == "S10-unfilled",
         let template = try? HoursNote.template(model: nil, shared: app.shared) {
        _ = app.saveHoursNote(HoursNote(id: saved.id, note: template, sentAt: nil))
      }
      if screen == "S10-chip" { enableCloudHelp(app) }
    case "S12-pack", "S12-waiting", "S12-chip":
      // Cloud help was turned on earlier, so a page can wait offline with its consent record.
      enableCloudHelp(app)
      // A slow model: the page stays waiting on the cloud while online.
      if screen == "S12-waiting" { (app.ai.backend as? FakeBackend)?.push(.slow(.seconds(120), .fail(.timeout))) }
    case "S12-cards":
      let card = HoursRuleCard(id: "demo-rule", topic: "pay_stub", quote: publicPage, sourceName: S.t("s12.page"))
      _ = app.commit([(AppModel.cardsKind, card.id, card)])
    default:
      break
    }
  }

  private static let publicPage = "Keep a copy of the hours you worked."

  private static func enableCloudHelp(_ app: AppModel) {
    app.remoteFresh = true
    app.answerEligibility(adult: true, country: app.cloudCountries.first)
    app.setCloudHelp(true)
  }

  static func schedulePicture(on app: AppModel) -> FilePart? {
    guard ["S06-chip", "S06-with-date", "S06-without-date"].contains(screen), app.ai.autoScript else { return nil }
    return FilePart(mimeType: "image/png", data: Data())
  }

  static func scriptSchedule(_ picture: FilePart, on app: AppModel) -> Bool {
    guard let fixture = schedulePicture(on: app), picture.data == fixture.data,
          let fake = app.ai.backend as? FakeBackend else { return false }
    let day = switch screen {
    case "S06-with-date": "Mon 11/30"
    case "S06-without-date": "Mon"
    default: "2026-11-02"
    }
    let answer = ScheduleAnswer(days: [.init(day: day, start: "09:00", end: "17:30",
                                            startWritten: "9:00", endWritten: "5:30")])
    script(answer, on: fake, source: .onDevice)
    return true
  }

  static func scriptShift(_ input: CloudLine, on app: AppModel, reviewed: Bool) {
    guard app.ai.autoScript, app.ai.gate.isReady || reviewed, let fake = app.ai.backend as? FakeBackend else { return }
    let line = input.line
    let items: [ShiftAnswer.Item]
    if let match = line.wholeMatch(of: /([0-9]{4}-[0-9]{2}-[0-9]{2}) ([0-9]{2}:[0-9]{2}) to ([0-9]{2}:[0-9]{2})/) {
      let (date, start, end) = (String(match.1), String(match.2), String(match.3))
      items = [.init(dayRef: date, start: start, end: end, breakMinutes: 0, quotes: .init(start: start, end: end))]
    } else if line == "2026-11-02: Started at 09:00 and finished at 17:30" {
      items = [.init(dayRef: "2026-11-02", start: "09:00", end: "17:30", breakMinutes: 0,
                     quotes: .init(start: "09:00", end: "17:30"))]
    } else if line == S.t("s04.example") {
      items = [.init(dayRef: "today", start: "09:00", end: "17:30", breakMinutes: 30,
                     quotes: .init(start: "9", end: "5:30", breakMinutes: "half hour"))]
    } else {
      items = []
    }
    script(ShiftAnswer(shifts: items), on: fake, source: reviewed ? .inCloud : .onDevice)
  }

  static func scriptStub(_ text: String, on app: AppModel) {
    guard app.ai.autoScript, let fake = app.ai.backend as? FakeBackend else { return }
    script(stubAnswer(text), on: fake, source: .onDevice)
  }

  static func stubAnswer(_ text: String) -> StubAnswer {
    let dates = text.matches(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}/).map { String($0.output) }
    return StubAnswer(
      periodStart: dates.first.map { Quoted(value: $0, quote: $0) },
      periodEnd: dates.dropFirst().first.map { Quoted(value: $0, quote: $0) },
      regularHours: text.contains("Regular 32 hours") ? Quoted(value: 32, quote: "Regular 32 hours") : nil,
      overtimeHours: text.contains("Overtime 0 hours") ? Quoted(value: 0, quote: "Overtime 0 hours") : nil)
  }

  static func scriptRules(_ text: String, on app: AppModel) {
    guard app.ai.autoScript, let fake = app.ai.backend as? FakeBackend else { return }
    let cards: [RuleAnswer.Card] = text.contains(publicPage) ? [.init(topic: "pay_stub", quote: publicPage)] : []
    script(RuleAnswer(cards: cards), on: fake, source: .inCloud)
  }

  static func scriptNote(on app: AppModel) {
    guard app.ai.autoScript, let fake = app.ai.backend as? FakeBackend,
          let note = try? HoursNote.template(model: nil, shared: app.shared) else { return }
    script(note, on: fake, source: .inCloud)
  }

  private static func script(_ value: some Encodable, on fake: FakeBackend, source: AnswerSource) {
    guard let encoded = try? JSONEncoder().encode(value) else { return }
    let answer = String(decoding: encoded, as: UTF8.self)
    fake.push(.answer(answer, source: source))
  }

  private static func shift(_ id: String, date: String, start: String, end: String, breakMinutes: Int = 0) -> ShiftInput {
    ShiftInput(id: id, date: date, start: "\(date)T\(start)-05:00", end: "\(date)T\(end)-05:00",
               unpaidBreakMinutes: breakMinutes, source: .typed, planned: false, note: "", struck: false)
  }
}
#endif
