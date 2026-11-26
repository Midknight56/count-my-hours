public struct Note: Codable, Equatable, Sendable {
    public let subject: String
    public let body: String

    public init(subject: String, body: String) {
        self.subject = subject
        self.body = body
    }
}

public struct CloudNote: Codable, Equatable, Sendable {
    public let kind: String
    public let tone: String

    public init(kind: String, tone: String) {
        self.kind = kind
        self.tone = tone
    }
}

public enum Slots {
    public static let all = ["NAME", "EMPLOYER", "PERIOD", "HOURS_LOGGED", "HOURS_PAID", "GAP_HOURS", "GAP_MONEY"]
    private static let slotPattern = regex(#"\{\{([A-Z_]+)\}\}"#)
    private static let wordStart = #"(?<![A-Za-z0-9_])"#
    private static let wordEnd = #"(?![A-Za-z0-9_])"#
    private static let unit = "[Hh](?:[Oo][Uu][Rr][Ss]?|[Rr][Ss]?)?"
    private static let unitSeparator = #"[ \t]*-?[ \t]*"#
    private static let filledSlot = regex(
        #"(?:\#(wordStart)\#(unit)\#(wordEnd)[ \t]+)?\{\{(HOURS_LOGGED|HOURS_PAID|GAP_HOURS)\}\}((?:\#(unitSeparator)\#(wordStart)\#(unit)\#(wordEnd))*)|\{\{([A-Z_]+)\}\}"#
    )
    private static let wordsAfter = regex(unitSeparator + unit)
    private static let ownUnit = regex(#"\#(jsSpace)*\#(unit)\z"#)
    private static let employerPossessive = regex(#"\{\{EMPLOYER\}\}['’]s"#)
    private static let employerPhrase = regex(#"[ \t]+(?:at|with|from|for|of)[ \t]+\{\{EMPLOYER\}\}"#, options: .caseInsensitive)
    private static let dearEmployer = regex(#"\#(wordStart)Dear[ \t]+\{\{EMPLOYER\}\}(?=\#(jsSpace)*(?:[,:!]|\z))"#)
    private static let leadingEmployer = regex(#"(?:\A|(?<=[\r\n\u2028\u2029]))\{\{EMPLOYER\}\}[ \t]*"#)
    private static let employerSlot = regex(#"[ \t]*\{\{EMPLOYER\}\}"#)
    private static let spaces = regex(jsSpace + "+")
    private static let braces = regex(#"[{}]"#)
    private static let prohibited = regex(
        #"\p{N}|[{}]|(?<![A-Za-z0-9_])(?:wage\#(jsSpace)+theft|illegal(?:ly)?|broke\#(jsSpace)+the\#(jsSpace)+law)(?![A-Za-z0-9_])"#
    )

    public static func checkNote(_ note: Note) -> Bool {
        let both = note.subject + "\n" + note.body
        let text = slotPattern.replacing(in: both, with: "")
        guard !note.subject.jsTrimmed.isEmpty, !note.body.jsTrimmed.isEmpty,
              prohibited.first(in: text.lowercased()) == nil,
              spaces.replacing(in: both.jsTrimmed, with: " ").split(separator: " ").count < 120 else { return false }
        let present = Set(slotPattern.all(in: both).compactMap { $0[1] })
        return present == Set(all)
    }

    /// Fill each slot once and require a complete note before export.
    public static func fillNote(_ template: Note, values: [String: String]) -> Note? {
        guard checkNote(template) else { return nil }
        let note = fillDraft(template, values: values)
        return braces.first(in: note.subject + note.body) == nil ? note : nil
    }

    /// Fill known values and leave unresolved slots available for editing.
    public static func fillDraft(_ template: Note, values: [String: String]) -> Note {
        let hasEmployer = values["EMPLOYER"]?.jsTrimmed.isEmpty == false
        func fill(_ text: String) -> String {
            filledSlot.substituting(in: hasEmployer ? text : dropEmployer(text)) { match in
                let found = match[0]!
                let hoursSlot = match[1]
                let slot = hoursSlot ?? match[3]!
                guard let value = values[slot], !value.jsTrimmed.isEmpty else { return found }
                guard hoursSlot != nil, found != "{{\(slot)}}" else { return value }

                // Keep the longest trailing unit if present, or keep the leading one.
                let number = ownUnit.replacing(in: value, with: "")
                let units = wordsAfter.all(in: match[2] ?? "").compactMap { $0[0] }
                if let unit = units.max(by: { $0.filter(\.isLetter).count < $1.filter(\.isLetter).count }) {
                    return number + unit
                }
                return String(found.prefix { $0 != "{" }) + number
            }
        }
        return Note(subject: fill(template.subject), body: fill(template.body))
    }

    private static func dropEmployer(_ text: String) -> String {
        let possessive = employerPossessive.replacing(in: text, with: "the")
        let phrase = employerPhrase.replacing(in: possessive, with: "")
        let greeting = dearEmployer.replacing(in: phrase, with: "Hello")
        let leading = leadingEmployer.replacing(in: greeting, with: "")
        return employerSlot.replacing(in: leading, with: "")
    }

    public static func builtinNote(data: SharedData) throws -> Note {
        try Note(subject: data.string("s10.builtin_subject"), body: data.string("s10.builtin_body"))
    }

    public static func cloudBody(kind: String, tone: String) -> CloudNote? {
        guard (kind == "short" || kind == "over"), tone == "polite" else { return nil }
        return CloudNote(kind: kind, tone: tone)
    }
}
