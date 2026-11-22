public enum OvertimeRule: Codable, Equatable, Sendable {
    case none
    case weekly(thresholdHours: Double, multiplier: Double)
    case daily(thresholdHours: Double, multiplier: Double)

    private enum Kind: String, Codable {
        case none, weekly, daily
    }

    private enum CodingKeys: String, CodingKey {
        case kind, multiplier
        case thresholdHours = "threshold_hours"
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try fields.decode(Kind.self, forKey: .kind)
        if kind == .none {
            self = .none
        } else {
            let hours = try fields.decode(Double.self, forKey: .thresholdHours)
            let multiplier = try fields.decode(Double.self, forKey: .multiplier)
            self = kind == .weekly ? .weekly(thresholdHours: hours, multiplier: multiplier)
                                  : .daily(thresholdHours: hours, multiplier: multiplier)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .none:
            try fields.encode(Kind.none, forKey: .kind)
        case let .weekly(hours, multiplier), let .daily(hours, multiplier):
            let kind: Kind = if case .weekly = self { .weekly } else { .daily }
            try fields.encode(kind, forKey: .kind)
            try fields.encode(hours, forKey: .thresholdHours)
            try fields.encode(multiplier, forKey: .multiplier)
        }
    }
}

public struct WorkWeek: Codable, Equatable, Sendable {
    public let start: String
    public internal(set) var loggedMinutes = 0
    public internal(set) var regularMinutes = 0
    public internal(set) var overtimeMinutes = 0

    enum CodingKeys: String, CodingKey {
        case start
        case loggedMinutes = "logged_minutes"
        case regularMinutes = "regular_minutes"
        case overtimeMinutes = "overtime_minutes"
    }
}

public struct PayTotals: Equatable, Sendable {
    public let loggedMinutes: Int
    public let regularMinutes: Int
    public let overtimeMinutes: Int
    public let weeks: [WorkWeek]
    public let expectedGrossCents: Int
}

public enum Overtime {
    /// Round an exact ratio to whole cents, with ties away from zero.
    public static func centsFromRatio(_ numerator: Int128, _ denominator: Int128) throws -> Int {
        guard denominator != 0 else { throw LogicError.invalidMoneyRatio }
        let divisor = denominator.magnitude
        let (whole, remainder) = numerator.magnitude.quotientAndRemainder(dividingBy: divisor)
        if denominator < 0 {
            // The shared formula adds the signed denominator before truncating.
            let adjusted = whole > 0 && remainder < divisor - remainder ? whole - 1 : whole
            return try checkedCents(adjusted, roundsUp: false, negative: numerator > 0)
        }
        return try checkedCents(whole, roundsUp: remainder >= divisor - remainder, negative: numerator < 0)
    }

    public static func expectedGross(regular: Int, overtime: Int, rateCents: Int, multiplier: Double) throws -> Int {
        guard (0...maxSafeInteger).contains(rateCents), multiplier.isFinite, multiplier >= 0 else {
            throw LogicError.invalidRateOrMultiplier
        }
        let base = Int128(regular) * Int128(rateCents)
        let extra = Int128(overtime) * Int128(rateCents)
        if extra == 0 || multiplier == 0 {
            return try centsFromRatio(base, 60)
        }

        // Use the multiplier's shortest decimal representation, as the shared logic does.
        let scaled = try multiplyDecimal(extra.magnitude, by: multiplier)
        let signedWhole = extra < 0 ? -scaled.whole : scaled.whole
        let (sum, overflow) = base.addingReportingOverflow(signedWhole)
        guard !overflow else { throw LogicError.moneyOutOfRange }

        // After dividing by 60, only an exact half can be moved below the tie
        // by the discarded fraction. Track its presence and sign.
        let (whole, remainder) = sum.magnitude.quotientAndRemainder(dividingBy: 60)
        let belowTie = remainder == 30 && scaled.hasFraction && (extra < 0) != (sum < 0)
        return try checkedCents(whole, roundsUp: remainder >= 30 && !belowTie, negative: sum < 0)
    }

