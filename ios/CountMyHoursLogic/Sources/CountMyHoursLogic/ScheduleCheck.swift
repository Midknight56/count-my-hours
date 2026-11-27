import Foundation

public struct ScheduleAnswer: Codable, Equatable, Sendable {
    public let days: [Day]

    public init(days: [Day]) {
        self.days = days
    }

    public struct Day: Codable, Equatable, Sendable {
        public let day: String
        public let start: String
        public let end: String
        public let startWritten: String?
        public let endWritten: String?

        enum CodingKeys: String, CodingKey {
            case day, start, end
            case startWritten = "start_written"
            case endWritten = "end_written"
        }

        public init(day: String, start: String, end: String, startWritten: String? = nil, endWritten: String? = nil) {
            self.day = day
            self.start = start
            self.end = end
            self.startWritten = startWritten
            self.endWritten = endWritten
        }
    }
}

public enum ScheduleCheck {
    private static let marked = regex(#"\A(0?[1-9]|1[0-2])(?::([0-5][0-9]))?\s*([ap])\.?m\.?\z"#, options: .caseInsensitive)
    private static let colon = regex(#"\A([0-9]|[01][0-9]|2[0-3]):([0-5][0-9])\z"#)
    private static let compact = regex(#"\A([01][0-9]|2[0-3])([0-5][0-9])\z"#)
    private static let placeholder = regex(#"\A<[^>]+>\z"#)

    /// Return proposals for confirmation before saving planned shifts.
    public static func checkSchedule(_ answer: ScheduleAnswer, device: Bool = false) -> [ScheduleAnswer.Day] {
        let rows: [(row: ScheduleAnswer.Day, needsTimes: Bool)] = answer.days.compactMap { row in
            let day = row.day.jsTrimmed
            guard !day.isEmpty, placeholder.first(in: day) == nil else { return nil }
            let blank = ScheduleAnswer.Day(day: row.day, start: "", end: "")
            if row.startWritten != nil || row.endWritten != nil {
                guard let start = checkedClock(row.startWritten, proposed: row.start),
                      let end = checkedClock(row.endWritten, proposed: row.end), start.clock != end.clock else {
                    return (blank, false)
                }
                let checked = ScheduleAnswer.Day(day: row.day, start: start.clock, end: end.clock)
                return (checked, (start.inferred || end.inferred) && !validDuration(start.clock, end.clock))
            }
            // Older device replies contain just the two converted times.
            guard Time.isValidTime(row.start), Time.isValidTime(row.end), row.start != row.end else { return nil }
            return (row, device && !validDuration(row.start, row.end))
        }
        var previousEnds: [String: Int] = [:]
        var conflicting: Set<String> = []
        if device {
            for (row, _) in rows where !row.start.isEmpty && !row.end.isEmpty {
                let key = dayKey(row.day)
                let begin = clockMinutes(row.start)
                if begin < previousEnds[key, default: 0] { conflicting.insert(key) }
                previousEnds[key] = begin + duration(row.start, row.end)
            }
        }
        return rows.map { row, needsTimes in
            needsTimes || (device && conflicting.contains(dayKey(row.day)))
                ? .init(day: row.day, start: "", end: "") : row
        }
    }

    private static func dayKey(_ day: String) -> String {
        day.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func checkedClock(_ written: String?, proposed: String) -> (clock: String, inferred: Bool)? {
        guard let text = written?.jsTrimmed else { return nil }
        if let match = marked.first(in: text), let hour = match[1].flatMap(Int.init) {
            let converted = hour % 12 + (match[3]?.lowercased() == "p" ? 12 : 0)
            return (String(format: "%02d", converted) + ":" + (match[2] ?? "00"), false)
        }
        if let match = compact.first(in: text), let hour = match[1], let minutes = match[2] {
            return (hour + ":" + minutes, false)
        }
        guard let match = colon.first(in: text), let hours = match[1], let hour = Int(hours),
              let minutes = match[2], let minute = Int(minutes) else { return nil }
        if hour == 0 || (hours.count == 2 && hours.hasPrefix("0")) || hour > 12 {
            return (String(format: "%02d", hour) + ":" + minutes, false)
        }
        guard Time.isValidTime(proposed), (hour * 60 + minute) % 720 == clockMinutes(proposed) % 720 else { return nil }
        return (proposed, true)
    }

    private static func validDuration(_ start: String, _ end: String) -> Bool {
        (15...960).contains(duration(start, end))
    }

    private static func duration(_ start: String, _ end: String) -> Int {
        (clockMinutes(end) - clockMinutes(start) + 1440) % 1440
    }

    private static func clockMinutes(_ clock: String) -> Int {
        Int(clock.prefix(2))! * 60 + Int(clock.suffix(2))!
    }
}
