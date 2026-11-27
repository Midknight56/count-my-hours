import Foundation

public struct ShiftAnswer: Codable, Equatable, Sendable {
    public let shifts: [Item]

    public init(shifts: [Item]) {
        self.shifts = shifts
    }

    public struct Item: Codable, Equatable, Sendable {
        public let dayRef: String
        public let start: String
        public let end: String
        public let breakMinutes: Int
        public let quotes: Quotes

        enum CodingKeys: String, CodingKey {
            case start, end, quotes
            case dayRef = "day_ref"
            case breakMinutes = "break_min"
        }

        public init(dayRef: String, start: String, end: String, breakMinutes: Int, quotes: Quotes) {
            self.dayRef = dayRef
            self.start = start
            self.end = end
            self.breakMinutes = breakMinutes
            self.quotes = quotes
        }
    }

    public struct Quotes: Codable, Equatable, Sendable {
        public let start: String
        public let end: String
        public let breakMinutes: String?

        enum CodingKeys: String, CodingKey {
            case start, end
            case breakMinutes = "break_min"
        }

        public init(start: String, end: String, breakMinutes: String? = nil) {
            self.start = start
            self.end = end
            self.breakMinutes = breakMinutes
        }
    }
}

public struct ProposedShift: Codable, Equatable, Sendable {
    public let date: String
    public let start: String
    public let end: String
    public let unpaidBreakMinutes: Int

    enum CodingKeys: String, CodingKey {
        case date, start, end
        case unpaidBreakMinutes = "unpaid_break_min"
    }
}

public struct CloudLine: Codable, Equatable, Sendable {
    public let line: String
    public let date: String
    public let weekday: String

    public init(line: String, date: String, weekday: String) {
        self.line = line
        self.date = date
        self.weekday = weekday
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.line.literallyEquals(rhs.line) && lhs.date.literallyEquals(rhs.date) && lhs.weekday.literallyEquals(rhs.weekday)
    }
}

