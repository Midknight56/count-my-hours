import Foundation

public enum LogicError: Error, Equatable, Sendable {
    case invalidDate
    case invalidTimeZone(String)
    case invalidShift
    case invalidWeekStart
    case invalidOvertimeThreshold
    case invalidRateOrMultiplier
    case invalidMoneyRatio
    case invalidCurrency
    case moneyOutOfRange
    case newRevisionIDRequired
    case missingDomainString(String)
}

let maxSafeInteger = 9_007_199_254_740_991
let minutesPerDay = 1_440

// ECMAScript whitespace differs from the Unicode whitespace used by Foundation.
let jsSpace = #"[\u0009-\u000D\u0020\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\uFEFF]"#
private let jsWhitespace = CharacterSet(charactersIn: "\u{0009}\u{000A}\u{000B}\u{000C}\u{000D}\u{0020}\u{00A0}\u{1680}\u{2000}\u{2001}\u{2002}\u{2003}\u{2004}\u{2005}\u{2006}\u{2007}\u{2008}\u{2009}\u{200A}\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}\u{FEFF}")

extension String {
    var jsTrimmed: String { trimmingCharacters(in: jsWhitespace) }

    func literallyContains(_ text: String) -> Bool {
        text.isEmpty || range(of: text, options: .literal) != nil
    }

    func literallyEquals(_ text: String) -> Bool {
        utf16.elementsEqual(text.utf16)
    }
}

func regex(_ pattern: String, options: NSRegularExpression.Options = []) -> NSRegularExpression {
    // Patterns supplied by the ports are compile-time constants.
    try! NSRegularExpression(pattern: pattern, options: options)
}

struct TextMatch {
    let result: NSTextCheckingResult
    let text: NSString

    var range: NSRange { result.range }

    subscript(_ index: Int) -> String? {
        let range = result.range(at: index)
        return range.location == NSNotFound ? nil : text.substring(with: range)
    }
}

extension NSRegularExpression {
    func first(in text: String) -> TextMatch? {
        let source = text as NSString
        return firstMatch(in: text, range: NSRange(location: 0, length: source.length)).map {
            TextMatch(result: $0, text: source)
        }
    }

    func all(in text: String) -> [TextMatch] {
        let source = text as NSString
        return matches(in: text, range: NSRange(location: 0, length: source.length)).map {
            TextMatch(result: $0, text: source)
        }
    }

    func replacing(in text: String, with replacement: String) -> String {
        stringByReplacingMatches(in: text, range: NSRange(location: 0, length: text.utf16.count), withTemplate: replacement)
    }

    func substituting(in text: String, with replacement: (TextMatch) -> String) -> String {
        let result = NSMutableString(string: text)
        for match in all(in: text).reversed() {
            result.replaceCharacters(in: match.range, with: replacement(match))
        }
        return result as String
    }
}

func jsRound(_ value: Double) -> Double {
    guard value.isFinite else { return value }
    let lower = value.rounded(.down)
    return value - lower >= 0.5 ? lower + 1 : lower
}

func floorDivide(_ numerator: Int, by denominator: Int) -> Int {
    let (quotient, remainder) = numerator.quotientAndRemainder(dividingBy: denominator)
    return remainder < 0 ? quotient - 1 : quotient
}
