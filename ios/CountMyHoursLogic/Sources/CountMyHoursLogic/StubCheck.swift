import Foundation

public struct Quoted<Value: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    public let value: Value
    public let quote: String

    public init(value: Value, quote: String) {
        self.value = value
        self.quote = quote
    }
}

public struct StubAnswer: Codable, Equatable, Sendable {
    public let periodStart: Quoted<String>?
    public let periodEnd: Quoted<String>?
    public let regularHours: Quoted<Double>?
    public let overtimeHours: Quoted<Double>?
    public let rate: Quoted<Double>?
    public let gross: Quoted<Double>?

    enum CodingKeys: String, CodingKey {
        case rate, gross
        case periodStart = "period_start"
        case periodEnd = "period_end"
        case regularHours = "regular_hours"
        case overtimeHours = "overtime_hours"
    }

    public init(periodStart: Quoted<String>? = nil, periodEnd: Quoted<String>? = nil, regularHours: Quoted<Double>? = nil,
                overtimeHours: Quoted<Double>? = nil, rate: Quoted<Double>? = nil, gross: Quoted<Double>? = nil) {
        self.periodStart = periodStart
        self.periodEnd = periodEnd
        self.regularHours = regularHours
        self.overtimeHours = overtimeHours
        self.rate = rate
        self.gross = gross
    }

    public func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(periodStart, forKey: .periodStart)
        try fields.encode(periodEnd, forKey: .periodEnd)
        try fields.encode(regularHours, forKey: .regularHours)
        try fields.encode(overtimeHours, forKey: .overtimeHours)
        try fields.encode(rate, forKey: .rate)
        try fields.encode(gross, forKey: .gross)
    }
}

public struct CheckedStub: Codable, Equatable, Sendable {
    public let periodStart: Quoted<String>?
    public let periodEnd: Quoted<String>?
    public let regularMinutes: Quoted<Int>?
    public let overtimeMinutes: Quoted<Int>?
    public let rateCents: Quoted<Int>?
    public let grossCents: Quoted<Int>?

    enum CodingKeys: String, CodingKey {
        case periodStart = "period_start"
        case periodEnd = "period_end"
        case regularMinutes = "regular_minutes"
        case overtimeMinutes = "overtime_minutes"
        case rateCents = "rate_cents"
        case grossCents = "gross_cents"
    }

    public func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(periodStart, forKey: .periodStart)
        try fields.encode(periodEnd, forKey: .periodEnd)
        try fields.encode(regularMinutes, forKey: .regularMinutes)
        try fields.encode(overtimeMinutes, forKey: .overtimeMinutes)
        try fields.encode(rateCents, forKey: .rateCents)
        try fields.encode(grossCents, forKey: .grossCents)
    }
}

public enum StubCheck {
    private static let month = #"(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\.?"#
    private static let day = #"[0-9]{1,2}(?:st|nd|rd|th)?"#
    private static let dateInQuote = regex(
        #"(?<![A-Za-z0-9_])(?:[0-9]{4}[-/][0-9]{1,2}[-/][0-9]{1,2}|[0-9]{1,2}[-/][0-9]{1,2}[-/][0-9]{4}|\#(month)\#(jsSpace)+\#(day),?\#(jsSpace)+[0-9]{4}|\#(day)\#(jsSpace)+\#(month),?\#(jsSpace)+[0-9]{4})(?![A-Za-z0-9_])"#,
        options: .caseInsensitive
    )
    private static let numberInQuote = regex(
        #"(?<![A-Za-z0-9_.,+-])(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.[0-9]+)?(?![A-Za-z0-9_.,][0-9]|[0-9])"#
    )

    /// When reading a picture, show the source words beside each proposal for confirmation.
    public static func checkStub(_ answer: StubAnswer, sourceText: String? = nil) -> CheckedStub {
        var start = checkDate(answer.periodStart, sourceText: sourceText)
        var end = checkDate(answer.periodEnd, sourceText: sourceText)
        if let first = start, let last = end, first.value > last.value {
            start = nil
            end = nil
        }
        return CheckedStub(
            periodStart: start, periodEnd: end,
            regularMinutes: checkNumber(answer.regularHours, sourceText: sourceText, max: 400, units: 60),
            overtimeMinutes: checkNumber(answer.overtimeHours, sourceText: sourceText, max: 400, units: 60),
            rateCents: checkNumber(answer.rate, sourceText: sourceText, max: .infinity, units: 100),
            grossCents: checkNumber(answer.gross, sourceText: sourceText, max: .infinity, units: 100)
        )
    }

    /// A label alone can ground a value only on a single pasted line with one token of that kind.
    private static func wordsFor(_ quote: String, sourceText: String?, tokens: (String) -> [TextMatch],
                                 matches: (TextMatch) -> Bool) -> String? {
        guard !quote.jsTrimmed.isEmpty, sourceText?.literallyContains(quote) ?? true else { return nil }
        if tokens(quote).contains(where: matches) { return quote }

        let lines = sourceText?.replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n").filter { $0.literallyContains(quote) }
        guard let lines, lines.count == 1, let line = lines.first?.jsTrimmed, !line.isEmpty else { return nil }
        let found = tokens(line)
        guard found.count == 1, let token = found.first, matches(token) else { return nil }
        return line
    }

    private static func checkDate(_ field: Quoted<String>?, sourceText: String?) -> Quoted<String>? {
        guard let field, let date = DayRef.writtenDate(field.value),
              let words = wordsFor(field.quote, sourceText: sourceText, tokens: dateInQuote.all(in:), matches: {
                  DayRef.writtenDate($0[0]!) == date
              }) else { return nil }
        return Quoted(value: date, quote: words)
    }

    private static func checkNumber(_ field: Quoted<Double>?, sourceText: String?, max: Double, units: Double) -> Quoted<Int>? {
        guard let field, field.value.isFinite, (0...max).contains(field.value),
              let words = wordsFor(field.quote, sourceText: sourceText, tokens: { text in
                  numberInQuote.all(in: dateInQuote.replacing(in: text, with: " "))
              }, matches: {
                  Double($0[0]!.filter { $0 != "," }) == field.value
              }),
              let whole = Int(exactly: jsRound(field.value * units)), whole <= maxSafeInteger else { return nil }
        return Quoted(value: whole, quote: words)
    }
}
