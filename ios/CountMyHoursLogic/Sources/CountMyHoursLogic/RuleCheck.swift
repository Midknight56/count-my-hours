import Foundation

public struct DeviceOnlyText: Decodable, Sendable {
    public let ownName: String?
    public let employerName: String?
    public let nameOnSchedule: String?
    public let stubText: String?
    public let scheduleText: String?
    public let stubPicture: String?
    public let schedulePicture: String?

    enum CodingKeys: String, CodingKey {
        case ownName = "own_name"
        case employerName = "employer_name"
        case nameOnSchedule = "name_on_schedule"
        case stubText = "stub_text"
        case scheduleText = "schedule_text"
        case stubPicture = "stub_picture"
        case schedulePicture = "schedule_picture"
    }

    public init(ownName: String? = nil, employerName: String? = nil, nameOnSchedule: String? = nil,
                stubText: String? = nil, scheduleText: String? = nil, stubPicture: String? = nil, schedulePicture: String? = nil) {
        self.ownName = ownName
        self.employerName = employerName
        self.nameOnSchedule = nameOnSchedule
        self.stubText = stubText
        self.scheduleText = scheduleText
        self.stubPicture = stubPicture
        self.schedulePicture = schedulePicture
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        ownName = try fields.decodeIfPresent(String.self, forKey: .ownName)
        employerName = try fields.decodeIfPresent(String.self, forKey: .employerName)
        nameOnSchedule = try fields.decodeIfPresent(String.self, forKey: .nameOnSchedule)
        stubText = try fields.decodeIfPresent(String.self, forKey: .stubText)
        scheduleText = try fields.decodeIfPresent(String.self, forKey: .scheduleText)
        // The shared check searches textual values, including pictures only when represented as strings.
        stubPicture = try? fields.decode(String.self, forKey: .stubPicture)
        schedulePicture = try? fields.decode(String.self, forKey: .schedulePicture)
    }

    fileprivate var names: [String] {
        [ownName, employerName, nameOnSchedule].compactMap { $0 }.filter { !$0.jsTrimmed.isEmpty }
    }

    var documents: [String] {
        [stubText, scheduleText, stubPicture, schedulePicture].compactMap { $0 }
    }
}

public struct RuleAnswer: Codable, Equatable, Sendable {
    public let cards: [Card]

    public init(cards: [Card]) {
        self.cards = cards
    }

    public struct Card: Codable, Equatable, Sendable {
        public let topic: String
        public let quote: String

        public init(topic: String, quote: String) {
            self.topic = topic
            self.quote = quote
        }
    }
}

public struct CloudRules: Codable, Equatable, Sendable {
    public let text: String

    public init(text: String) {
        self.text = text
    }
}

public enum RuleCheck {
    private static let space = regex(jsSpace + "+")

    public static func removeNames(_ line: String, fields: DeviceOnlyText) -> String {
        var clean = line.precomposedStringWithCompatibilityMapping
        for value in fields.names.sorted(by: { $0.utf16.count > $1.utf16.count }) {
            let normalized = value.precomposedStringWithCompatibilityMapping.jsTrimmed
            let escaped = NSRegularExpression.escapedPattern(for: normalized)
            let pattern = space.replacing(in: escaped, with: NSRegularExpression.escapedTemplate(for: jsSpace + "+"))
            guard let match = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
            clean = match.replacing(in: clean, with: "")
        }
        return clean
    }

    public static func containsDeviceOnly(_ text: String, fields: DeviceOnlyText) -> Bool {
        containsPrivateText(text, values: fields.names + fields.documents)
    }

    static func containsPrivateText(_ text: String, values: [String]) -> Bool {
        let clean = normalize(text)
        return values.contains {
            let privateText = normalize($0)
            return !privateText.isEmpty && clean.literallyContains(privateText)
        }
    }

    public static func cloudBody(_ publicPageText: String, deviceOnly: DeviceOnlyText) -> CloudRules? {
        guard !publicPageText.jsTrimmed.isEmpty, !containsDeviceOnly(publicPageText, fields: deviceOnly) else { return nil }
        return CloudRules(text: publicPageText)
    }

    public static func checkRules(_ text: String, answer: RuleAnswer, data: SharedData) -> [RuleAnswer.Card] {
        let topics = data.allowedValues["topic"] ?? []
        return answer.cards.filter { topics.contains($0.topic) && !$0.quote.jsTrimmed.isEmpty && text.literallyContains($0.quote) }
    }

    private static func normalize(_ text: String) -> String {
        space.replacing(in: text.precomposedStringWithCompatibilityMapping.jsTrimmed, with: " ").lowercased()
    }
}
