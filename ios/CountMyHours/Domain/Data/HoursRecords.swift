import CountMyHoursLogic
import Foundation
import HybridKit

nonisolated struct HoursSettings: Codable {
  var rate: Decimal
  var currency: String
  var periodKind: PeriodKind
  var periodAnchor: String
  var weekStart: Int
  var overtime: OvertimeRule
  var rounding: RoundingMinutes

  enum CodingKeys: String, CodingKey {
    case rate, currency
    case periodKind = "period_kind"
    case periodAnchor = "period_anchor"
    case weekStart = "week_start"
    case overtime = "ot_rule"
    case rounding = "rounding_min"
  }

  var rateCents: Int? {
    let cents = NSDecimalNumber(decimal: rate * 100)
    guard let value = Int(exactly: cents.doubleValue), (0...9_007_199_254_740_991).contains(value) else { return nil }
    return value
  }

  func period(on date: String) -> Period? {
    try? Periods.periodFor(date, kind: periodKind, anchor: periodAnchor)
  }

  func totals(_ shifts: [Shift], in period: Period) throws -> PayTotals {
    guard let rateCents else { throw LogicError.invalidRateOrMultiplier }
    return try Overtime.payTotals(shifts.map(\.input.timing), weekStart: weekStart, rule: overtime,
                                  rateCents: rateCents, period: period)
  }
}

nonisolated struct HoursWorkspace: Encodable {
  let workspace: Workspace
  let settings: HoursSettings

  func encode(to encoder: Encoder) throws {
    try workspace.encode(to: encoder)
    try settings.encode(to: encoder)
  }
}

nonisolated struct HoursNames: Codable {
  var ownName = ""
  var employerName = ""
  var nameOnSchedule = ""

  enum CodingKeys: String, CodingKey {
    case ownName = "own_name"
    case employerName = "employer_name"
    case nameOnSchedule = "name_on_schedule"
  }

  var privateText: DeviceOnlyText {
    DeviceOnlyText(ownName: ownName, employerName: employerName, nameOnSchedule: nameOnSchedule)
  }
}

nonisolated struct HoursStubText: Codable {
  var stubText: String

  enum CodingKeys: String, CodingKey {
    case stubText = "stub_text"
  }
}

nonisolated struct HoursStub: Codable, Identifiable {
  enum Side: String, Codable { case device, typed }

  let id: String
  var periodStart: String?
  var periodEnd: String?
  var regularHours: Double?
  var overtimeHours: Double?
  var rate: Double?
  var gross: Double?
  var quotes: [String: String]
  var side: Side
  var at: String
  var verdict: HoursVerdict.Saved

  enum CodingKeys: String, CodingKey {
    case id, rate, gross, quotes, side, at, verdict
    case periodStart = "period_start"
    case periodEnd = "period_end"
    case regularHours = "regular_hours"
    case overtimeHours = "overtime_hours"
  }

  var period: Period? {
    guard let periodStart, let periodEnd, periodStart <= periodEnd else { return nil }
    return Period(start: periodStart, end: periodEnd)
  }
}

nonisolated struct HoursRuleCard: Codable, Identifiable {
  let id: String
  let topic: String
  let quote: String
  let sourceName: String

  enum CodingKeys: String, CodingKey {
    case id, topic, quote
    case sourceName = "source_name"
  }
}

nonisolated enum HoursStubField: String, CaseIterable, Identifiable {
  case periodStart = "period_start"
  case periodEnd = "period_end"
  case regularHours = "regular_hours"
  case overtimeHours = "overtime_hours"
  case rate, gross

  var id: String { rawValue }
  var titleKey: String {
    switch self {
    case .regularHours: "s08.regular"
    case .overtimeHours: "s08.overtime"
    default: "s08." + rawValue
    }
  }

  var isDate: Bool { self == .periodStart || self == .periodEnd }
}

