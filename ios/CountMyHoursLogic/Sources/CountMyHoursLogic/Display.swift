import Foundation

/// Fixed English display forms shared by all platforms.
public struct Display: Sendable {
    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                                 "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    private static let datePattern = regex(#"^([0-9]{4})-([0-9]{2})-([0-9]{2})"#)
    private static let timePattern = regex(#"T([0-9]{2}):([0-9]{2})"#)
    private let strings: [String: String]

    public init(strings: [String: String]) {
        self.strings = strings
    }

    public static func formatDay(_ date: String) throws -> String {
        try dayParts(date).day
    }

    public func formatDateRange(_ start: String, _ end: String) throws -> String {
        let first = try Self.dayParts(start)
        if start.utf16.prefix(10).elementsEqual(end.utf16.prefix(10)) { return first.day }
        let last = try Self.dayParts(end)
        if first.year != last.year {
            return try range("\(first.day), \(first.year)", "\(last.day), \(last.year)")
        }
        return try range(first.day, last.day)
    }

    /// Uses the clock time written on the stamp, including on a clock change night.
    public static func formatTime(_ stamp: String) throws -> String {
        guard let match = timePattern.first(in: stamp),
              let hour = match[1].flatMap(Int.init), let minute = match[2] else { throw LogicError.invalidShift }
        let twelve = (hour + 11) % 12 + 1
        return "\(twelve):\(minute) \(hour < 12 ? "AM" : "PM")"
    }

    public func formatTimeRange(_ start: String, _ end: String) throws -> String {
        try range(Self.formatTime(start), Self.formatTime(end))
    }

    public func formatWeekOf(_ date: String) throws -> String {
        let template = try template("s09.week")
        return Self.fill(template, "{date}", with: try Self.formatDay(date))
    }

    public static func formatStamp(_ stamp: String) throws -> String {
        try "\(formatDay(stamp)), \(formatTime(stamp))"
    }

    private static func dayParts(_ date: String) throws -> (year: String, day: String) {
        guard let match = datePattern.first(in: date), let year = match[1],
              let month = match[2].flatMap(Int.init), (1...months.count).contains(month),
              let day = match[3].flatMap(Int.init) else { throw LogicError.invalidDate }
        return (year, "\(months[month - 1]) \(day)")
    }

    private func range(_ start: String, _ end: String) throws -> String {
        let text = Self.fill(try template("range"), "{start}", with: start)
        return Self.fill(text, "{end}", with: end)
    }

    private func template(_ key: String) throws -> String {
        guard let template = strings[key] else { throw LogicError.missingDomainString(key) }
        return template
    }

    private static func fill(_ template: String, _ slot: String, with value: String) -> String {
        guard let range = template.range(of: slot, options: .literal) else { return template }
        return template.replacingCharacters(in: range, with: value)
    }
}
