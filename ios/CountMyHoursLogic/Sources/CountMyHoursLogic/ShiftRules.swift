import Foundation

/// The shift line read with no model: the common forms only, nil for anything it is not sure of.
public enum ShiftRules {
    private static let days = DayRef.weekdays.map { $0.lowercased() }
    private static let weekdayAtStart = regex(#"\A("# + days.joined(separator: "|") + #")\b[\s,:]*"#)
    private static let time = #"[0-9]{1,2}(?::[0-5][0-9])?(?:\s*[ap]m)?"#
    private static let range = regex(
        #"\b("# + time + #")(?:\s+(?:to|till|until)\s+|(?<=[0-9])\s*-\s*(?=[0-9]))("# + time + #")(?![A-Za-z0-9_:])"#
    )
    private static let clockedRange = regex(
        #"\bin\s+(?:at\s+)?([0-9]{1,2}:[0-5][0-9]\s*[ap]m?)\s+out\s+(?:at\s+)?([0-9]{1,2}:[0-5][0-9]\s*[ap]m?)(?![A-Za-z0-9_:])"#
    )
    private static let duration =
        #"[0-9]+(?:\.[0-9]+)?[ -]*(?:minutes?|mins?|m|hours?|hrs?)|half(?:[ -]an?)?[ -]hour|(?:an?|one)[ -]hour"#
    private static let marker = #"unpaid(?:\s+(?:lunch|break))?|lunch|break"#
    private static let beforeMarker = #"\s+(?:for\s+)?"#
    private static let afterMarker = #"(?:\s*:\s*|\s+(?:of\s+)?)"#
    private static let breakClause = regex(
        #"\b(?:a\s+)?(?:no\s+(?:unpaid\s+)?(?:lunch|break)"#
            + "|(?:" + duration + ")" + beforeMarker + #"paid\s+(?:lunch|break)"#
            + #"|paid\s+(?:lunch|break)(?:"# + afterMarker + "(?:" + duration + "))?"
            + "|(" + duration + ")" + beforeMarker + "(?:" + marker + ")"
            + "|(?:" + marker + ")" + afterMarker + "(" + duration + #"))\b"#
    )
    private static let clockText = regex(#"\A([0-9]{1,2})(?::([0-9][0-9]))?(?:\s*([ap])m?)?\z"#)
    private static let leadingNumber = regex(#"\A[0-9]+(?:\.[0-9]+)?"#)
    private static let hourUnit = regex(#"\A[ -]*h"#)
    private static let workedAtStart = regex(#"\A(?:(?:i\s+)?worked|clocked)\b\s*"#)
    private static let fromAtEnd = regex(#"\bfrom\s*\z"#)
    private static let separatorsAtEnd = regex(#"[\s,:]+\z"#)
    private static let joinerAtEnd = regex(#"\b(?:with|and)(?:\s+a)?\s*\z"#)
    private static let edges = regex(#"\A[\s,:]+|[\s,:.]+\z"#)
    private static let onlyDots = regex(#"\A[\s.]*\z"#)

    /// The one break the text writes, in minutes (0 for "no break" or a paid one), or nil when it writes none or several.
    public static func readWrittenBreak(_ line: String) -> Int? {
        let matches = writtenBreaks(line)
        return matches.count == 1 ? breakMinutes(matches[0][1] ?? matches[0][2]) : nil
    }

    /// A single shift with enough detail to fill the pickers.
    public static func readShiftByRules(_ line: String, today: String, zone: String) -> [ProposedShift]? {
        guard DayRef.dateMillis(today) != nil else { return nil }
        let text = line.jsTrimmed.lowercased()
        let source = text as NSString
        for hit in range.all(in: text) + clockedRange.all(in: text) {
            guard let from = hit[1], let to = hit[2] else { continue }
            let before = source.substring(to: hit.range.location)
            let after = source.substring(from: NSMaxRange(hit.range))
            var prefix = workedAtStart.replacing(in: before.jsTrimmed, with: "")
            prefix = separatorsAtEnd.replacing(in: fromAtEnd.replacing(in: prefix, with: ""), with: "")
            let breaks = writtenBreaks(after)
            guard breaks.count <= 1 else { continue }
            let written = breaks.first
            let rest = after as NSString
            let head = written.map { rest.substring(to: $0.range.location) } ?? after
            let suffix = edges.replacing(in: joinerAtEnd.replacing(in: head, with: ""), with: "")
            if let written, onlyDots.first(in: rest.substring(from: NSMaxRange(written.range))) == nil { continue }
            if !prefix.isEmpty && !suffix.isEmpty { continue }
            guard let date = day(prefix.isEmpty ? suffix : prefix, today: today),
                  let pause = written.map({ breakMinutes($0[1] ?? $0[2]) }) ?? 0,
                  let start = clock(from), let end = clock(to) else { continue }

            var finish = end.minutes
            let afternoon = finish + 720
            if !end.explicit, finish < start.minutes, start.hour <= 12, end.hour <= 11, afternoon > start.minutes {
                finish = afternoon
            }
            if finish == start.minutes || (finish < start.minutes && !end.explicit) { continue }
            let first: String?
            let last: String?
            do {
                first = try Time.localStamp(date, time: format(start.minutes), zone: zone)
                last = try Time.localStamp(finish < start.minutes ? DayRef.addDays(date, 1) : date, time: format(finish), zone: zone)
            } catch {
                return nil
            }
            guard let first, let last else { continue }
            let timing = TimedShift(start: first, end: last, unpaidBreakMinutes: pause)
            if let minutes = Time.shiftMinutes(timing), minutes > 0, minutes + pause <= 960 {
                return [ProposedShift(date: date, start: first, end: last, unpaidBreakMinutes: pause)]
            }
        }
        return nil
    }

    private static func writtenBreaks(_ line: String) -> [TextMatch] {
        breakClause.all(in: line.lowercased())
    }

    private static func breakMinutes(_ amount: String?) -> Int? {
        guard let amount else { return 0 }
        if amount.hasPrefix("half") { return 30 }
        guard let number = leadingNumber.first(in: amount)?[0], let value = Double(number) else { return 60 }
        let unit = hourUnit.first(in: String(amount.dropFirst(number.count))) != nil ? 60.0 : 1.0
        let minutes = value * unit
        return minutes.rounded() == minutes && abs(minutes) <= Double(maxSafeInteger) ? Int(minutes) : nil
    }

    private static func clock(_ text: String) -> (hour: Int, minutes: Int, explicit: Bool)? {
        guard let match = clockText.first(in: text), let hourText = match[1], let hour = Int(hourText) else { return nil }
        let half = match[3]
        if half != nil ? !(1...12).contains(hour) : hour > 23 { return nil }
        let minute = Int(match[2] ?? "0") ?? 0
        let base = half.map { hour % 12 + ($0 == "p" ? 12 : 0) } ?? hour
        return (hour, base * 60 + minute, half != nil || hour == 0 || hour > 12 || hourText.hasPrefix("0"))
    }

    private static func format(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    private static func day(_ text: String, today: String) -> String? {
        if text.isEmpty { return today }
        let named = weekdayAtStart.first(in: text)
        let rest = named.map { (text as NSString).substring(from: NSMaxRange($0.range)) } ?? text
        if rest.isEmpty { return named?[1].flatMap { DayRef.resolveDayRef($0, today: today) } }
        let date = rest == "today" || rest == "yesterday"
            ? DayRef.resolveDayRef(rest, today: today)
            : DayRef.writtenDate(rest, currentYear: String(today.prefix(4)))
        guard let date else { return nil }
        if let name = named?[1] {
            guard let weekday = try? DayRef.weekday(date), days[weekday] == name else { return nil }
        }
        return date
    }
}
