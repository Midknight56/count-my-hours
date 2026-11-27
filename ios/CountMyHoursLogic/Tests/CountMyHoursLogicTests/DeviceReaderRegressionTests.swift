import CountMyHoursLogic
import Foundation
import Testing

struct DeviceReaderRegressionTests {
    @Test("The pasted 32 hour stub keeps each supported number through answer shape differences")
    func pastedNumbers() throws {
        let source = "2026-11-02 to 2026-11-15. Regular 32 hours. Overtime 0 hours. Rate $20.00. Gross pay $640.00"
        let json = """
        {
          "period_start": {"value": "2026-11-02", "quote": "2026-11-02"},
          "period_end": {"value": "2026-11-15", "quote": "2026-11-15"},
          "regular_hours": {"value": "32", "quote": "Regular hours 32"},
          "overtime_hours": 0,
          "rate": {"value": "$20.00", "quote": "Rate $20.00"},
          "gross": {"value": "$640.00", "quote": "$640.00"}
        }
        """
        let answer = try JSONDecoder().decode(StubAnswer.self, from: Data(json.utf8))
        let stub = StubCheck.checkStub(answer, sourceText: source, device: true)
        #expect(stub.periodStart?.value == "2026-11-02")
        #expect(stub.periodEnd?.value == "2026-11-15")
        #expect(stub.regularMinutes?.value == 1_920)
        #expect(stub.overtimeMinutes == nil)
        #expect(stub.rateCents?.value == 2_000)
        #expect(stub.grossCents?.value == 64_000)
        #expect(stub.regularMinutes?.quote == "32")

        let partialJSON = #"""
        {"regular_hours":{"value":"33","quote":"Regular 33 hours"},
         "rate":{"value":null,"quote":"Rate $20.00"},
         "gross":{"value":"$640.00","quote":"Gross pay $640.00"}}
        """#
        let partial = try JSONDecoder().decode(StubAnswer.self, from: Data(partialJSON.utf8))
        let checked = StubCheck.checkStub(partial, sourceText: source, device: true)
        #expect(checked.regularMinutes == nil)
        #expect(checked.rateCents == nil)
        #expect(checked.grossCents?.value == 64_000)
    }

    @Test("Local stubs need overtime words for overtime hours and regular words when an overtime label is present")
    func overtimeLabels() {
        let quote = "Extra 4 @ 27.75"
        let answer = StubAnswer(regularHours: .init(value: 4, quote: quote),
                                overtimeHours: .init(value: 4, quote: quote),
                                rate: .init(value: 27.75, quote: quote))
        let checked = StubCheck.checkStub(answer, device: true)
        #expect(checked.regularMinutes == nil)
        #expect(checked.rateCents == nil)
        #expect(checked.overtimeMinutes?.value == 240)
        let unlabelled = StubAnswer(overtimeHours: .init(value: 7, quote: "7Z"))
        #expect(StubCheck.checkStub(unlabelled, sourceText: "Hrs 7Z rte 18.5O grss 1332", device: true).overtimeMinutes == nil)
        #expect(StubCheck.checkStub(answer).regularMinutes?.value == 240)
    }

    @Test("Conflicting current gross amounts are blank and year to date amounts are ignored")
    func grossAmounts() {
        let quote = "Gross $1,332.00"
        let answer = StubAnswer(gross: .init(value: 1332, quote: quote))
        let ytd = "\(quote) YTD Gross $24,100.00"
        let revised = "\(ytd). Corrected total pay: $1,350.00."
        #expect(StubCheck.checkStub(answer, sourceText: ytd, device: true).grossCents?.value == 133_200)
        #expect(StubCheck.checkStub(answer, sourceText: revised, device: true).grossCents == nil)
        #expect(StubCheck.checkStub(answer, sourceText: revised).grossCents?.value == 133_200)
    }

    @Test("An overlapping local shift rejects the whole proposal")
    func overlappingShifts() throws {
        let line = "9 to 5, no wait, 9 to 6"
        let answer = ShiftAnswer(shifts: [
            .init(dayRef: "today", start: "09:00", end: "17:00", breakMinutes: 0, quotes: .init(start: "9", end: "5")),
            .init(dayRef: "today", start: "09:00", end: "18:00", breakMinutes: 0, quotes: .init(start: "9", end: "6"))
        ])
        #expect(try ShiftCheck.checkShiftLine(line, answer: answer, today: "2026-10-14", zone: "-03:00",
                                             deviceAnswer: true) == nil)
        #expect(try ShiftCheck.checkShiftLine(line, answer: answer, today: "2026-10-14", zone: "-03:00")?.count == 2)
    }

    @Test("A reversed span blanks only its own schedule day")
    func reversedScheduleSpans() {
        let days: [ScheduleAnswer.Day] = [
            .init(day: "Mon 10/19", start: "08:00", end: "12:00"),
            .init(day: "Wed 10/21", start: "08:00", end: "16:00"),
            .init(day: "Mon 10/19", start: "01:00", end: "05:00")
        ]
        let answer = ScheduleAnswer(days: days)
        let blank = ScheduleAnswer.Day(day: "Mon 10/19", start: "", end: "")
        #expect(ScheduleCheck.checkSchedule(answer, device: true) == [blank, days[1], blank])
        #expect(ScheduleCheck.checkSchedule(answer) == days)
    }

    @Test("The October pay period uses the year printed at the end of its range")
    func trailingYear() {
        let source = """
        Pay period: Oct 1 - Oct 14, 2026
        Regular 72.00 hrs @ 18.50
        Overtime 4.00
        Gross $1,443.00
        """
        let period = "Oct 1 - Oct 14, 2026"
        let answer = StubAnswer(
            periodStart: .init(value: "Oct 1", quote: period),
            periodEnd: .init(value: "Oct 14, 2026", quote: period),
            regularHours: .init(value: 72, quote: "72.00 hrs"),
            overtimeHours: .init(value: 4, quote: "Overtime 4.00"),
            rate: .init(value: 18.50, quote: "@ 18.50"),
            gross: .init(value: 1443, quote: "Gross $1,443.00")
        )
        let stub = StubCheck.checkStub(answer, sourceText: source, device: true)
        #expect(stub.periodStart?.value == "2026-10-01")
        #expect(stub.periodEnd?.value == "2026-10-14")
        #expect(stub.regularMinutes?.value == 4_320)
        #expect(stub.overtimeMinutes?.value == 240)
        #expect(stub.rateCents?.value == 1_850)
        #expect(stub.grossCents?.value == 144_300)
    }

    @Test("The column aligned stub keeps regular hours and gross and refuses cropped overtime evidence")
    func columnAlignedStub() {
        let source = """
        Regular       72.00     1,332.00
        Overtime 1.5x  4.00       111.00
        Gross pay               1,443.00
        Oct 1, 2026 - Oct 14, 2026
        """
        let answer = StubAnswer(
            periodStart: .init(value: "2026-10-01", quote: "Oct 1, 2026"),
            periodEnd: .init(value: "2026-10-14", quote: "Oct 14, 2026"),
            regularHours: .init(value: 72, quote: "Regular 72.00"),
            overtimeHours: .init(value: 4, quote: "Overtime 4.00"),
            rate: .init(value: 1.5, quote: "Overtime 1.5x"),
            gross: .init(value: 1443, quote: "Gross pay 1,443.00")
        )
        let stub = StubCheck.checkStub(answer, sourceText: source, device: true)
        #expect(stub.periodStart?.value == "2026-10-01")
        #expect(stub.periodEnd?.value == "2026-10-14")
        #expect(stub.regularMinutes?.value == 4_320)
        #expect(stub.overtimeMinutes == nil)
        #expect(stub.rateCents == nil)
        #expect(stub.grossCents?.value == 144_300)
        let cropped = StubAnswer(rate: .init(value: 1.5, quote: "1.5"))
        #expect(StubCheck.checkStub(cropped, sourceText: source, device: true).rateCents == nil)
    }

    @Test("The October shift reads single letter time of day suffixes and a one hour lunch")
    func singleLetterMeridiem() throws {
        let line = "10/12 in at 8:45a out 5:15p lunch 1 hr"
        let answer = ShiftAnswer(shifts: [
            .init(dayRef: "10/12", start: "08:45", end: "17:15", breakMinutes: 60,
                  quotes: .init(start: "8:45", end: "5:15", breakMinutes: "1 hr"))
        ])
        let today = "2026-11-26"
        let zone = "America/Jamaica"
        // The recorded model answer quoted only "in" and "out". The app tries its rules before calling the model.
        let shifts = try #require(ShiftRules.readShiftByRules(line, today: today, zone: zone))
        #expect(try ShiftCheck.checkShiftLine(line, answer: answer, today: today, zone: zone) == shifts)
        let wrongHalf = ShiftAnswer(shifts: [
            .init(dayRef: "10/12", start: "08:45", end: "05:15", breakMinutes: 60,
                  quotes: .init(start: "8:45a", end: "5:15p", breakMinutes: "1 hr"))
        ])
        #expect(try ShiftCheck.checkShiftLine(line, answer: wrongHalf, today: today, zone: zone) == nil)
        let shift = try #require(shifts.first)
        #expect(shifts.count == 1)
        #expect(shift.date == "2026-10-12")
        let start = try Time.localStamp(shift.date, time: "08:45", zone: zone)
        let end = try Time.localStamp(shift.date, time: "17:15", zone: zone)
        #expect(shift.start == start)
        #expect(shift.end == end)
        #expect(shift.unpaidBreakMinutes == 60)
    }
}
