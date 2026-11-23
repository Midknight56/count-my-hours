import CountMyHoursLogic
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

@Generable
nonisolated struct HoursStubAnswer {
  var period_start: DateField?
  var period_end: DateField?
  var regular_hours: NumberField?
  var overtime_hours: NumberField?
  var rate: NumberField?
  var gross: NumberField?

  @Generable
  nonisolated struct DateField {
    var value: String
    var quote: String

    var evidence: Quoted<String> { Quoted(value: value, quote: quote) }
  }

  @Generable
  nonisolated struct NumberField {
    var value: Double
    var quote: String

    var evidence: Quoted<Double> { Quoted(value: value, quote: quote) }
  }

  var checkedInput: StubAnswer {
    StubAnswer(periodStart: period_start?.evidence, periodEnd: period_end?.evidence,
               regularHours: regular_hours?.evidence, overtimeHours: overtime_hours?.evidence,
               rate: rate?.evidence, gross: gross?.evidence)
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
