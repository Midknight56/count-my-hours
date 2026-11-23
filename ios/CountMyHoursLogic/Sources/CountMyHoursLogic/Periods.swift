public enum PeriodKind: String, Codable, Sendable {
    case weekly, biweekly, semimonthly, monthly
}

public struct Period: Codable, Equatable, Sendable {
    public let start: String
    public let end: String

    public init(start: String, end: String) {
        self.start = start
        self.end = end
    }
}

public enum Periods {
    public static func periodFor(_ date: String, kind: PeriodKind, anchor: String) throws -> Period {
        guard let value = DayRef.epochDay(date), let first = DayRef.epochDay(anchor) else { throw LogicError.invalidDate }
        let month = String(date.prefix(7))
        switch kind {
        case .weekly, .biweekly:
            let days = kind == .weekly ? 7 : 14
            let start = try DayRef.addDays(anchor, floorDivide(value - first, by: days) * days)
            return try Period(start: start, end: DayRef.addDays(start, days - 1))
        case .semimonthly:
            if date.suffix(2) <= "15" {
                return Period(start: month + "-01", end: month + "-15")
            }
            return try Period(start: month + "-16", end: DayRef.addDays(nextMonth(month) + "-01", -1))
        case .monthly:
            let anchorDay = Int(anchor.suffix(2))!
            let thisAnchor = try monthAnchor(month, day: anchorDay)
            let startMonth = date < thisAnchor ? String(try DayRef.addDays(month + "-01", -1).prefix(7)) : month
            return try Period(
                start: monthAnchor(startMonth, day: anchorDay),
                end: DayRef.addDays(monthAnchor(nextMonth(startMonth), day: anchorDay), -1)
            )
        }
    }

    private static func monthAnchor(_ month: String, day: Int) throws -> String {
        let last = try DayRef.addDays(nextMonth(month) + "-01", -1)
        let clamped = min(day, Int(last.suffix(2))!)
        return month + (clamped < 10 ? "-0" : "-") + String(clamped)
    }

    private static func nextMonth(_ month: String) throws -> String {
        try String(DayRef.addDays(month + "-01", 32).prefix(7))
    }
}
