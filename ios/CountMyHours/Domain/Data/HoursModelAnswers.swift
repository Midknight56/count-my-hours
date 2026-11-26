import CountMyHoursLogic
import Foundation
import FoundationModels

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
