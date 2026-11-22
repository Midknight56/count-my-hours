import Foundation

/// Shared runtime data loaded from the folder supplied by the app.
public struct SharedData: Sendable {
    public let strings: [String: String]
    public let allowedValues: [String: Set<String>]
    public let federalRules: [FederalRule]
    public let rounding: RoundingRule

    public init(shared: URL) throws {
        func load<T: Decodable>(_ path: String, as type: T.Type) throws -> T {
            try JSONDecoder().decode(type, from: Data(contentsOf: shared.appending(path: path)))
        }

        strings = try load("tables/strings.domain.en.json", as: [String: String].self)
        let enums = try load("schemas/domain_enums.json", as: DomainEnums.self)
        allowedValues = enums.definitions.compactMapValues { $0.values.map(Set.init) }
        federalRules = try load("rules/us-federal.json", as: [FederalRule].self)
        rounding = try load("rules/rounding.json", as: RoundingRule.self)
    }

    func string(_ key: String) throws -> String {
        guard let text = strings[key] else { throw LogicError.missingDomainString(key) }
        return text
    }

    private struct DomainEnums: Decodable {
        let definitions: [String: Definition]

        enum CodingKeys: String, CodingKey {
            case definitions = "$defs"
        }

        struct Definition: Decodable {
            let values: [String]?

            enum CodingKeys: String, CodingKey {
                case values = "enum"
            }

            init(from decoder: Decoder) throws {
                let fields = try decoder.container(keyedBy: CodingKeys.self)
                // Some definitions use numeric enums, and others are date or object schemas.
                values = try? fields.decode([String].self, forKey: .values)
            }
        }
    }
}

public struct FederalRule: Decodable, Sendable {
    public let rule: OvertimeRule
    public let source: RuleSource
    public let additionalSources: [RuleSource]

    enum CodingKeys: String, CodingKey {
        case additionalSources = "additional_sources"
    }

    public init(from decoder: Decoder) throws {
        rule = try OvertimeRule(from: decoder)
        source = try RuleSource(from: decoder)
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        additionalSources = try fields.decodeIfPresent([RuleSource].self, forKey: .additionalSources) ?? []
    }
}

public struct RoundingRule: Decodable, Sendable {
    public let direction: String
    public let source: RuleSource
    public let options: [Option]

    public struct Option: Decodable, Sendable {
        public let minutes: RoundingMinutes
        public let words: String?
    }
}

public struct RuleSource: Decodable, Sendable {
    public let sourceName: String
    public let section: String
    public let url: URL
    public let readDate: String
    public let httpStatus: Int?
    public let quote: String

    enum CodingKeys: String, CodingKey {
        case section, url, quote
        case sourceName = "source_name"
        case readDate = "read_date"
        case httpStatus = "http_status"
    }
}
