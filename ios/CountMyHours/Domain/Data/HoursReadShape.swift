import Foundation
import HybridKit

nonisolated struct HoursReadShape {
  let value: JSONValue
  var leftOut: [LeftOut] = []

  static func schema(for feature: HoursFeature, shared schema: SchemaGuard) -> SchemaGuard {
    guard feature == .schedule,
          var root = schema.schema.objectValue, var properties = root["properties"]?.objectValue,
          var days = properties["days"]?.objectValue, var row = days["items"]?.objectValue,
          var fields = row["properties"]?.objectValue else { return schema }
    // iPhone also asks for the original printed clocks to verify the model's conversions.
    fields["start_written"] = .object(["type": .string("string")])
    fields["end_written"] = .object(["type": .string("string")])
    row["properties"] = .object(fields)
    days["items"] = .object(row)
    properties["days"] = .object(days)
    root["properties"] = .object(properties)
    return SchemaGuard(schema: .object(root), resolve: schema.resolve)
  }

  static func read(_ text: String, feature: HoursFeature, schema: SchemaGuard, repair: Bool) -> Self? {
    guard let raw = parse(text, feature: feature) else { return nil }
    if !repair { return schema.isValid(raw) ? Self(value: raw) : nil }
    if feature == .schedule && schema.isValid(raw) { return Self(value: raw) }
    if feature == .schedule {
      // A schedule gets shape repair only when at least one compact clock needs retyping.
      guard raw["days"]?.arrayValue?.contains(where: { row in
        ["start", "end"].contains { key in row[key]?.stringValue.flatMap(compactClock) != nil }
      }) == true else { return nil }
    }
    var input = raw
    var omitted: [LeftOut] = []
    if feature == .stub, var fields = raw.objectValue {
      let required = schema.schema["required"]?.arrayValue?.compactMap(\.stringValue) ?? []
      guard required.contains(where: { fields[$0] != nil }) else { return nil }
      for key in required where fields[key] == nil {
        fields[key] = .null
        omitted.append(LeftOut(path: "/" + key, raw: .null))
      }
      input = .object(fields)
    }
    guard case let .success(repaired) = schema.salvageDeviceAnswer(input, retype: { path, text in
      retype(feature, path: path, text: text)
    }) else { return nil }
    // The person must review the entire shift line when any shift entry is lost.
    if feature == .shift, repaired.leftOut.contains(where: {
      $0.path.wholeMatch(of: #//shifts/[0-9]+/#) != nil
    }) { return nil }
    return Self(value: repaired.value, leftOut: repaired.leftOut + omitted)
  }

  private static func parse(_ text: String, feature: HoursFeature) -> JSONValue? {
    func json(_ text: String) -> JSONValue? {
      // Foundation reads trailing commas. Scan past JSON strings before looking for a trailing comma.
      let token = #/"(?:[^"\\]|\\[\s\S])*"|(,)[ \t\r\n]*[}\]]/#
      guard !text.matches(of: token).contains(where: { $0.1 != nil }) else { return nil }
      return try? JSONValue(json: text)
    }
    let fence = #/```[A-Za-z]*[ \t]*\r?\n?([\s\S]*?)(?:```|$)/#
    guard let value = json(text) ?? text.firstMatch(of: fence).flatMap({ json(String($0.1)) }) else { return nil }
    if value.arrayValue != nil {
      switch feature {
      case .shift: return .object(["shifts": value])
      case .schedule: return .object(["days": value])
      default: break
      }
    }
    return value
  }

  private static func retype(_ feature: HoursFeature, path: String, text: String) -> JSONValue? {
    switch feature {
    case .shift:
      guard path.wholeMatch(of: #//shifts/[0-9]+/(start|end)/#) != nil,
            !(path.hasSuffix("/start") && text.trimmingCharacters(in: .whitespacesAndNewlines)
              .wholeMatch(of: /24:?00/) != nil) else { return nil }
      return ValueReaders.time(text).map(JSONValue.string)
    case .schedule:
      guard path.wholeMatch(of: #//days/[0-9]+/(start|end)/#) != nil else { return nil }
      return compactClock(text).map(JSONValue.string)
    case .stub:
      switch path {
      case "/regular_hours/value", "/overtime_hours/value":
        return ValueReaders.number(text, allowedUnits: ["h", "hr", "hrs", "hour", "hours"]).map(JSONValue.number)
      case "/rate/value":
        let amount = text.trimmingCharacters(in: .whitespacesAndNewlines)
          .wholeMatch(of: #/([$][0-9,.]+)\s*(?:/\s*(?:h|hr|hrs|hour)|per hour)/#.ignoresCase())?.1
        return ValueReaders.number(amount.map(String.init) ?? text, allowedUnits: ["$"]).map(JSONValue.number)
      case "/gross/value":
        return ValueReaders.number(text, allowedUnits: ["$"]).map(JSONValue.number)
      default:
        return nil
      }
    case .rules, .note:
      return nil
    }
  }

  private static func compactClock(_ text: String) -> String? {
    guard text.trimmingCharacters(in: .whitespacesAndNewlines)
      .wholeMatch(of: /(?:[01][0-9]|2[0-3])[0-9]{2}/) != nil else { return nil }
    return ValueReaders.time(text)
  }

  static func droppedScheduleDays(_ leftOut: [LeftOut]) -> [String] {
    leftOut.compactMap { omission in
      guard let match = omission.path.wholeMatch(of: #//days/([0-9]+)/#), let index = Int(match.1) else { return nil }
      let name = omission.raw["day"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
      return name.flatMap { $0.isEmpty ? nil : $0 } ?? S.t(.scheduleRowNumber, ["row": String(index + 1)])
    }
  }
}
