import CountMyHoursLogic
import Foundation
import FoundationModels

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
