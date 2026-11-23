import Foundation

public enum DayRef {
    static let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    private static let months = [
        "january", "february", "march", "april", "may", "june", "july", "august",
        "september", "october", "november", "december",
    ]
    private static let isoDate = regex(#"\A([0-9]{4})-([0-9]{2})-([0-9]{2})\z"#)
    private static let yearFirst = regex(#"\A([0-9]{4})[/-]([0-9]{1,2})[/-]([0-9]{1,2})\z"#)
    private static let numericDate = regex(#"\A([0-9]{1,2})[/-]([0-9]{1,2})(?:[/-]([0-9]{4}))?\z"#)
    private static let monthFirst = regex(
        #"\A([a-z]+)\.?\#(jsSpace)+([0-9]{1,2})(?:st|nd|rd|th)?(?:,?\#(jsSpace)+([0-9]{4}))?\z"#
    )
    private static let dayFirst = regex(
        #"\A([0-9]{1,2})(?:st|nd|rd|th)?\#(jsSpace)+([a-z]+)\.?(?:,?\#(jsSpace)+([0-9]{4}))?\z"#
    )
    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()
    private static let daysPerCycle = 146_097
    private static let dayAt1600 = -135_140

    public static func dateMillis(_ date: String) -> Int? {
        epochDay(date).map { $0 * 86_400_000 }
    }

    static func epochDay(_ date: String) -> Int? {
        guard let match = isoDate.first(in: date),
              let year = match[1].flatMap(Int.init), let month = match[2].flatMap(Int.init),
              let day = match[3].flatMap(Int.init) else { return nil }

        // Use complete Gregorian cycles to avoid Foundation's Julian cutover for early dates.
        let cycles = max(0, (1999 - year) / 400)
        let shiftedYear = year + cycles * 400
        guard let instant = utc.date(from: DateComponents(year: shiftedYear, month: month, day: day)) else { return nil }
        let actual = utc.dateComponents([.year, .month, .day], from: instant)
        guard actual.year == shiftedYear, actual.month == month, actual.day == day else { return nil }
        return Int(instant.timeIntervalSince1970 / 86_400) - cycles * daysPerCycle
    }

    static func dateAtEpochDay(_ day: Int) -> String {
        let cycles = max(0, floorDivide(day - dayAt1600, by: daysPerCycle) * -1)
        let shiftedDay = day + cycles * daysPerCycle
        let instant = Date(timeIntervalSince1970: Double(shiftedDay * 86_400))
        let components = utc.dateComponents([.year, .month, .day], from: instant)
        let year = components.year! - cycles * 400
        let yearText = (0...9999).contains(year)
            ? String(format: "%04d", year)
            : String(format: "%@%06d", year < 0 ? "-" : "+", abs(year))
        return yearText + String(format: "-%02d-%02d", components.month!, components.day!)
    }

    public static func addDays(_ date: String, _ days: Int) throws -> String {
        guard let day = epochDay(date) else { throw LogicError.invalidDate }
        let (next, overflow) = day.addingReportingOverflow(days)
        guard !overflow, (-100_000_000...100_000_000).contains(next) else { throw LogicError.invalidDate }
        return String(dateAtEpochDay(next).prefix(10))
    }

    public static func weekday(_ date: String) throws -> Int {
        guard let day = epochDay(date) else { throw LogicError.invalidDate }
        return ((day + 4) % 7 + 7) % 7
    }

    public static func writtenDate(_ text: String, currentYear: String? = nil) -> String? {
        let word = text.jsTrimmed.lowercased()
        if epochDay(word) != nil { return word }
        if let match = yearFirst.first(in: word) {
            return calendarDate(year: match[1], month: match[2].flatMap(Int.init), day: match[3])
        }
        if let match = numericDate.first(in: word) {
            return calendarDate(year: match[3] ?? currentYear, month: match[1].flatMap(Int.init), day: match[2])
        }
        let named: (month: String?, day: String?, year: String?)
        if let match = monthFirst.first(in: word) {
            named = (match[1], match[2], match[3])
        } else if let match = dayFirst.first(in: word) {
            named = (match[2], match[1], match[3])
        } else {
            return nil
        }
        let month = months.firstIndex { $0 == named.month || String($0.prefix(3)) == named.month }
        return calendarDate(year: named.year ?? currentYear, month: month.map { $0 + 1 }, day: named.day)
    }

    public static func resolveDayRef(_ ref: String, today: String) -> String? {
        guard let todayWeekday = try? weekday(today) else { return nil }
        let word = ref.jsTrimmed.lowercased()
        if word == "today" { return today }
        if word == "yesterday" { return try? addDays(today, -1) }
        if let day = weekdays.firstIndex(where: { $0.lowercased() == word }) {
            return try? addDays(today, -((todayWeekday - day + 7) % 7))
        }
        return writtenDate(word, currentYear: String(today.prefix(4)))
    }

    private static func calendarDate(year: String?, month: Int?, day: String?) -> String? {
        guard let year, let month, let day, let dayNumber = Int(day) else { return nil }
        let date = year + String(format: "-%02d-%02d", month, dayNumber)
        return epochDay(date) == nil ? nil : date
    }
}