public enum ShiftCheck {
    private static let writtenTime = regex(
        #"(?<![A-Za-z0-9_])([0-9]{1,2})(?::([0-5][0-9]))?(?:\#(jsSpace)*([ap])(?:\.?m\.?)?(?![A-Za-z0-9_]))?(?![0-9:]|m\b)"#,
        options: .caseInsensitive
    )
    private static let timePart = regex(#"[\p{L}\p{N}:]"#)
    // Keep the names in longest-first order when one contains another. The morning phrases have no day offset.
    private static let relativeDay = regex(
        #"(?<![\p{L}\p{M}\p{N}_])(?:(?:la|esta|esa|aquella|cada|una|toda|alguna|otra|media|de)\s+mañana|"# +
        #"(avant[\s\u2010\u2011-]hier|anteayer|antier|antes\s+de\s+ayer|day\s+before\s+yesterday)|(yesterday|hier|ayer)|(today|aujourd['’]hui|hoy)|"# +
        #"(après[\s\u2010\u2011-]demain|pasado\s+mañana)|(demain|mañana))(?![\p{L}\p{M}\p{N}_])"#
    )
    private static let dayOffsets = [-2, -1, 0, 2, 1]

    private static func relativeDayOffsets(_ line: String) -> [Int] {
        relativeDay.all(in: line.precomposedStringWithCanonicalMapping.lowercased()).compactMap { match in
            dayOffsets.indices.first { match[$0 + 1] != nil }.map { dayOffsets[$0] }
        }
    }
    private static let attachedHalf = regex(#"\A[ap](?![A-Za-z0-9_])"#, options: .caseInsensitive)
    private static let meridiem = regex(
        #"\A\#(jsSpace)+(?:[ap]\.?m\.?(?:(?<=[A-Za-z0-9_])(?![A-Za-z0-9_])|(?<![A-Za-z0-9_])(?=[A-Za-z0-9_]))|in the (?:morning|afternoon|evening)(?![A-Za-z0-9_]))"#,
        options: .caseInsensitive
    )
    private static let halfHour = regex(#"(?<![A-Za-z0-9_])(?:half(?:[ -]an?)?|a half)[ -]hour(?![A-Za-z0-9_])"#, options: .caseInsensitive)
    private static let oneHour = regex(#"(?<![A-Za-z0-9_])(?:a|one)[ -]hour(?![A-Za-z0-9_])"#, options: .caseInsensitive)
    private static let quarterHour = regex(
        #"(?<![A-Za-z0-9_])(?:a[ -])?quarter(?:[ -]of)?(?:[ -]an?)?[ -]hour(?![A-Za-z0-9_])"#,
        options: .caseInsensitive
    )
    private static let numericBreak = regex(
        #"(?<![A-Za-z0-9_])([0-9]+(?:\.[0-9]+)?)[ -]*(minutes?|mins?|hours?|hrs?)(?![A-Za-z0-9_])"#,
        options: .caseInsensitive
    )
    private static let attachedBreakMinutes = regex(#"\b([0-9]+(?:\.[0-9]+)?)m\b"#, options: .caseInsensitive)
    private static let ones = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
    private static let small = ones + ["ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
    private static let tens = ["twenty", "thirty", "forty", "fifty"]
    private static let tensWord = regex(
        #"(?<![A-Za-z0-9_])(\#(tens.joined(separator: "|")))(?:[ -](\#(ones.joined(separator: "|"))))?(?![A-Za-z0-9_])"#
    )
    private static let smallWord = regex(#"(?<![A-Za-z0-9_])(?:\#(small.joined(separator: "|")))(?![A-Za-z0-9_])"#)
    private static let pastTo = regex(#"(?<![A-Za-z0-9_])(?:a )?(quarter|half) (past|to) ([0-9]{1,2})(?![A-Za-z0-9_])"#)
    private static let oClock = regex(#"(?<![A-Za-z0-9_])([0-9]{1,2}) ?o['’]? ?clock(?![A-Za-z0-9_])"#)
    private static let hourMinute = regex(#"(?<![0-9:])([0-9]{1,2}) (?:(?:oh|o) ([0-9])|([1-5][0-9]))(?![0-9:])"#)
    private static let dayHalf = regex(#"(?<![A-Za-z0-9_])in the (morning|afternoon|evening)(?![A-Za-z0-9_])"#)

    /// A rejected proposal leaves the original line available for the pickers.
    public static func checkShiftLine(_ line: String, answer: ShiftAnswer, today: String, zone: String,
                                      deviceAnswer: Bool = false) throws -> [ProposedShift]? {
        let lower = line.lowercased()
        let source = line as NSString
        let offsets = deviceAnswer ? relativeDayOffsets(line) : []
        let written = DayRef.lineDates(line, today: today)
        let only = written.count == 1 && written[0].count == 1 ? written[0][0] : nil
        func dated(_ ref: String) -> String? {
            if let only { return only }
            guard let named = DayRef.resolveDayRef(ref, today: today) else { return nil }
            // With multiple readings, keep the model's date only if the line supports it.
            if !written.isEmpty {
                return written.contains { $0.contains(named) } ? named : nil
            }
            let ref = ref.lowercased()
            return ref == "today" || lower.literallyContains(ref) ? named : nil
        }

        var shifts: [ProposedShift] = []
        var checkedTimes: [(begin: Int, finish: Int)] = []
        var previousEnd = 0
        for (index, item) in answer.shifts.enumerated() {
            let firstQuoteEnd = timeQuoteEnd(in: line, quote: item.quotes.start, time: item.start, from: previousEnd)
            guard let firstQuoteEnd,
                  let endQuoteEnd = timeQuoteEnd(in: line, quote: item.quotes.end, time: item.end, from: firstQuoteEnd) else { return nil }
            guard (0...maxSafeInteger).contains(item.breakMinutes) else { return nil }

            // The break the line writes wins over the model's number; a break of 0 no longer passes when one is written.
            var nextStart = source.length
            if index + 1 < answer.shifts.count {
                let next = answer.shifts[index + 1]
                nextStart = timeQuoteEnd(in: line, quote: next.quotes.start, time: next.start, from: endQuoteEnd)
                    .map { $0 - (next.quotes.start as NSString).length } ?? endQuoteEnd
            }
            let breakRegionEnd = max(endQuoteEnd, nextStart)
            let region = source.substring(with: NSRange(location: previousEnd, length: max(0, breakRegionEnd - previousEnd)))
            let writtenBreak = ShiftRules.readWrittenBreak(region)
            previousEnd = breakRegionEnd
            if writtenBreak == nil, item.breakMinutes > 0 {
                let evidence = item.quotes.breakMinutes ?? line
                guard line.literallyContains(evidence),
                      breakAppears(in: evidence, minutes: item.breakMinutes,
                                   hasBreakQuote: item.quotes.breakMinutes != nil) else { return nil }
            }
            let pause = writtenBreak ?? item.breakMinutes

            guard let date = dated(item.dayRef) else { return nil }
            // Relative words can veto a proposal. They never supply its date.
            if !offsets.isEmpty {
                guard let current = DayRef.epochDay(today), let proposed = DayRef.epochDay(date),
                      offsets.allSatisfy({ $0 == proposed - current }) else { return nil }
            }
            let endDate = item.end <= item.start ? try DayRef.addDays(date, 1) : date
            guard let start = try Time.localStamp(date, time: item.start, zone: zone),
                  let end = try Time.localStamp(endDate, time: item.end, zone: zone) else { return nil }

            let timing = TimedShift(start: start, end: end, unpaidBreakMinutes: pause)
            guard let minutes = Time.shiftMinutes(timing), (1...(16 * 60)).contains(minutes) else { return nil }
            if deviceAnswer {
                guard let begin = Time.epochMinute(start), let finish = Time.epochMinute(end),
                      !checkedTimes.contains(where: { begin < $0.finish && $0.begin < finish }) else { return nil }
                checkedTimes.append((begin, finish))
            }
            shifts.append(ProposedShift(date: date, start: start, end: end, unpaidBreakMinutes: pause))
        }
        return shifts
    }

    public static func cloudPreview(_ line: String, today: String, deviceOnly: DeviceOnlyText) -> CloudLine? {
        guard let weekday = try? DayRef.weekday(today),
              !RuleCheck.containsPrivateText(line, values: deviceOnly.documents) else { return nil }
        let clean = RuleCheck.removeNames(line, fields: deviceOnly).jsTrimmed
        guard !clean.isEmpty, !RuleCheck.containsDeviceOnly(clean, fields: deviceOnly) else { return nil }
        return CloudLine(line: clean, date: today, weekday: DayRef.weekdays[weekday])
    }

    public static func cloudBody(_ line: String, today: String, deviceOnly: DeviceOnlyText, shownAndApproved: CloudLine?) -> CloudLine? {
        guard let preview = cloudPreview(line, today: today, deviceOnly: deviceOnly), preview == shownAndApproved else { return nil }
        return preview
    }

    private static func spokenNumbers(_ text: String) -> String {
        let joined = tensWord.substituting(in: text.lowercased()) { match in
            let ten = (tens.firstIndex(of: match[1]!)! + 2) * 10
            let one = match[2].map { ones.firstIndex(of: $0)! + 1 } ?? 0
            return String(ten + one)
        }
        return smallWord.substituting(in: joined) { match in
            String(small.firstIndex(of: match[0]!)! + 1)
        }
    }

    private static func spokenTimes(_ quote: String) -> String {
        var text = spokenNumbers(quote)
            .replacingOccurrences(of: "noon", with: "12:00 pm")
            .replacingOccurrences(of: "midday", with: "12:00 pm")
            .replacingOccurrences(of: "midnight", with: "12:00 am")
        text = pastTo.substituting(in: text) { match in
            let hour = Int(match[3]!)!
            guard (1...12).contains(hour) else { return match[0]! }
            if match[2] == "past" { return "\(hour):\(match[1] == "half" ? "30" : "15")" }
            if match[1] == "quarter" { return "\(hour == 1 ? 12 : hour - 1):45" }
            return match[0]!
        }
        text = oClock.replacing(in: text, with: "$1")
        text = hourMinute.substituting(in: text) { match in
            let minutes = match[2].map { "0" + $0 } ?? match[3]!
            return "\(match[1]!):\(minutes)"
        }
        return dayHalf.substituting(in: text) { $0[1] == "morning" ? "am" : "pm" }
    }

    private static func timeAppears(in quote: String, time: String) -> Bool {
        guard Time.isValidTime(time) else { return false }
        let hour = Int(time.prefix(2))!
        let minute = Int(time.suffix(2))!
        for match in writtenTime.all(in: spokenTimes(quote)) {
            let sourceHour = Int(match[1]!)!
            guard Int(match[2] ?? "0") == minute else { continue }
            if let letter = match[3]?.lowercased() {
                let twentyFourHour = sourceHour % 12 + (letter == "p" ? 12 : 0)
                if (1...12).contains(sourceHour), twentyFourHour == hour { return true }
            } else if sourceHour == hour || ((1...12).contains(sourceHour) && sourceHour == (hour + 11) % 12 + 1) {
                return true
            }
        }
        return false
    }

    private static func timeQuoteEnd(in line: String, quote: String, time: String, from: Int) -> Int? {
        guard !quote.jsTrimmed.isEmpty else { return nil }
        let source = line as NSString
        let quoted = quote as NSString
        var cursor = from
        while cursor < source.length {
            let range = source.range(of: quote, options: .literal, range: NSRange(location: cursor, length: source.length - cursor))
            guard range.location != NSNotFound else { break }
            let end = NSMaxRange(range)
            cursor = range.location + 1
            let tail = source.substring(from: end)
            let attached = quote.last?.isASCII == true && quote.last?.isNumber == true
                ? attachedHalf.first(in: tail)?[0] : nil
            if (isTimePart(source, at: range.location - 1) && isTimePart(quoted, at: 0)) ||
                (attached == nil && isTimePart(source, at: end) && isTimePart(quoted, at: quoted.length - 1)) { continue }
            // A quote must still agree with an adjacent time of day.
            let suffix = attached ?? meridiem.first(in: tail)?[0] ?? ""
            if timeAppears(in: quote + suffix, time: time) { return end }
        }
        return nil
    }

    private static func isTimePart(_ text: NSString, at index: Int) -> Bool {
        guard index >= 0, index < text.length else { return false }
        return timePart.first(in: text.substring(with: NSRange(location: index, length: 1))) != nil
    }

    private static func breakAppears(in quote: String, minutes: Int, hasBreakQuote: Bool) -> Bool {
        if halfHour.first(in: quote) != nil { return minutes == 30 }
        if oneHour.first(in: quote) != nil { return minutes == 60 }
        if quarterHour.first(in: quote) != nil { return minutes == 15 }
        let written = numericBreak.all(in: spokenNumbers(quote)).contains { match in
            let value = Double(match[1]!)!
            let unit = match[2]!.lowercased().hasPrefix("h") ? 60.0 : 1.0
            return value * unit == Double(minutes)
        }
        return written || (hasBreakQuote && attachedBreakMinutes.all(in: quote).contains {
            $0[1].flatMap(Double.init) == Double(minutes)
        })
    }
}
