import Foundation

public struct TimedShift: Codable, Equatable, Sendable {
    public let start: String
    public let end: String
    public let unpaidBreakMinutes: Int
    public let planned: Bool?
    public let struck: Bool?

    enum CodingKeys: String, CodingKey {
        case start, end, planned, struck
        case unpaidBreakMinutes = "unpaid_break_min"
    }

    public init(start: String, end: String, unpaidBreakMinutes: Int, planned: Bool? = nil, struck: Bool? = nil) {
        self.start = start
        self.end = end
        self.unpaidBreakMinutes = unpaidBreakMinutes
        self.planned = planned
        self.struck = struck
    }
}

public struct RoundingMinutes: RawRepresentable, Codable, Hashable, Sendable {
    public static let none = RoundingMinutes(rawValue: 0)!
    public let rawValue: Int

    public init?(rawValue: Int) {
        guard rawValue >= 0 else { return nil }
        self.rawValue = rawValue
    }
}

public struct ShiftDay: Equatable, Sendable {
    public let date: String
    public let minutes: Int
}

public enum Time {
    private struct Stamp {
        let date: String
        let minute: Int
        let offset: Int
    }

    private struct Bounds {
        let start: Stamp
        let end: Stamp
        var elapsed: Int { end.minute - start.minute }
    }

    private enum ZoneClock {
        case fixed(Int)
        case named(TimeZone)

        private static let offsetIdentifier = regex(#"\A([+-])([01][0-9]|2[0-3])(?::?([0-5][0-9]))?\z"#)
        private static let identifiers = Dictionary(
            TimeZone.knownTimeZoneIdentifiers.map { ($0.lowercased(), $0) } + [("utc", "UTC"), ("gmt", "GMT")],
            uniquingKeysWith: { first, _ in first }
        )
        private static let firstFourDigitYear = Time.firstEpochDay * minutesPerDay
        private static let endOfFourDigitYears = (Time.lastEpochDay + 1) * minutesPerDay

        init?(_ zone: String) {
            if let match = Self.offsetIdentifier.first(in: zone) {
                let minutes = Int(match[2]!)! * 60 + Int(match[3] ?? "0")!
                self = .fixed(match[1] == "-" ? -minutes : minutes)
            } else {
                let lower = zone.lowercased()
                guard !lower.hasPrefix("gmt+"), !lower.hasPrefix("gmt-"),
                      let timeZone = TimeZone(identifier: Self.identifiers[lower] ?? zone) else { return nil }
                self = .named(timeZone)
            }
        }

        func offset(at minute: Int) throws -> Int {
            let offset = rawOffset(at: minute)
            guard (Self.firstFourDigitYear..<Self.endOfFourDigitYears).contains(minute + offset) else {
                throw LogicError.invalidDate
            }
            return offset
        }

        func date(at minute: Int) -> String {
            let local = minute + rawOffset(at: minute)
            let day = floorDivide(local, by: minutesPerDay)
            let date = DayRef.dateAtEpochDay(day)
            if (Self.firstFourDigitYear..<Self.endOfFourDigitYears).contains(local) { return date }

            // Intl uses an unpadded year of era. The shared clock takes the first ten characters.
            let year = Int(date.dropLast(6))!
            let yearOfEra = year > 0 ? year : 1 - year
            let time = local - day * minutesPerDay
            let label = String(yearOfEra) + date.suffix(6) + String(format: "T%02d:%02d", time / 60, time % 60)
            return String(label.prefix(10))
        }

        private func rawOffset(at minute: Int) -> Int {
            switch self {
            case let .fixed(offset): return offset
            case let .named(timeZone):
                let instant = Date(timeIntervalSince1970: Double(minute * 60))
                return floorDivide(timeZone.secondsFromGMT(for: instant), by: 60)
            }
        }
    }

