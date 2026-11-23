import CountMyHoursLogic
import Foundation

nonisolated struct HoursNote: Codable {
  let id: String
  var note: Note
  var sentAt: String?

  static func template(model: Note?, shared: URL) throws -> Note {
    if let model, Slots.checkNote(model) { return model }
    return try Slots.builtinNote(data: SharedData(shared: shared))
  }

  static func fill(_ template: Note, values: [String: String]) -> Note {
    if let note = Slots.fillNote(template, values: values) { return note }
    // Preserve unresolved slots for editing while filling the known values once.
    func substitute(_ text: String) -> String {
      let output = NSMutableString(string: text)
      let source = text as NSString
      for match in slotPattern.matches(in: text, range: NSRange(location: 0, length: source.length)).reversed() {
        let key = source.substring(with: match.range(at: 1))
        guard let value = values[key], !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
        output.replaceCharacters(in: match.range, with: value)
      }
      return output as String
    }
    return Note(subject: substitute(template.subject), body: substitute(template.body))
  }

  static func exportable(_ note: Note) -> Bool {
    !note.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && !note.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && !(note.subject + note.body).contains("{")
      && !(note.subject + note.body).contains("}")
  }

  enum Part {
    case text(String)
    case blank(String)
  }

  static func parts(of text: String) -> [Part] {
    let source = text as NSString
    var parts: [Part] = []
    var end = 0
    for match in slotPattern.matches(in: text, range: NSRange(location: 0, length: source.length)) {
      if end < match.range.location {
        parts.append(.text(source.substring(with: NSRange(location: end, length: match.range.location - end))))
      }
      parts.append(.blank(source.substring(with: match.range(at: 1))))
      end = NSMaxRange(match.range)
    }
    if end < source.length { parts.append(.text(source.substring(from: end))) }
    return parts
  }

  static func missingSlots(in note: Note) -> [String] {
    var seen: Set<String> = []
    return (parts(of: note.subject) + parts(of: note.body)).compactMap { part in
      guard case let .blank(slot) = part, seen.insert(slot).inserted else { return nil }
      return slot
    }
  }

  private static let slotPattern = try! NSRegularExpression(pattern: #"\{\{([A-Z_]+)\}\}"#)
}

extension AppModel {
  func hoursNote(_ id: String) -> HoursNote? {
    getHoursPrivate("hours_note", id, as: HoursNote.self)
  }

  func saveHoursNote(_ note: HoursNote) -> Bool {
    guard !storeUnreadable, !accountSwitching, !deletingData else { return false }
    return putHoursPrivate("hours_note", note.id, note)
  }

  var hoursExportBlocked: Bool {
    scopedHoursPrivate("hours_note", as: HoursNote.self).contains { !HoursNote.exportable($0.note) }
  }
}
