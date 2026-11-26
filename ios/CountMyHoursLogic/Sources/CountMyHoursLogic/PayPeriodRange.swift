import Foundation

enum PayPeriodRange {
    enum Side { case start, end }

    private static let month = #"(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\.?"#
    private static let day = #"[0-9]{1,2}(?:st|nd|rd|th)?"#
    private static let year = #"(?:,[ \t]*|[ \t]+)([0-9]{4})"#
    private static let through = #"\s*(?:[-–—]|\b(?:to|through|thru|until)\b)\s*"#
    private static let shortDay = regex(#"\A([0-9]{1,2})(?:st|nd|rd|th)?\z"#, options: .caseInsensitive)
    private static let patterns = [
        #"\b(\#(month)\s+\#(day))(?:\#(year))?\#(through)((?:\#(month)\s+)?\#(day))\#(year)\b"#,
        #"\b(\#(day)(?:\s+\#(month))?)(?:\#(year))?\#(through)(\#(day)\s+\#(month))\#(year)\b"#,
    ].map { regex($0, options: .caseInsensitive) }
    private static let slashToken = #"(?<![0-9/])[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}(?![0-9/])"#
    private static let slashDates = regex(slashToken)
    private static let slashRange = regex(#"(\#(slashToken))\#(through)(\#(slashToken))"#, options: .caseInsensitive)
    private static let slashValue = regex(#"\A\#(slashToken)\z"#)

    /// A slash range can establish its own order even when one endpoint is ambiguous in isolation.
    static func slashPeriod(start: Quoted<String>?, end: Quoted<String>?, source: String?)
        -> (Quoted<String>?, Quoted<String>?)? {
        let fields = [start, end]
        let evidence = source ?? fields.map { $0?.quote ?? "" }.joined(separator: "\n\n")
        var candidates: [[[Int]]: Set<Int>] = [:]
        for match in slashRange.all(in: evidence) {
            let supported = fields.indices.filter { index in
                fields[index].map { evidenceCovers($0.quote, in: evidence, token: match.result.range(at: index + 1)) } ?? false
            }
            if !supported.isEmpty {
                candidates[[parts(match[1]!), parts(match[2]!)], default: []].formUnion(supported)
            }
        }
        if candidates.isEmpty, source == nil {
            let tokens = fields.map { slashDates.all(in: $0?.quote ?? "") }
            if tokens.allSatisfy({ $0.count == 1 }) {
                candidates[tokens.map { parts($0[0][0]!) }] = [0, 1]
            }
        }
        guard !candidates.isEmpty else { return nil }
        guard candidates.count == 1, let (tokens, supported) = candidates.first else { return (nil, nil) }
        let dayFirst = tokens.contains { $0[0] > 12 }
        let monthFirst = tokens.contains { $0[1] > 12 }
        guard dayFirst != monthFirst else { return (nil, nil) }
        let dates = tokens.compactMap { part -> String? in
            guard part[2] > 0 else { return nil }
            let month = part[dayFirst ? 1 : 0]
            let day = part[dayFirst ? 0 : 1]
            return DayRef.writtenDate(String(format: "%04d-%02d-%02d", part[2], month, day))
        }
        guard dates.count == 2, let first = DayRef.epochDay(dates[0]), let last = DayRef.epochDay(dates[1]),
              (1...62).contains(last - first) else { return (nil, nil) }

        func checked(_ index: Int) -> Quoted<String>? {
            guard supported.contains(index), let field = fields[index] else { return nil }
            let value = field.value.jsTrimmed
            let sameDate = slashValue.first(in: value) != nil
                ? parts(value) == tokens[index] : DayRef.writtenDate(value) == dates[index]
            return sameDate ? Quoted(value: dates[index], quote: field.quote) : nil
        }
        return (checked(0), checked(1))
    }

    private static func parts(_ token: String) -> [Int] {
        token.split(separator: "/").compactMap { Int($0) }
    }

    private static func monthDay(_ words: String, other: String) -> String? {
        if let date = DayRef.writtenDate(words, currentYear: "2000") { return String(date.dropFirst(5)) }
        guard let day = shortDay.first(in: words)?[1].flatMap(Int.init),
              let date = DayRef.writtenDate(other, currentYear: "2000") else { return nil }
        return String(date.dropFirst(5).prefix(3)) + String(format: "%02d", day)
    }

    /// A range supplies the year only when the quote covers the endpoint it claims.
    static func date(in text: String, quote: String, value: String, side: Side) -> String? {
        let dates = patterns.flatMap { $0.all(in: text) }.compactMap { match -> String? in
            guard let first = match[1], let last = match[3], let lastYear = match[4],
                  let start = monthDay(first, other: last), let end = monthDay(last, other: first) else { return nil }
            let firstYear = match[2] ?? String(format: "%04d", Int(lastYear)! - (start > end ? 1 : 0))
            guard let startDate = DayRef.writtenDate(firstYear + "-" + start),
                  let endDate = DayRef.writtenDate(lastYear + "-" + end),
                  startDate <= endDate else { return nil }
            let date = side == .start ? startDate : endDate
            let endpoint = match.result.range(at: side == .start ? 1 : 3)
            guard DayRef.writtenDate(value, currentYear: String(date.prefix(4))) == date,
                  evidenceCovers(quote, in: text, token: endpoint) else { return nil }
            return date
        }
        return Set(dates).count == 1 ? dates.first : nil
    }
}
