import Foundation

public struct StubTotals: Equatable, Sendable {
    public let regularMinutes: Int?
    public let overtimeMinutes: Int?
    public let grossCents: Int?

    public init(regularMinutes: Int?, overtimeMinutes: Int?, grossCents: Int?) {
        self.regularMinutes = regularMinutes
        self.overtimeMinutes = overtimeMinutes
        self.grossCents = grossCents
    }
}

public enum GapState: String, Codable, Sendable {
    case match, short, over
    case cannotTell = "cannot_tell"
}

public struct GapVerdict: Equatable, Sendable {
    public let state: GapState
    public let loggedMinutes: Int
    public let expectedGrossCents: Int
    public let paidMinutes: Int?
    public let gapMinutes: Int?
    public let gapMoneyCents: Int?
    public let line: String
}

public enum Gap {
    private static let substitutions = regex(#"\{(paid|logged|money|minutes|hours)\}"#)
    private static let currencyCode = regex(#"\A[A-Za-z]{3}\z"#)

    public static func checkGap(
        _ logged: Int, expectedGross: Int, stub: StubTotals, rateCents: Int, currency: String, data: SharedData
    ) throws -> GapVerdict {
        guard let regular = stub.regularMinutes, let overtime = stub.overtimeMinutes else {
            return GapVerdict(state: .cannotTell, loggedMinutes: logged, expectedGrossCents: expectedGross,
                              paidMinutes: nil, gapMinutes: nil, gapMoneyCents: nil, line: try data.string("s09.cannot_tell"))
        }
        let paid = regular + overtime
        let gap = logged - paid
        let money = try stub.grossCents.map { expectedGross - $0 } ?? Overtime.centsFromRatio(Int128(gap) * Int128(rateCents), 60)
        let state: GapState = gap.magnitude < 3 ? .match : (gap > 0 ? .short : .over)

        let values = ["paid": hours(paid), "logged": hours(logged), "money": try amount(Double(money.magnitude), currency: currency)]
        let key: String
        if state == .match {
            key = "s09.match"
        } else if money == 0 {
            key = "s09.hours_only"
        } else {
            key = money > 0 ? "s09.short" : "s09.over"
        }
        let line = substitutions.substituting(in: try data.string(key)) { values[$0[1]!] ?? $0[0]! }
        return GapVerdict(state: state, loggedMinutes: logged, expectedGrossCents: expectedGross,
                          paidMinutes: paid, gapMinutes: gap, gapMoneyCents: money, line: line)
    }

    public static func roundedPay(
        _ shifts: [TimedShift], weekStart: Int, rule: OvertimeRule, rateCents: Int,
        rounding: RoundingMinutes, timeZone: String? = nil, period: Period? = nil
    ) throws -> PayTotals? {
        let rounded = try shifts.filter { $0.planned != true && $0.struck != true }.map {
            try Time.roundShift($0, step: rounding, timeZone: timeZone)
        }
        guard rounded.allSatisfy({ $0 != nil }) else { return nil }
        let worked = rounded.compactMap { $0 }.filter { shift in
            guard let start = Time.epochMinute(shift.start), let end = Time.epochMinute(shift.end) else { return false }
            return start < end
        }
        return try Overtime.payTotals(worked, weekStart: weekStart, rule: rule, rateCents: rateCents,
                                      timeZone: timeZone, period: period)
    }

    public static func roundingLine(_ totals: PayTotals?, rounding: RoundingMinutes, currency: String, data: SharedData) throws -> String {
        guard let totals, let option = data.rounding.options.first(where: { $0.minutes == rounding }) else {
            return try data.string("s09.rounding_unavailable")
        }
        let values = [
            "minutes": String(rounding.rawValue),
            "hours": hours(totals.loggedMinutes),
            "money": try amount(Double(totals.expectedGrossCents), currency: currency),
        ]
        let line = substitutions.substituting(in: try data.string("s09.rounding")) { values[$0[1]!] ?? $0[0]! }
        return option.words.map { "\(line) (\($0))" } ?? line
    }

    private static func hours(_ minutes: Int) -> String {
        let format = NumberFormatter()
        format.locale = Locale(identifier: "en_US")
        format.numberStyle = .decimal
        format.maximumFractionDigits = 2
        format.roundingMode = .halfUp
        return format.string(from: NSNumber(value: Double(minutes) / 60))!
    }

    private static func amount(_ cents: Double, currency: String) throws -> String {
        guard currencyCode.first(in: currency) != nil else { throw LogicError.invalidCurrency }
        let format = NumberFormatter()
        format.locale = Locale(identifier: "en_US")
        format.numberStyle = .currency
        format.currencyCode = currency.uppercased()
        format.minimumFractionDigits = 2
        format.maximumFractionDigits = 2
        format.roundingMode = .halfUp
        return format.string(from: NSNumber(value: cents / 100))!
    }
}