nonisolated struct HoursStubDraft {
  var values: [HoursStubField: String] = [:]
  var quotes: [HoursStubField: String] = [:]
  var side = HoursStub.Side.typed
  var editingID: String?

  init(period: Period? = nil) {
    values[.periodStart] = period?.start
    values[.periodEnd] = period?.end
  }

  init(_ checked: CheckedStub) {
    side = .device
    set(.periodStart, checked.periodStart)
    set(.periodEnd, checked.periodEnd)
    set(.regularHours, checked.regularMinutes.map { Quoted(value: HoursFormat.hours($0.value), quote: $0.quote) })
    set(.overtimeHours, checked.overtimeMinutes.map { Quoted(value: HoursFormat.hours($0.value), quote: $0.quote) })
    set(.rate, checked.rateCents.map { Quoted(value: HoursFormat.decimal($0.value, scale: 100), quote: $0.quote) })
    set(.gross, checked.grossCents.map { Quoted(value: HoursFormat.decimal($0.value, scale: 100), quote: $0.quote) })
  }

  init(_ stub: HoursStub, quotes: [String: String]) {
    editingID = stub.id
    side = stub.side
    values = [
      .periodStart: stub.periodStart, .periodEnd: stub.periodEnd,
      .regularHours: stub.regularHours.map { $0.formatted(.number.grouping(.never)) },
      .overtimeHours: stub.overtimeHours.map { $0.formatted(.number.grouping(.never)) },
      .rate: stub.rate.map { $0.formatted(.number.grouping(.never)) },
      .gross: stub.gross.map { $0.formatted(.number.grouping(.never)) },
    ].compactMapValues { $0 }
    self.quotes = Dictionary(uniqueKeysWithValues: quotes.compactMap { key, value in
      HoursStubField(rawValue: key).map { ($0, value) }
    })
  }

  private mutating func set(_ field: HoursStubField, _ quoted: Quoted<String>?) {
    values[field] = quoted?.value
    quotes[field] = quoted?.quote
  }

  mutating func change(_ field: HoursStubField, to text: String) {
    values[field] = text
    quotes[field] = nil
  }

  func checked() -> CheckedStub? {
    func date(_ field: HoursStubField) -> Quoted<String>? {
      guard let raw = values[field], let value = DayRef.writtenDate(raw) else { return nil }
      return Quoted(value: value, quote: raw)
    }
    func number(_ field: HoursStubField) -> Quoted<Double>? {
      guard let raw = values[field], let value = Double(raw.replacingOccurrences(of: ",", with: ".")) else { return nil }
      return Quoted(value: value, quote: raw.replacingOccurrences(of: ",", with: "."))
    }
    let answer = StubAnswer(periodStart: date(.periodStart), periodEnd: date(.periodEnd),
                            regularHours: number(.regularHours), overtimeHours: number(.overtimeHours),
                            rate: number(.rate), gross: number(.gross))
    // The original evidence is checked on read. Form values are validated on save.
    let checked = StubCheck.checkStub(answer)
    let valid: [HoursStubField: Bool] = [
      .periodStart: checked.periodStart != nil, .periodEnd: checked.periodEnd != nil,
      .regularHours: checked.regularMinutes != nil, .overtimeHours: checked.overtimeMinutes != nil,
      .rate: checked.rateCents != nil, .gross: checked.grossCents != nil,
    ]
    guard values.allSatisfy({ $0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || valid[$0.key] == true }) else { return nil }
    return checked
  }
}

nonisolated enum HoursFormat {
  static func hours(_ minutes: Int) -> String {
    (Double(minutes) / 60).formatted(.number.locale(Locale(identifier: "en_US"))
      .precision(.fractionLength(0...2)).grouping(.never))
  }

  static func decimal(_ value: Int, scale: Int) -> String {
    (Double(value) / Double(scale)).formatted(.number.locale(Locale(identifier: "en_US"))
      .precision(.fractionLength(0...2)).grouping(.never))
  }

  static func money(_ cents: Int, currency: String) -> String {
    (Double(cents) / 100).formatted(.currency(code: currency)
      .locale(Locale(identifier: "en_US")).precision(.fractionLength(2)))
  }

  private static let display = Display(strings: S.table.table)

  static func day(_ date: String) -> String {
    (try? Display.formatDay(date)) ?? S.t("s08.blank")
  }

  static func period(_ period: Period) -> String {
    (try? display.formatDateRange(period.start, period.end)) ?? S.t("s08.blank")
  }

  static func week(_ date: String) -> String {
    (try? display.formatWeekOf(date)) ?? S.t("s08.blank")
  }

  static func time(_ stamp: String) -> String {
    (try? Display.formatTime(stamp)) ?? S.t("s08.blank")
  }

  static func timeRange(_ start: String, _ end: String) -> String {
    (try? display.formatTimeRange(start, end)) ?? S.t("s08.blank")
  }

  static func stamp(_ stamp: String) -> String {
    (try? Display.formatStamp(stamp)) ?? S.t("s08.blank")
  }

  static func noteText(_ text: String) -> String {
    // Previously saved notes have ISO dates with either separator.
    text.replacing(/([0-9]{4}-[0-9]{2}-[0-9]{2}) (?:–|to) ([0-9]{4}-[0-9]{2}-[0-9]{2})/) { match in
      (try? display.formatDateRange(String(match.1), String(match.2))) ?? String(match.0)
    }
  }

  // The shared record schema requires zero seconds. The logic package also accepts
  // minute-precision stamps, which it returns when resolving a typed shift.
  static func wireStamp(_ stamp: String) -> String {
    guard stamp.count == 22 || stamp.count == 17, stamp.dropFirst(16).first != ":" else { return stamp }
    return stamp.prefix(16) + ":00" + stamp.dropFirst(16)
  }
}
