import CountMyHoursLogic
import Foundation
import Testing

enum Fixtures {
    static let shared: URL = {
        var folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        while folder.path != "/" {
            let shared = folder.appending(path: "shared", directoryHint: .isDirectory)
            if FileManager.default.fileExists(atPath: shared.appending(path: "logic").path) {
                return shared
            }
            folder.deleteLastPathComponent()
        }
        preconditionFailure("Could not locate shared/logic above the tests")
    }()

    static func load<Value: Decodable>(_ path: String, as type: Value.Type = Value.self) throws -> Value {
        try JSONDecoder().decode(type, from: bytes(path))
    }

    static func bytes(_ path: String) throws -> Data {
        try Data(contentsOf: shared.appending(path: "fixtures").appending(path: path))
    }

    static let payPath = "logic/pay.json"
    static let recordPath = "logic/record.json"
    static let linePath = "ai/f1_lines.json"
    static let stubPath = "ai/f3_stubs.json"
    static let shiftRulesPath = "logic/shift_rules.json"
    static let schedules = ["ai/f2_good.json", "ai/f2_bad.json"]
    static let rules = ["ai/f4_good.json", "ai/f4_bad.json"]
    static let notes = ["ai/f5_good.json", "ai/f5_bad.json"]

    static func pay() throws -> PayFixtures { try load(payPath) }

    static func lines() throws -> [LineCase] {
        try load(linePath, as: Cases<LineCase>.self).cases
    }

    static func shiftRules() throws -> [ShiftRulesCase] {
        try load(shiftRulesPath, as: Cases<ShiftRulesCase>.self).cases
    }

    static func stubs() throws -> [StubCase] {
        try load(stubPath, as: Cases<StubCase>.self).cases
    }

    static func domain() throws -> SharedData { try SharedData(shared: shared) }
}

struct Cases<Value: Decodable>: Decodable {
    let cases: [Value]
}

protocol NamedCase: CustomTestStringConvertible {
    var name: String { get }
}

extension NamedCase {
    var testDescription: String { name }
}

struct PayFixtures: Decodable {
    let time: [TimeCase]
    let periods: [PeriodCase]
    let overtime: [OvertimeCase]
    let weekSplit: WeekSplit
    let clockWeekSplit: WeekSplit
    let gap: [GapCase]
    let rounding: RoundingCase
    let days: [DayCase]
    let note: NoteCase

    enum CodingKeys: String, CodingKey {
        case time, periods, overtime, gap, rounding, days, note
        case weekSplit = "week_split"
        case clockWeekSplit = "clock_week_split"
    }

    struct TimeCase: Decodable, NamedCase {
        let name: String
        let shift: TimedShift
        let minutes: Int?
    }

    struct PeriodCase: Decodable, NamedCase {
        let name: String
        let date: String
        let kind: PeriodKind
        let anchor: String
        let period: Period
    }

    struct OvertimeCase: Decodable, NamedCase {
        let name: String
        let rule: OvertimeRule
        let shifts: [Work]
        let rate: Int
        let totals: ExpectedTotals

        enum CodingKeys: String, CodingKey {
            case name, rule, shifts, totals
            case rate = "rate_cents"
        }
    }

    struct Work: Decodable {
        let date: String
        let start: String
        let end: String

        var shift: TimedShift { fixtureShift(date, start, end) }
    }

    struct ExpectedTotals: Decodable {
        let logged: Int
        let regular: Int?
        let overtime: Int?
        let gross: Int

        enum CodingKeys: String, CodingKey {
            case logged = "logged_minutes"
            case regular = "regular_minutes"
            case overtime = "overtime_minutes"
            case gross = "expected_gross_cents"
        }

        func check(_ totals: PayTotals) {
            #expect(totals.loggedMinutes == logged)
            #expect(totals.expectedGrossCents == gross)
            if let regular { #expect(totals.regularMinutes == regular) }
            if let overtime { #expect(totals.overtimeMinutes == overtime) }
        }
    }

    struct WeekSplit: Decodable {
        let shift: TimedShift
        let weeks: [WorkWeek]
    }

    struct GapCase: Decodable, NamedCase {
        let name: String
        let logged: Int
        let expected: Int
        let paid: Int?
        let overtime: Int?
        let gross: Int?
        let verdict: Verdict

        struct Verdict: Decodable {
            let state: GapState
            let gapMinutes: Int?
            let gapMoney: Int?
            let line: String?

            enum CodingKeys: String, CodingKey {
                case state, line
                case gapMinutes = "gap_minutes"
                case gapMoney = "gap_money_cents"
            }
        }
    }

    struct RoundingCase: Decodable {
        let shifts: [Work]
        let rounding: RoundingMinutes
        let exact: ExpectedTotals
        let rounded: ExpectedTotals

        enum CodingKeys: String, CodingKey {
            case shifts, exact, rounded
            case rounding = "rounding_min"
        }
    }

    struct DayCase: Decodable, NamedCase {
        let name: String
        let ref: String
        let today: String
        let date: String?
    }

    struct NoteCase: Decodable {
        let template: Note
        let digits: Note
        let values: [String: String]
        let filled: Note
    }
}

struct RecordFixture: Decodable {
    let shift: ShiftInput
    let enteredAt: String
    let edit: Edit
    let strikeAt: String
    let revisions: [Revision]
    let csv: [String]

    enum CodingKeys: String, CodingKey {
        case shift, edit, revisions, csv
        case enteredAt = "entered_at"
        case strikeAt = "strike_at"
    }

    struct Edit: Decodable {
        let note: String
        let at: String
    }
}

struct LineCase: Decodable, NamedCase {
    let name: String
    let line: String
    let today: String
    let zone: String
    let answer: ShiftAnswer
    let expected: [ProposedShift]?
}

struct ShiftRulesCase: Decodable, NamedCase {
    let name: String
    let line: String
    let today: String
    let zone: String
    let expected: [ProposedShift]?
}

struct StubCase: Decodable, NamedCase {
    let name: String
    let text: String
    let answer: StubAnswer
    let expected: CheckedStub
}

func fixtureShift(_ date: String, _ start: String, _ end: String) -> TimedShift {
    TimedShift(start: "\(date)T\(start):00-05:00", end: "\(date)T\(end):00-05:00", unpaidBreakMinutes: 0)
}
