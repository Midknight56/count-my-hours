import Foundation

public enum ShiftSource: String, Codable, Sendable {
    case typed, picker, schedule
}

public struct ShiftInput: Codable, Equatable, Sendable {
    public let id: String
    public var date: String
    public var start: String
    public var end: String
    public var unpaidBreakMinutes: Int
    public let source: ShiftSource
    public var planned: Bool
    public var note: String
    public var struck: Bool

    enum CodingKeys: String, CodingKey {
        case id, date, start, end, source, planned, note, struck
        case unpaidBreakMinutes = "unpaid_break_min"
    }

    public init(id: String, date: String, start: String, end: String, unpaidBreakMinutes: Int,
                source: ShiftSource, planned: Bool, note: String, struck: Bool) {
        self.id = id
        self.date = date
        self.start = start
        self.end = end
        self.unpaidBreakMinutes = unpaidBreakMinutes
        self.source = source
        self.planned = planned
        self.note = note
        self.struck = struck
    }

    public var timing: TimedShift {
        TimedShift(start: start, end: end, unpaidBreakMinutes: unpaidBreakMinutes, planned: planned, struck: struck)
    }
}

public struct Shift: Codable, Equatable, Sendable {
    public let input: ShiftInput
    public let enteredAt: String

    enum CodingKeys: String, CodingKey {
        case enteredAt = "entered_at"
    }

    init(input: ShiftInput, enteredAt: String) {
        self.input = input
        self.enteredAt = enteredAt
    }

    public init(from decoder: Decoder) throws {
        input = try ShiftInput(from: decoder)
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        enteredAt = try fields.decode(String.self, forKey: .enteredAt)
    }

    public func encode(to encoder: Encoder) throws {
        try input.encode(to: encoder)
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(enteredAt, forKey: .enteredAt)
    }
}

public struct ShiftPatch: Decodable, Sendable {
    public let date: String?
    public let start: String?
    public let end: String?
    public let unpaidBreakMinutes: Int?
    public let planned: Bool?
    public let note: String?

    enum CodingKeys: String, CodingKey {
        case date, start, end, planned, note
        case unpaidBreakMinutes = "unpaid_break_min"
    }

    public init(date: String? = nil, start: String? = nil, end: String? = nil,
                unpaidBreakMinutes: Int? = nil, planned: Bool? = nil, note: String? = nil) {
        self.date = date
        self.start = start
        self.end = end
        self.unpaidBreakMinutes = unpaidBreakMinutes
        self.planned = planned
        self.note = note
    }
}

public enum RevisionField: String, Codable, Sendable {
    case date, start, end, planned, note, struck
    case unpaidBreakMinutes = "unpaid_break_min"

    var labelKey: String {
        self == .unpaidBreakMinutes ? "s11.col_break" : "s11.col_" + rawValue
    }
}

public enum RevisionValue: Codable, Sendable, Equatable {
    case text(String)
    case minutes(Int)
    case flag(Bool)

    public static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case let (.text(left), .text(right)): left.literallyEquals(right)
        case let (.minutes(left), .minutes(right)): left == right
        case let (.flag(left), .flag(right)): left == right
        default: false
        }
    }

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let text = try? value.decode(String.self) {
            self = .text(text)
        } else if let flag = try? value.decode(Bool.self) {
            self = .flag(flag)
        } else {
            self = .minutes(try value.decode(Int.self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case let .text(text): try value.encode(text)
        case let .minutes(minutes): try value.encode(minutes)
        case let .flag(flag): try value.encode(flag)
        }
    }
}

public struct Revision: Codable, Equatable, Sendable {
    public let id: String
    public let target: String
    public let field: RevisionField
    public let old: RevisionValue
    public let new: RevisionValue
    public let at: String
}

public struct ShiftRecord: Codable, Equatable, Sendable {
    public let shift: Shift
    public let revisions: [Revision]
}

