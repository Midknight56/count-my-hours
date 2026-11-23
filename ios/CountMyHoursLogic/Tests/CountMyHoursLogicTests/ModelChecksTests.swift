import CountMyHoursLogic
import Foundation
import Testing

struct ModelChecksTests {
    @Test("F1 refuses quotes that drop a leading digit or change an explicit time of day")
    func checksTimeQuotes() throws {
        func check(_ line: String, _ start: String, _ end: String, _ startQuote: String, _ endQuote: String) throws -> [ProposedShift]? {
            let answer = ShiftAnswer(shifts: [.init(dayRef: "today", start: start, end: end, breakMinutes: 0,
                                                    quotes: .init(start: startQuote, end: endQuote))])
            return try ShiftCheck.checkShiftLine(line, answer: answer, today: "2026-03-09", zone: "-04:00")
        }
        #expect(try check("19:45 to 22:00", "09:45", "22:00", "9:45", "22:00") == nil)
        #expect(try check("9 am to 5 pm", "21:00", "17:00", "9", "5") == nil)
        #expect(try check("9 pm to 5 am", "21:00", "05:00", "9", "5")?.count == 1)
    }

    @Test("F2 checks times in the proposed schedule row", arguments: Fixtures.schedules)
    func checksSchedule(_ path: String) throws {
        struct Fixture: Decodable {
            let answer: ScheduleAnswer
            let expected: [ScheduleAnswer.Day]
        }
        let fixture: Fixture = try Fixtures.load(path)
        #expect(ScheduleCheck.checkSchedule(fixture.answer) == fixture.expected)
    }

    @Test("F4 keeps exact quotes", arguments: Fixtures.rules)
    func checksRules(_ path: String) throws {
        let fixture: RuleFixture = try Fixtures.load(path)
        #expect(try RuleCheck.checkRules(fixture.text, answer: fixture.answer, data: Fixtures.domain()) == fixture.expected)
    }

    @Test("F5 note accepted: $expected", arguments: Fixtures.notes)
    func checksNote(_ path: String) throws {
        let fixture: NoteFixture = try Fixtures.load(path)
        #expect(Slots.checkNote(fixture.answer) == fixture.expected)
    }

    @Test("refuses a digit even with all slots present and blocks unknown slots")
    func checksUnknownSlots() throws {
        let fixture: NoteFixture = try Fixtures.load(Fixtures.notes[0])
        let values = try Fixtures.pay().note.values
        let digit = Note(subject: "Hours ２ for {{PERIOD}}", body: fixture.answer.body)
        let unknown = Note(subject: fixture.answer.subject, body: fixture.answer.body + " {{EXTRA}}")
        #expect(!Slots.checkNote(digit))
        #expect(Slots.fillNote(unknown, values: values) == nil)
        #expect(try Slots.fillNote(Slots.builtinNote(data: Fixtures.domain()), values: values)?.subject == "Hours for March 1 to 14")
    }

