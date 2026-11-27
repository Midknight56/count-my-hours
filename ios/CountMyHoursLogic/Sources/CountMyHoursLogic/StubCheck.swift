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

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        guard !fields.allKeys.isEmpty else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Expected pay stub fields."))
        }
        periodStart = try? fields.decode(Quoted<String>.self, forKey: .periodStart)
        periodEnd = try? fields.decode(Quoted<String>.self, forKey: .periodEnd)
        regularHours = Self.number(in: fields, key: .regularHours)
        overtimeHours = Self.number(in: fields, key: .overtimeHours)
        rate = Self.number(in: fields, key: .rate)
        gross = Self.number(in: fields, key: .gross)
    }

    private static let writtenNumber = regex(
        #"\A([+-]?)(\$?)([+-]?)((?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.[0-9]+)?)[ \t]*(.*)\z"#
    )
    private static let hourlySuffix = regex(#"\A(?:/[ \t]*(?:h|hr|hrs|hour)|per hour)\z"#)
    private static let hourUnits: Set<String> = ["", "h", "hr", "hrs", "hour", "hours"]

    private static func number(in fields: KeyedDecodingContainer<CodingKeys>, key: CodingKeys) -> Quoted<Double>? {
        enum EvidenceKey: String, CodingKey { case value, quote }
        let object = try? fields.nestedContainer(keyedBy: EvidenceKey.self, forKey: key)
        let quote = (try? object?.decode(String.self, forKey: .quote)) ?? ""
        if let value = object.flatMap({ try? $0.decode(Double.self, forKey: .value) })
            ?? (try? fields.decode(Double.self, forKey: key)) {
            return Quoted(value: value, quote: quote)
        }
        guard let text = object.flatMap({ try? $0.decode(String.self, forKey: .value) })
            ?? (try? fields.decode(String.self, forKey: key)),
              let match = writtenNumber.first(in: text.jsTrimmed.lowercased()),
              let sign = match[1], let currency = match[2], let currencySign = match[3],
              let digits = match[4], let suffix = match[5],
              currencySign.isEmpty || (!currency.isEmpty && sign.isEmpty) else { return nil }
        if key == .regularHours || key == .overtimeHours {
            guard currency.isEmpty, hourUnits.contains(suffix) else { return nil }
        } else {
            guard suffix.isEmpty || (key == .rate && !currency.isEmpty && hourlySuffix.first(in: suffix) != nil) else { return nil }
        }
        guard let value = Double(sign + currencySign + digits.replacingOccurrences(of: ",", with: "")),
              value.isFinite else { return nil }
        return Quoted(value: value, quote: quote)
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
    private static let multiplierSuffix = regex(#"\A[ \t]*[x×]"#, options: .caseInsensitive)
    private static let slashDate = regex(#"\A[0-9]{1,4}/[0-9]{1,2}(?:/[0-9]{1,4})?\z"#)
    private static let damagedDecimal = regex(#"\A[a-z]?\.[a-z0-9]"#, options: .caseInsensitive)
    private static let premium = regex(
        #"\b(?:over[ -]?time|o\.?t\.?|double[ -]?time|d\.?t\.?|time[ -]and[ -a-z]*half|premium|differential|shift[ -]diff|holiday[ -](?:pay|rate|shift))\b"#,
        options: .caseInsensitive
    )
    private static let baseRateLabel = regex(#"\b(?:rate|reg(?:ular)?|base|straight[ -]time)\b"#, options: .caseInsensitive)
    private static let fieldSeparators = CharacterSet(charactersIn: "\r\n|;")

    /// When reading a picture, show the source words beside each proposal for confirmation.
    public static func checkStub(_ answer: StubAnswer, sourceText: String? = nil, device: Bool = false) -> CheckedStub {
        checkStub(answer, sourceText: sourceText, device: device, readSlashDate: nil)
    }

    /// Model facts must still name their evidence after shape repair. Numeric date order comes from the source.
    public static func checkModelStub(_ answer: StubAnswer, sourceText: String?, device: Bool,
                                      readSlashDate: @escaping (String, String) -> String?) -> CheckedStub {
        func quoted<Value>(_ field: Quoted<Value>?) -> Quoted<Value>? {
            guard let field, !field.quote.jsTrimmed.isEmpty,
                  sourceText.map({ folded($0).literallyContains(folded(field.quote)) }) ?? true else { return nil }
            return field
        }
        let quotedAnswer = StubAnswer(
            periodStart: quoted(answer.periodStart), periodEnd: quoted(answer.periodEnd),
            regularHours: quoted(answer.regularHours), overtimeHours: quoted(answer.overtimeHours),
            rate: quoted(answer.rate), gross: quoted(answer.gross)
        )
        return checkStub(quotedAnswer, sourceText: sourceText, device: device,
                         readSlashDate: device ? readSlashDate : nil)
    }

    private static let labelColon = regex(#"(?<=\p{L}):(?="# + jsSpace + #"|\z)"#)
    private static let spaceRun = regex(jsSpace + "+")

    /// A quote may differ from the stub only in letter case, runs of spaces, and a colon after a label word.
    static func folded(_ text: String) -> String {
        let lower = text.lowercased() as NSString
        let noColon = labelColon.stringByReplacingMatches(in: lower as String, range: NSRange(location: 0, length: lower.length),
                                                          withTemplate: "") as NSString
        return spaceRun.stringByReplacingMatches(in: noColon as String, range: NSRange(location: 0, length: noColon.length),
                                                 withTemplate: " ").jsTrimmed
    }

    private static func checkStub(_ answer: StubAnswer, sourceText: String?, device: Bool,
                                  readSlashDate: ((String, String) -> String?)?) -> CheckedStub {
        let period = device ? PayPeriodRange.slashPeriod(start: answer.periodStart, end: answer.periodEnd, source: sourceText) : nil
        var (start, end) = period ?? (
            checkDate(answer.periodStart, sourceText: sourceText, rangeSide: device ? .start : nil, readSlashDate: readSlashDate),
            checkDate(answer.periodEnd, sourceText: sourceText, rangeSide: device ? .end : nil, readSlashDate: readSlashDate)
        )
        if let first = start, let last = end, first.value > last.value {
            start = nil
            end = nil
        }
        return CheckedStub(
            periodStart: start, periodEnd: end,
            regularMinutes: checkNumber(answer.regularHours, sourceText: sourceText, max: 400, units: 60, device: device),
            overtimeMinutes: checkNumber(answer.overtimeHours, sourceText: sourceText, max: 400, units: 60, device: device),
            rateCents: checkNumber(answer.rate, sourceText: sourceText, max: .infinity, units: 100, device: device, rate: true),
            grossCents: checkNumber(answer.gross, sourceText: sourceText, max: .infinity, units: 100, device: device)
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

    private static func checkDate(_ field: Quoted<String>?, sourceText: String?,
                                  rangeSide: PayPeriodRange.Side?,
                                  readSlashDate: ((String, String) -> String?)?) -> Quoted<String>? {
        guard let field, !field.quote.jsTrimmed.isEmpty else { return nil }
        let quote = rangeSide == nil ? field.quote : asWritten(field.quote, in: sourceText)
        func read(_ text: String) -> String? {
            if let readSlashDate, slashDate.first(in: text.jsTrimmed) != nil {
                return readSlashDate(text, sourceText ?? quote)
            }
            return DayRef.writtenDate(text)
        }
        if let date = read(field.value),
           let words = wordsFor(quote, sourceText: sourceText, tokens: dateInQuote.all(in:), matches: {
               read($0[0]!) == date
           }) {
            return Quoted(value: date, quote: words)
        }
        guard readSlashDate == nil || slashDate.first(in: field.value.jsTrimmed) == nil,
              let rangeSide, let date = PayPeriodRange.date(in: sourceText ?? quote, quote: quote,
                                                             value: field.value, side: rangeSide) else { return nil }
        return Quoted(value: date, quote: quote)
    }

    private static func numberMatches(_ text: String) -> [TextMatch] {
        numberInQuote.all(in: dateInQuote.substituting(in: text) { String(repeating: " ", count: $0.range.length) })
    }

    private static func numbers(_ text: String, device: Bool) -> [TextMatch] {
        let source = text as NSString
        return numberMatches(text).filter { token in
            let tail = source.substring(from: NSMaxRange(token.range))
            return multiplierSuffix.first(in: tail) == nil && (!device || damagedDecimal.first(in: tail) == nil)
        }
    }

    private static func premiumRate(in text: String, token: TextMatch) -> Bool {
        let source = text as NSString
        let before = source.substring(to: token.range.location).components(separatedBy: fieldSeparators).last! as NSString
        let after = source.substring(from: NSMaxRange(token.range)).components(separatedBy: fieldSeparators).first!
        let earlier = numberMatches(before as String)
        let label = before.substring(from: earlier.last.map { NSMaxRange($0.range) } ?? 0)
        if premium.first(in: label) != nil || (numberMatches(after).isEmpty && premium.first(in: after) != nil) {
            return true
        }
        guard let previous = earlier.last, baseRateLabel.first(in: label) == nil else { return false }
        let labelStart = earlier.dropLast().last.map { NSMaxRange($0.range) } ?? 0
        let previousLabel = before.substring(with: NSRange(location: labelStart, length: previous.range.location - labelStart))
        return premium.first(in: previousLabel) != nil
    }

    private static func asWritten(_ quote: String, in source: String?) -> String {
        guard !quote.isEmpty, let source, !source.literallyContains(quote),
              let range = source.range(of: quote, options: [.literal, .caseInsensitive]) else { return quote }
        return String(source[range])
    }

    private static func numberWords(_ quote: String, source: String?, value: Double, device: Bool, rate: Bool) -> String? {
        func matches(_ token: TextMatch) -> Bool {
            Double(token[0]!.replacingOccurrences(of: ",", with: "")) == value
        }
        func allowed(_ token: TextMatch, in text: String) -> Bool {
            guard rate else { return true }
            if device { return !premiumRate(in: text, token: token) }
            let line = (text as NSString).lineRange(for: token.range)
            return premium.first(in: (text as NSString).substring(with: line)) == nil
        }
        func candidates(in text: String) -> [TextMatch] {
            numbers(text, device: device).filter { matches($0) && allowed($0, in: text) }
        }
        if rate && !device && premium.first(in: quote) != nil { return nil }
        let quoted = candidates(in: quote)
        guard let source else { return quoted.isEmpty ? nil : quote }
        if source.literallyContains(quote), !quote.jsTrimmed.isEmpty {
            if quoted.isEmpty {
                guard !numberMatches(quote).contains(where: matches) else { return nil }
                return wordsFor(quote, sourceText: source, tokens: { numbers($0, device: device) }, matches: {
                    matches($0) && allowed($0, in: $0.text as String)
                })
            }
            return candidates(in: source).contains { evidenceCovers(quote, in: source, token: $0.range) } ? quote : nil
        }
        // A reworded quote or a bare value needs one unambiguous matching amount in the pasted stub.
        guard device, quote.jsTrimmed.isEmpty || !quoted.isEmpty else { return nil }
        let matchesInSource = candidates(in: source)
        guard matchesInSource.count == 1, let token = matchesInSource.first else { return nil }
        let original = source as NSString
        let start = token.range.location
        let amount = token[0]!
        return start > 0 && original.character(at: start - 1) == 36 ? "$" + amount : amount
    }

    private static func checkNumber(_ field: Quoted<Double>?, sourceText: String?, max: Double, units: Double,
                                    device: Bool, rate: Bool = false) -> Quoted<Int>? {
        guard let field, field.value.isFinite, (0...max).contains(field.value),
              let words = numberWords(device ? asWritten(field.quote, in: sourceText) : field.quote,
                                      source: sourceText, value: field.value, device: device, rate: rate),
              let whole = Int(exactly: jsRound(field.value * units)), whole <= maxSafeInteger else { return nil }
        return Quoted(value: whole, quote: words)
    }
}

func evidenceCovers(_ quote: String, in text: String, token: NSRange) -> Bool {
    guard !quote.jsTrimmed.isEmpty else { return false }
    let source = text as NSString
    let earliest = max(0, NSMaxRange(token) - quote.utf16.count)
    let extent = min(source.length, token.location + quote.utf16.count) - earliest
    guard extent > 0 else { return false }
    let match = source.range(of: quote, options: .literal, range: NSRange(location: earliest, length: extent))
    return match.location != NSNotFound
}
