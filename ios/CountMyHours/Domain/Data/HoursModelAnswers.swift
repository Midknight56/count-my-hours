import CountMyHoursLogic
import Foundation
import FoundationModels

@Generable
nonisolated struct HoursShiftAnswer {
  var shifts: [Item]

  @Generable
  nonisolated struct Item {
    var day_ref: String
    var start: String
    var end: String
    var break_min: Int
    var quotes: Quotes
  }

  @Generable
  nonisolated struct Quotes {
    var start: String
    var end: String
    var break_min: String?
  }

  var checkedInput: ShiftAnswer {
    ShiftAnswer(shifts: shifts.map {
      ShiftAnswer.Item(dayRef: $0.day_ref, start: $0.start, end: $0.end, breakMinutes: $0.break_min,
                       quotes: .init(start: $0.quotes.start, end: $0.quotes.end, breakMinutes: $0.quotes.break_min))
    })
  }
}

nonisolated struct HoursStubAnswer: Generable {
  let generatedContent: GeneratedContent
  let checkedInput: StubAnswer

  // Keep the guided schema while decoding each returned field independently.
  static var generationSchema: GenerationSchema {
    GenerationSchema(type: Self.self, properties: [
      .init(name: "period_start", type: DateField?.self),
      .init(name: "period_end", type: DateField?.self),
      .init(name: "regular_hours", type: NumberField?.self),
      .init(name: "overtime_hours", type: NumberField?.self),
      .init(name: "rate", type: NumberField?.self),
      .init(name: "gross", type: NumberField?.self)
    ])
  }

  init(_ content: GeneratedContent) throws {
    generatedContent = content
    checkedInput = try JSONDecoder().decode(StubAnswer.self, from: Data(content.jsonString.utf8))
  }

  @Generable
  fileprivate nonisolated struct DateField {
    var value: String
    var quote: String
  }

  @Generable
  fileprivate nonisolated struct NumberField {
    var value: Double
    var quote: String
  }
}

@Generable
nonisolated struct HoursRulesAnswer {
  var cards: [Card]

  @Generable
  nonisolated struct Card {
    var topic: String
    var quote: String
  }

  var checkedInput: RuleAnswer {
    RuleAnswer(cards: cards.map { .init(topic: $0.topic, quote: $0.quote) })
  }
}

@Generable
nonisolated struct HoursNoteAnswer {
  var subject: String
  var body: String

  var checkedInput: Note { Note(subject: subject, body: body) }
}