public enum Record {
    private static let columns = ["id", "date", "start", "end", "break", "source", "entered", "planned",
                                  "note", "struck", "field", "old", "new", "changed"]
    private static let formula = regex(#"\A\#(jsSpace)*[=+\-@]|\A[\t\r\n]"#)

    public static func addShift(_ input: ShiftInput, enteredAt: String) throws -> ShiftRecord {
        try validate(input)
        return ShiftRecord(shift: Shift(input: input, enteredAt: enteredAt), revisions: [])
    }

    public static func editShift(_ record: ShiftRecord, patch: ShiftPatch, at: String, revisionIDs: [String]) throws -> ShiftRecord {
        var input = record.shift.input
        var revisions = record.revisions
        var usedIDs = Set(revisions.map { Array($0.id.utf16) })
        var remainingIDs = revisionIDs.makeIterator()

        func edit<Value>(_ field: RevisionField, _ key: WritableKeyPath<ShiftInput, Value>,
                         _ update: Value?, as value: (Value) -> RevisionValue) throws {
            guard let update else { return }
            let old = value(input[keyPath: key])
            let new = value(update)
            guard old != new else { return }
            guard let id = remainingIDs.next(), !id.isEmpty, usedIDs.insert(Array(id.utf16)).inserted else {
                throw LogicError.newRevisionIDRequired
            }
            input[keyPath: key] = update
            revisions.append(Revision(id: id, target: input.id, field: field, old: old, new: new, at: at))
        }

        try edit(.date, \.date, patch.date, as: RevisionValue.text)
        try edit(.start, \.start, patch.start, as: RevisionValue.text)
        try edit(.end, \.end, patch.end, as: RevisionValue.text)
        try edit(.unpaidBreakMinutes, \.unpaidBreakMinutes, patch.unpaidBreakMinutes, as: RevisionValue.minutes)
        try edit(.planned, \.planned, patch.planned, as: RevisionValue.flag)
        try edit(.note, \.note, patch.note, as: RevisionValue.text)
        try validate(input)
        return ShiftRecord(shift: Shift(input: input, enteredAt: record.shift.enteredAt), revisions: revisions)
    }

    public static func strikeShift(_ record: ShiftRecord, at: String, id: String) throws -> ShiftRecord {
        var input = record.shift.input
        if input.struck { return record }
        guard !id.isEmpty, !record.revisions.contains(where: { $0.id.literallyEquals(id) }) else {
            throw LogicError.newRevisionIDRequired
        }
        input.struck = true
        let revision = Revision(id: id, target: input.id, field: .struck, old: .flag(false), new: .flag(true), at: at)
        return ShiftRecord(shift: Shift(input: input, enteredAt: record.shift.enteredAt), revisions: record.revisions + [revision])
    }

    public static func buildCSV(_ records: [ShiftRecord], data: SharedData) throws -> Data {
        func row(_ values: [RevisionValue]) throws -> String {
            try values.map { value in
                let text: String
                switch value {
                case let .text(raw): text = raw
                case let .minutes(minutes): text = String(minutes)
                case let .flag(flag): text = try data.string(flag ? "s11.yes" : "s11.no")
                }
                let safe = formula.first(in: text) == nil ? text : "'" + text
                return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"", options: .literal) + "\""
            }.joined(separator: ",") + "\r\n"
        }

        var csv = try row(columns.map { .text(try data.string("s11.col_" + $0)) })
        let empty = RevisionValue.text("")
        for record in records {
            let shift = record.shift.input
            let source = try data.string("s11.source_" + shift.source.rawValue)
            csv += try row([
                .text(shift.id), .text(shift.date), .text(shift.start), .text(shift.end),
                .minutes(shift.unpaidBreakMinutes), .text(source), .text(record.shift.enteredAt),
                .flag(shift.planned), .text(shift.note), .flag(shift.struck), empty, empty, empty, empty,
            ])
            for revision in record.revisions {
                let label = try data.string(revision.field.labelKey)
                csv += try row([.text(revision.target)] + Array(repeating: empty, count: 9) +
                               [.text(label), revision.old, revision.new, .text(revision.at)])
            }
        }
        return Data(csv.utf8)
    }

    private static func validate(_ input: ShiftInput) throws {
        guard DayRef.epochDay(input.date) != nil, input.date == input.start.prefix(10),
              Time.shiftMinutes(input.timing) != nil else { throw LogicError.invalidShift }
    }
}
