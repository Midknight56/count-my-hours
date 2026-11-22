public struct ScheduleAnswer: Codable, Equatable, Sendable {
    public let days: [Day]

    public init(days: [Day]) {
        self.days = days
    }

    public struct Day: Codable, Equatable, Sendable {
        public let day: String
        public let start: String
        public let end: String

        public init(day: String, start: String, end: String) {
            self.day = day
            self.start = start
            self.end = end
        }
    }
}

public enum ScheduleCheck {
    /// Return proposals for confirmation before saving planned shifts.
    public static func checkSchedule(_ answer: ScheduleAnswer) -> [ScheduleAnswer.Day] {
        answer.days.filter {
            !$0.day.jsTrimmed.isEmpty && Time.isValidTime($0.start) && Time.isValidTime($0.end) && $0.start != $0.end
        }
    }
}