    @Test("F1 sends only the exact redacted line that was approved and its date context")
    func approvesExactCloudLine() throws {
        let fields = try privateFields()
        let today = "2026-03-09"
        let own = try #require(fields["own_name"])
        let employer = try #require(fields["employer_name"])
        let scheduleName = try #require(fields["name_on_schedule"])
        let deviceOnly = try deviceOnlyFields(fields)
        let line = "\(own.uppercased()) at \(employer) (\(scheduleName)) worked 9 to 5"
        let preview = ShiftCheck.cloudPreview(line, today: today, deviceOnly: deviceOnly)
        #expect(ShiftCheck.cloudBody(line, today: today, deviceOnly: deviceOnly, shownAndApproved: nil) == nil)
        #expect(ShiftCheck.cloudBody(line + ":30", today: today, deviceOnly: deviceOnly, shownAndApproved: preview) == nil)
        let body = try #require(ShiftCheck.cloudBody(line, today: today, deviceOnly: deviceOnly, shownAndApproved: preview))
        #expect(body == CloudLine(line: "at  () worked 9 to 5", date: today, weekday: "Monday"))
        let json = String(decoding: try JSONEncoder().encode(body), as: UTF8.self)
        for value in fields.values { #expect(!json.lowercased().contains(value.lowercased())) }
        let stub = try #require(fields["stub_text"])
        let schedule = try #require(fields["schedule_text"])
        let picture = try #require(fields["stub_picture"])
        #expect(ShiftCheck.cloudPreview(stub + " Worked 9 to 5", today: today, deviceOnly: deviceOnly) == nil)
        #expect(ShiftCheck.cloudPreview(schedule, today: today, deviceOnly: deviceOnly) == nil)
        #expect(ShiftCheck.cloudPreview(picture, today: today, deviceOnly: deviceOnly) == nil)
    }

    @Test("F4 sends only public page text and rejects private inputs")
    func checksPublicPage() throws {
        let fixture: RuleFixture = try Fixtures.load(Fixtures.rules[0])
        let fields = try privateFields()
        let deviceOnly = try deviceOnlyFields(fields)
        let body = try #require(RuleCheck.cloudBody(fixture.text, deviceOnly: deviceOnly))
        #expect(body == CloudRules(text: fixture.text))
        let json = String(decoding: try JSONEncoder().encode(body), as: UTF8.self)
        for value in fields.values {
            #expect(!json.contains(value))
            #expect(RuleCheck.cloudBody(fixture.text + "\n" + value, deviceOnly: deviceOnly) == nil)
        }
    }

    @Test("F5 sends the kind of gap and tone alone")
    func checksCloudNoteRequest() throws {
        let fields = try privateFields()
        #expect(Slots.cloudBody(kind: "short", tone: "polite") == CloudNote(kind: "short", tone: "polite"))
        #expect(Slots.cloudBody(kind: try #require(fields["stub_text"]), tone: "polite") == nil)
        #expect(Slots.cloudBody(kind: "short", tone: try #require(fields["own_name"])) == nil)
    }

    @Test("constructs a stored shift from its allowed fields")
    func checksStoredFields() throws {
        let fixture: RecordFixture = try Fixtures.load(Fixtures.recordPath)
        let fields = try privateFields()
        let fixtureJSON = try JSONSerialization.jsonObject(with: JSONEncoder().encode(fixture.shift))
        var input = try #require(fixtureJSON as? [String: Any])
        for (key, value) in fields { input[key] = value }
        let draft = try JSONDecoder().decode(ShiftInput.self, from: JSONSerialization.data(withJSONObject: input))
        let shift = try Record.addShift(draft, enteredAt: fixture.enteredAt).shift
        let storedJSON = try JSONSerialization.jsonObject(with: JSONEncoder().encode(shift))
        let stored = try #require(storedJSON as? [String: Any])
        #expect(Set(stored.keys) == Set(input.keys).subtracting(fields.keys).union(["entered_at"]))
    }

    @Test("checks two weeks of typed shifts, fills a note, and exports the dated log")
    func checksTypedShifts() throws {
        let rows = [
            ("2026-03-02", "17:00"), ("2026-03-04", "17:00"), ("2026-03-06", "17:00"),
            ("2026-03-10", "17:00"), ("2026-03-13", "12:30"),
        ]
        let saved = try rows.enumerated().map { index, row in
            let (date, end) = row
            let line = "\(date) 09:00 to \(end)"
            let answer = ShiftAnswer(shifts: [.init(dayRef: date, start: "09:00", end: end, breakMinutes: 0,
                                                    quotes: .init(start: "09:00", end: end))])
            let proposed = try #require(try ShiftCheck.checkShiftLine(line, answer: answer, today: date, zone: "America/New_York"))
            #expect(proposed.count == 1)
            let shift = try #require(proposed.first)
            let input = ShiftInput(id: "shift-\(index)", date: shift.date, start: shift.start, end: shift.end,
                                   unpaidBreakMinutes: shift.unpaidBreakMinutes, source: .typed, planned: false, note: "", struck: false)
            return try Record.addShift(input, enteredAt: "\(date)T21:00:00Z")
        }
        let fixture = try #require(try Fixtures.stubs().first)
        let stub = StubCheck.checkStub(fixture.answer, sourceText: fixture.text)
        let period = try Periods.periodFor("2026-03-13", kind: .biweekly, anchor: "2026-03-01")
        #expect(period.start == stub.periodStart?.value)
        #expect(period.end == stub.periodEnd?.value)
        let totals = try Overtime.payTotals(saved.map(\.shift.input.timing), weekStart: 1,
                                           rule: .weekly(thresholdHours: 40, multiplier: 1.5), rateCents: 1500,
                                           timeZone: "America/New_York", period: period)
        let data = try Fixtures.domain()
        let stubTotals = StubTotals(regularMinutes: stub.regularMinutes?.value, overtimeMinutes: stub.overtimeMinutes?.value,
                                    grossCents: stub.grossCents?.value)
        let verdict = try Gap.checkGap(totals.loggedMinutes, expectedGross: totals.expectedGrossCents,
                                      stub: stubTotals, rateCents: 1500, currency: "USD", data: data)
        #expect(verdict.line == "Paid 32 h. You logged 35.5 h. $52.50 short.")
        let values = try Fixtures.pay().note.values
        #expect(try Slots.fillNote(Slots.builtinNote(data: data), values: values)?.body.contains("$52.50") == true)
        let csv = String(decoding: try Record.buildCSV(saved, data: data), as: UTF8.self)
        for record in saved { #expect(csv.contains(record.shift.enteredAt)) }
    }
}

private struct RuleFixture: Decodable {
    let text: String
    let answer: RuleAnswer
    let expected: [RuleAnswer.Card]
}

private struct NoteFixture: Decodable {
    let answer: Note
    let expected: Bool
}

private func privateFields() throws -> [String: String] {
    let values = try Fixtures.pay().note.values
    let own = try #require(values["NAME"])
    return [
        "own_name": own,
        "employer_name": try #require(values["EMPLOYER"]),
        "name_on_schedule": own.split(separator: " ").reversed().joined(separator: ", "),
        "stub_text": own + "\nA private pay slip reads 32 h.",
        "schedule_text": "Late stock shift at a private site.",
        "stub_picture": "private stub bytes",
        "schedule_picture": "private schedule bytes",
    ]
}

private func deviceOnlyFields(_ fields: [String: String]) throws -> DeviceOnlyText {
    try JSONDecoder().decode(DeviceOnlyText.self, from: JSONEncoder().encode(fields))
}
