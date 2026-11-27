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
    private static let numberToken = #"(?<![A-Za-z0-9_.,+-])(?:[0-9]+,[0-9]{2}|(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.[0-9]+)?)(?![A-Za-z0-9_.,][0-9]|[0-9])"#
    private static let numberInQuote = regex(numberToken)
    private static let decimalComma = regex(#"\A[0-9]+,[0-9]{2}\z"#)
    private static let quoteParts = regex(
        #"(\p{L}):?[ \t]+(?=(?:[$€£][ \t]*)?[0-9]|\#(month)[ \t]+[0-9])|[ \t]+|[.*+?^\x24{}()|\[\]\\]"#,
        options: .caseInsensitive
    )
    private static let multiplierSuffix = regex(#"\A[ \t]*[x×]"#, options: .caseInsensitive)
    private static let slashDate = regex(#"\A[0-9]{1,4}/[0-9]{1,2}(?:/[0-9]{1,4})?\z"#)
    private static let damagedDecimal = regex(#"\A[a-z]?\.[a-z0-9]"#, options: .caseInsensitive)
    private static let premium = regex(
        #"\b(?:over[ -]?time|o\.?t\.?|double[ -]?time|d\.?t\.?|time[ -]and[ -a-z]*half|premium|differential|shift[ -]diff|holiday[ -](?:pay|rate|shift))\b"#,
        options: .caseInsensitive
    )
    private static let baseRateLabel = regex(#"\b(?:rate|reg(?:ular)?|base|straight[ -]time)\b"#, options: .caseInsensitive)
    private static let rateWord = regex(
        #"(?<![\p{L}\p{N}_])(?:rate|hourly|per[ \t]+hour|taux|tarifa|rte)(?![\p{L}\p{N}_])|/hr(?![\p{L}\p{N}_])|@"#,
        options: .caseInsensitive
    )
    private static let overtimeLabel = regex(
        #"\b(?:over[ -]?time|o\.?t\.?|double[ -]?time|d\.?t\.?|time[ -]and[ -a-z]*half|extra)\b"#,
        options: .caseInsensitive
    )
    private static let regularLabel = regex(#"\b(?:reg(?:ular)?|base|straight[ -]time|normal[ -]hours?)\b"#, options: .caseInsensitive)
    private static let grossLabel = #"\b(?:gross(?:[ \t]+(?:pay|earnings))?|total[ \t]+pay)\b"#
    private static let yearToDate = #"\b(?:ytd|year[ -]to[ -]date)\b"#
    private static let labelledGross = regex(
        #"(?:(\#(yearToDate))[ \t:.-]*)?\#(grossLabel)[ \t]*(?:\(?(\#(yearToDate))\)?[ \t]*)?"#
        + #"(?:(?:came[ \t]+to|is|was)[ \t]+|[:=][ \t]*)?[$€£]?[ \t]*(\#(numberToken))(?![a-z])"#,
        options: .caseInsensitive
    )
    private static let trailingYearToDate = regex(
        #"\A[ \t]*(?:\([ \t]*\#(yearToDate)[ \t]*\)|\#(yearToDate)(?![ \t:.-]*\#(grossLabel)))"#,
        options: .caseInsensitive
    )
    private static let fieldSeparators = CharacterSet(charactersIn: "\r\n|;")

    /// When reading a picture, show the source words beside each proposal for confirmation.
    public static func checkStub(_ answer: StubAnswer, sourceText: String? = nil, device: Bool = false) -> CheckedStub {
        checkStub(answer, sourceText: sourceText, device: device, readSlashDate: nil)
    }

    /// Model facts must still name their evidence after shape repair. Numeric date order comes from the source.
    public static func checkModelStub(_ answer: StubAnswer, sourceText: String?, device: Bool,
                                      readSlashDate: @escaping (String, String) -> String?) -> CheckedStub {
        func quoted<Value>(_ field: Quoted<Value>?) -> Quoted<Value>? {
            guard let field, let quote = sourceQuote(field.quote, in: sourceText) else { return nil }
            return Quoted(value: field.value, quote: quote)
        }
        let quotedAnswer = StubAnswer(
            periodStart: quoted(answer.periodStart), periodEnd: quoted(answer.periodEnd),
            regularHours: quoted(answer.regularHours), overtimeHours: quoted(answer.overtimeHours),
            rate: quoted(answer.rate), gross: quoted(answer.gross)
        )
        return checkStub(quotedAnswer, sourceText: sourceText, device: device,
                         readSlashDate: device ? readSlashDate : nil)
    }

    private static func sourceQuote(_ quote: String, in source: String?) -> String? {
        guard !quote.jsTrimmed.isEmpty else { return nil }
        guard let source, !source.literallyContains(quote) else { return quote }
        // Only a colon joining a label to an amount or a date is optional.
        let pattern = quoteParts.substituting(in: quote) { part in
            if let labelEnd = part[1] { return labelEnd + #":?[ \t]+"# }
            let words = part[0]!
            if words.first == " " || words.first == "\t" { return #"[ \t]+"# }
            return NSRegularExpression.escapedPattern(for: words)
        }
        guard let matcher = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }

        // Compare one scalar at a time so a case fold cannot turn one letter into several.
        func comparisonScalars(_ text: String) -> String.UnicodeScalarView {
            quoteParts.substituting(in: text) { part in
                if let labelEnd = part[1] { return labelEnd }
                let words = part[0]!
                return words.first == " " || words.first == "\t" ? "" : words
            }.unicodeScalars
        }
        let expected = comparisonScalars(quote)
        let words = source as NSString
        var search = NSRange(location: 0, length: words.length)
        while let match = matcher.firstMatch(in: source, range: search) {
            let candidate = words.substring(with: match.range)
            let actual = comparisonScalars(candidate)
            if actual.count == expected.count && zip(actual, expected).allSatisfy({
                String($0).compare(String($1), options: [.literal, .caseInsensitive]) == .orderedSame
            }) {
                return candidate
            }
            let next = match.range.location + 1
            search = NSRange(location: next, length: words.length - next)
        }
        return nil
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
        var regular = checkNumber(answer.regularHours, sourceText: sourceText, max: 400, units: 60, device: device)
        var overtime = checkNumber(answer.overtimeHours, sourceText: sourceText, max: 400, units: 60, device: device)
        var rate = checkNumber(answer.rate, sourceText: sourceText, max: .infinity, units: 100, device: device, rate: true)
        var gross = checkNumber(answer.gross, sourceText: sourceText, max: .infinity, units: 100, device: device)
        if device {
            if let words = regular?.quote, overtimeLabel.first(in: words) != nil, regularLabel.first(in: words) == nil {
                regular = nil
            }
            if let words = overtime?.quote, overtimeLabel.first(in: words) == nil { overtime = nil }
            if let words = rate?.quote, overtimeLabel.first(in: words) != nil, baseRateLabel.first(in: words) == nil {
                rate = nil
            }
            if let sourceText, conflictingGross(sourceText) { gross = nil }
        }
        // Divide the scaled gross so a large rate times the minutes cannot overflow.
        if let minutes = regular?.value, minutes > 0, let gross, let cents = rate?.value,
           cents > gross.value * 60 / minutes {
            rate = nil
        }
        return CheckedStub(periodStart: start, periodEnd: end, regularMinutes: regular, overtimeMinutes: overtime,
                           rateCents: rate, grossCents: gross)
    }

    private static func hasRateWord(in quote: String, source: String, covering token: NSRange? = nil) -> Bool {
        if rateWord.first(in: quote) != nil { return true }
        guard let first = quote.unicodeScalars.first else { return false }
        let text = source as NSString
        let length = quote.utf16.count
        let end = token.map { min(text.length, $0.location + length) } ?? text.length
        var cursor = token.map { max(0, NSMaxRange($0) - length) } ?? 0
        let startsWithAt = quote.prefix(3).lowercased() == "at "
        while end - cursor >= length {
            let match = text.range(of: quote, options: .literal, range: NSRange(location: cursor, length: end - cursor))
            guard match.location != NSNotFound else { return false }
            // Keep one extra code unit and the first character of the quote to check word boundaries.
            let preceding = text.substring(with: NSRange(location: max(0, match.location - 9),
                                                           length: min(9, match.location)))
            let sameLine = preceding.components(separatedBy: .newlines).last!
            let count = sameLine.utf16.count
            let start = max(0, count - 8)
            let lookback = (sameLine as NSString).substring(from: start)
            if rateWord.all(in: sameLine + String(first)).contains(where: {
                $0.range.location >= start && NSMaxRange($0.range) <= count
            })
                || lookback.lowercased().contains(" at ")
                || (startsWithAt && lookback.last == " ") {
                return true
            }
            cursor = match.location + 1
        }
        return false
    }

    private static func stubNumber(_ token: String) -> Double? {
        Double(token.replacingOccurrences(of: ",", with: decimalComma.first(in: token) == nil ? "" : "."))
    }

    private static func conflictingGross(_ text: String) -> Bool {
        let source = text as NSString
        var amounts: Set<Double> = []
        for match in labelledGross.all(in: text) where match[1] == nil && match[2] == nil {
            let tail = source.substring(from: NSMaxRange(match.range))
            guard trailingYearToDate.first(in: tail) == nil, let amount = stubNumber(match[3]!) else { continue }
            amounts.insert(amount)
            if amounts.count > 1 { return true }
        }
        return false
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
        func isPremium(_ text: String) -> Bool {
            premium.first(in: text) != nil || overtimeLabel.first(in: text) != nil
        }
        let source = text as NSString
        let before = source.substring(to: token.range.location).components(separatedBy: fieldSeparators).last! as NSString
        let after = source.substring(from: NSMaxRange(token.range)).components(separatedBy: fieldSeparators).first!
        let earlier = numberMatches(before as String)
        let label = before.substring(from: earlier.last.map { NSMaxRange($0.range) } ?? 0)
        if isPremium(label) || (numberMatches(after).isEmpty && isPremium(after)) {
            return true
        }
        guard let previous = earlier.last, baseRateLabel.first(in: label) == nil else { return false }
        let labelStart = earlier.dropLast().last.map { NSMaxRange($0.range) } ?? 0
        let previousLabel = before.substring(with: NSRange(location: labelStart, length: previous.range.location - labelStart))
        return isPremium(previousLabel)
    }

    private static func asWritten(_ quote: String, in source: String?) -> String {
        guard !quote.isEmpty, let source, !source.literallyContains(quote),
              let range = source.range(of: quote, options: [.literal, .caseInsensitive]) else { return quote }
        return String(source[range])
    }

    private static func numberWords(_ quote: String, source: String?, value: Double, device: Bool, rate: Bool) -> String? {
        func matches(_ token: TextMatch) -> Bool {
            stubNumber(token[0]!) == value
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
        guard let source else {
            return !quoted.isEmpty && (!rate || !device || rateWord.first(in: quote) != nil) ? quote : nil
        }
        if source.literallyContains(quote), !quote.jsTrimmed.isEmpty {
            if quoted.isEmpty {
                guard !numberInQuote.all(in: quote).contains(where: matches),
                      !rate || hasRateWord(in: quote, source: source) else { return nil }
                return wordsFor(quote, sourceText: source, tokens: { numbers($0, device: device) }, matches: {
                    matches($0) && allowed($0, in: $0.text as String)
                })
            }
            return candidates(in: source).contains {
                evidenceCovers(quote, in: source, token: $0.range)
                    && (!rate || hasRateWord(in: quote, source: source, covering: $0.range))
            } ? quote : nil
        }
        // A reworded quote or a bare value needs one unambiguous matching amount in the pasted stub.
        guard device, quote.jsTrimmed.isEmpty || !quoted.isEmpty else { return nil }
        let matchesInSource = candidates(in: source)
        guard matchesInSource.count == 1, let token = matchesInSource.first else { return nil }
        let original = source as NSString
        let start = token.range.location
        let amount = token[0]!
        let words = start > 0 && original.character(at: start - 1) == 36 ? "$" + amount : amount
        return !rate || hasRateWord(in: words, source: source, covering: token.range) ? words : nil
    }

    private static func checkNumber(_ field: Quoted<Double>?, sourceText: String?, max: Double, units: Double,
                                    device: Bool, rate: Bool = false) -> Quoted<Int>? {
        guard let field, field.value.isFinite, (0...max).contains(field.value) else { return nil }
        let quote = device ? sourceQuote(field.quote, in: sourceText) ?? asWritten(field.quote, in: sourceText) : field.quote
        guard let words = numberWords(quote, source: sourceText, value: field.value, device: device, rate: rate),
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