    private static let hhmm = #"(?:[01][0-9]|2[0-3]):[0-5][0-9]"#
    private static let zoneOffset = #"(?:Z|[+-]\#(hhmm))"#
    private static let timestamp = regex(#"\A([0-9]{4}-[0-9]{2}-[0-9]{2})T(\#(hhmm)):00(?:\.0+)?(\#(zoneOffset))\z"#)
    private static let extendedRoundedStamp = regex(#"\A\+010000-01-01T(\#(hhmm))(\#(zoneOffset))\z"#)
    private static let timeOfDay = regex(#"\A\#(hhmm)\z"#)
    private static let fixedOffset = regex(#"\A\#(zoneOffset)\z"#)

    public static func shiftMinutes(_ shift: TimedShift) -> Int? {
        bounds(shift).map { $0.elapsed - shift.unpaidBreakMinutes }
    }

    public static func splitShiftDays(_ shift: TimedShift, timeZone: String? = nil) throws -> [ShiftDay]? {
        guard let bounds = bounds(shift) else { return nil }
        let clock = try zoneClock(timeZone)
        let firstDay = clock?.date(at: bounds.start.minute) ?? bounds.start.date
        let lastDay: String
        if let clock {
            lastDay = clock.date(at: bounds.end.minute - 1)
        } else if shift.end.dropFirst(11).prefix(5) == "00:00" {
            lastDay = try DayRef.addDays(bounds.end.date, -1)
        } else {
            lastDay = bounds.end.date
        }

        let work = bounds.elapsed - shift.unpaidBreakMinutes
        var date = firstDay
        var previousWork = 0
        var days: [ShiftDay] = []
        while date <= lastDay {
            let boundary: Int
            if date == lastDay {
                boundary = bounds.end.minute
            } else {
                boundary = try midnight(DayRef.addDays(date, 1), offset: bounds.start.offset, clock: clock)
            }
            // Allocate the break in proportion to elapsed time, rounding cumulative work once per boundary.
            let cumulative = Int(jsRound(Double(boundary - bounds.start.minute) * Double(work) / Double(bounds.elapsed)))
            days.append(ShiftDay(date: date, minutes: cumulative - previousWork))
            previousWork = cumulative
            date = try DayRef.addDays(date, 1)
        }
        return days
    }

    public static func localStamp(_ date: String, time: String, zone: String) throws -> String? {
        guard isValidTime(time), let day = DayRef.epochDay(date) else { return nil }
        let local = day * minutesPerDay + clockMinute(time)
        if fixedOffset.first(in: zone) != nil { return printStamp(local - offsetMinutes(zone), offset: offsetMinutes(zone)) }
        guard let clock = ZoneClock(zone) else { throw LogicError.invalidTimeZone(zone) }
        let offsets = try Set([local - minutesPerDay, local, local + minutesPerDay].map { try clock.offset(at: $0) })
        let possible = try offsets.filter { try clock.offset(at: local - $0) == $0 }
        guard possible.count == 1, let offset = possible.first else { return nil }
        return printStamp(local - offset, offset: offset)
    }

    public static func roundShift(_ shift: TimedShift, step: RoundingMinutes, timeZone: String? = nil) throws -> TimedShift? {
        guard let bounds = bounds(shift) else { return nil }
        if step == .none { return shift }
        let clock = try zoneClock(timeZone)
        func round(_ point: Stamp) throws -> (minute: Int, text: String) {
            let size = step.rawValue
            let minute = Int(jsRound(Double(point.minute + point.offset) / Double(size))) * size - point.offset
            let offset = try clock?.offset(at: minute) ?? point.offset
            return (minute, printStamp(minute, offset: offset))
        }
        let start = try round(bounds.start)
        let end = try round(bounds.end)
        guard end.minute - start.minute >= shift.unpaidBreakMinutes else { return nil }
        return TimedShift(start: start.text, end: end.text, unpaidBreakMinutes: shift.unpaidBreakMinutes,
                          planned: shift.planned, struck: shift.struck)
    }

    static func isValidTime(_ time: String) -> Bool { timeOfDay.first(in: time) != nil }
    /// The epoch days of the first day of year 1000 and the last day of year 9999 (the four digit calendar).
    static let firstEpochDay = -354_285
    static let lastEpochDay = 2_932_896

    static func epochMinute(_ text: String) -> Int? {
        if let minute = stamp(text)?.minute { return minute }
        // Rounding can cross the end of year 9999. JavaScript's Date.parse still
        // recognizes the extended timestamp, so payTotals can reject it as a shift.
        guard let match = extendedRoundedStamp.first(in: text) else { return nil }
        let day = lastEpochDay + 1
        return day * minutesPerDay + clockMinute(match[1]!) - offsetMinutes(match[2]!)
    }

    private static func clockMinute(_ time: String) -> Int {
        Int(time.prefix(2))! * 60 + Int(time.suffix(2))!
    }

    private static func offsetMinutes(_ offset: String) -> Int {
        offset == "Z" ? 0 : clockMinute(String(offset.dropFirst())) * (offset.hasPrefix("-") ? -1 : 1)
    }

    private static func stamp(_ text: String) -> Stamp? {
        guard let match = timestamp.first(in: text), let date = match[1], let day = DayRef.epochDay(date),
              let time = match[2], let zone = match[3] else { return nil }
        let offset = offsetMinutes(zone)
        return Stamp(date: date, minute: day * minutesPerDay + clockMinute(time) - offset, offset: offset)
    }

    private static func bounds(_ shift: TimedShift) -> Bounds? {
        guard let start = stamp(shift.start), let end = stamp(shift.end) else { return nil }
        let elapsed = end.minute - start.minute
        guard elapsed > 0, (0...elapsed).contains(shift.unpaidBreakMinutes) else { return nil }
        return Bounds(start: start, end: end)
    }

    private static func zoneClock(_ zone: String?) throws -> ZoneClock? {
        guard let zone, !zone.isEmpty else { return nil }
        guard let clock = ZoneClock(zone) else { throw LogicError.invalidTimeZone(zone) }
        return clock
    }

    private static func midnight(_ date: String, offset: Int, clock: ZoneClock?) throws -> Int {
        guard let day = DayRef.epochDay(date) else { throw LogicError.invalidDate }
        let local = day * minutesPerDay
        guard let clock else { return local - offset }
        // Find the first minute on the date, including when a clock skips midnight.
        var low = local - minutesPerDay
        var high = local + minutesPerDay
        while high - low > 1 {
            let middle = floorDivide(low + high, by: 2)
            if clock.date(at: middle) < date {
                low = middle
            } else {
                high = middle
            }
        }
        return high
    }

    private static func printStamp(_ minute: Int, offset: Int) -> String {
        let local = minute + offset
        let day = floorDivide(local, by: minutesPerDay)
        let clock = local - day * minutesPerDay
        let sign = offset < 0 ? "-" : "+"
        let iso = DayRef.dateAtEpochDay(day) + String(format: "T%02d:%02d:00", clock / 60, clock % 60)
        return iso.prefix(19) + String(format: "%@%02d:%02d", sign, abs(offset) / 60, abs(offset) % 60)
    }
}