    public static func payTotals(
        _ shifts: [TimedShift], weekStart: Int, rule: OvertimeRule, rateCents: Int,
        timeZone: String? = nil, period: Period? = nil
    ) throws -> PayTotals {
        guard (0...6).contains(weekStart) else { throw LogicError.invalidWeekStart }
        var days: [String: Int] = [:]
        for shift in shifts where shift.planned != true && shift.struck != true {
            guard let parts = try Time.splitShiftDays(shift, timeZone: timeZone) else { throw LogicError.invalidShift }
            for part in parts {
                days[part.date, default: 0] += part.minutes
            }
        }

        let threshold: Int
        let multiplier: Double
        switch rule {
        case .none:
            threshold = .max
            multiplier = 1
        case let .weekly(hours, factor), let .daily(hours, factor):
            let minutes = jsRound(hours * 60)
            guard let safe = Int(exactly: minutes), (0...maxSafeInteger).contains(safe) else {
                throw LogicError.invalidOvertimeThreshold
            }
            threshold = safe
            multiplier = factor
        }

        var weeks: [WorkWeek] = []
        var logged = 0
        var regular = 0
        var overtime = 0
        var priorWeek: String?
        var priorMinutes = 0
        for date in days.keys.sorted() {
            let dayMinutes = days[date]!
            let weekday = try DayRef.weekday(date)
            let start = try DayRef.addDays(date, -((weekday - weekStart + 7) % 7))
            if start != priorWeek { priorMinutes = 0 }
            let available = if case .weekly = rule { max(0, threshold - priorMinutes) } else { threshold }
            let dayRegular = min(available, dayMinutes)
            let dayOvertime = dayMinutes - dayRegular
            priorWeek = start
            priorMinutes += dayMinutes
            if let period, date < period.start || date > period.end { continue }

            if weeks.last?.start != start { weeks.append(WorkWeek(start: start)) }
            let index = weeks.count - 1
            weeks[index].loggedMinutes += dayMinutes
            weeks[index].regularMinutes += dayRegular
            weeks[index].overtimeMinutes += dayOvertime
            logged += dayMinutes
            regular += dayRegular
            overtime += dayOvertime
        }
        let gross = try expectedGross(regular: regular, overtime: overtime, rateCents: rateCents, multiplier: multiplier)
        return PayTotals(loggedMinutes: logged, regularMinutes: regular, overtimeMinutes: overtime,
                         weeks: weeks, expectedGrossCents: gross)
    }

    private static func checkedCents(_ whole: UInt128, roundsUp: Bool, negative: Bool) throws -> Int {
        let rounded = whole + (roundsUp ? 1 : 0)
        guard rounded <= maxSafeInteger else { throw LogicError.moneyOutOfRange }
        return Int(rounded) * (negative ? -1 : 1)
    }

    private static func multiplyDecimal(_ value: UInt128, by multiplier: Double) throws -> (whole: Int128, hasFraction: Bool) {
        let parts = String(multiplier).split(separator: "e")
        let mantissa = parts[0].split(separator: ".")
        let exponent = parts.count == 2 ? Int(parts[1])! : 0
        let places = (mantissa.count == 2 ? mantissa[1].count : 0) - exponent

        // Each carry fits in UInt128 because the input is a minute count times a safe integer rate.
        var carry: UInt128 = 0
        var digits: [UInt8] = []
        for digit in mantissa.joined().utf8.reversed() {
            let next = value * UInt128(digit - 48) + carry
            digits.append(UInt8(next % 10))
            carry = next / 10
        }
        while carry > 0 {
            digits.append(UInt8(carry % 10))
            carry /= 10
        }

        let fractionalDigits = max(0, places)
        let hasFraction = digits.prefix(fractionalDigits).contains { $0 != 0 }
        let wholeDigits = digits.dropFirst(fractionalDigits).reversed().map { $0 + 48 }
        let decimal = String(decoding: wholeDigits, as: UTF8.self) + String(repeating: "0", count: max(0, -places))
        if decimal.isEmpty { return (0, hasFraction) }
        guard let whole = Int128(decimal) else { throw LogicError.moneyOutOfRange }
        return (whole, hasFraction)
    }
}
