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
