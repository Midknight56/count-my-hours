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

    private static func quoteIsGrounded(_ quote: String, sourceText: String?) -> Bool {
        !quote.jsTrimmed.isEmpty && (sourceText?.literallyContains(quote) ?? true)
    }

    private static func checkDate(_ field: Quoted<String>?, sourceText: String?) -> Quoted<String>? {
        guard let field, quoteIsGrounded(field.quote, sourceText: sourceText), let date = DayRef.writtenDate(field.value),
              dateInQuote.all(in: field.quote).contains(where: { DayRef.writtenDate($0[0]!) == date }) else { return nil }
        return Quoted(value: date, quote: field.quote)
    }

    private static func checkNumber(_ field: Quoted<Double>?, sourceText: String?, max: Double, units: Double) -> Quoted<Int>? {
        guard let field, quoteIsGrounded(field.quote, sourceText: sourceText),
              field.value.isFinite, (0...max).contains(field.value) else { return nil }
        let digits = dateInQuote.replacing(in: field.quote, with: " ")
        let grounded = numberInQuote.all(in: digits).contains {
            Double($0[0]!.filter { $0 != "," }) == field.value
        }
        guard grounded, let whole = Int(exactly: jsRound(field.value * units)), whole <= maxSafeInteger else { return nil }
        return Quoted(value: whole, quote: field.quote)
    }
}
