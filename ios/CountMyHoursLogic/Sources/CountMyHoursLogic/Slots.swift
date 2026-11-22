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
        func fill(_ text: String) -> String {
            slotPattern.substituting(in: text) { match in
                guard let value = values[match[1]!], !value.jsTrimmed.isEmpty else { return match[0]! }
                return value
            }
        }
        let note = Note(subject: fill(template.subject), body: fill(template.body))
        return braces.first(in: note.subject + note.body) == nil ? note : nil
    }

    public static func builtinNote(data: SharedData) throws -> Note {
        try Note(subject: data.string("s10.builtin_subject"), body: data.string("s10.builtin_body"))
    }

    public static func cloudBody(kind: String, tone: String) -> CloudNote? {
        guard (kind == "short" || kind == "over"), tone == "polite" else { return nil }
        return CloudNote(kind: kind, tone: tone)
    }
}
