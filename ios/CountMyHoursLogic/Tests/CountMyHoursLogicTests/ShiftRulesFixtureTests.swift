import CountMyHoursLogic
import Testing

struct ShiftRulesFixtureTests {
    @Test("Rules $name", arguments: try Fixtures.shiftRules())
    func readsShiftByRules(_ fixture: ShiftRulesCase) {
        #expect(ShiftRules.readShiftByRules(fixture.line, today: fixture.today, zone: fixture.zone) == fixture.expected)
    }

    @Test("The iPad proof shift needs a model read and accepts the scripted answer")
    func proofShiftNeedsModelRead() throws {
        let line = "2026-11-02: Started at 09:00 and finished at 17:30"
        let today = "2026-11-28"
        let zone = "-05:00"
        #expect(ShiftRules.readShiftByRules(line, today: today, zone: zone) == nil)

        let answer = ShiftAnswer(shifts: [.init(dayRef: "2026-11-02", start: "09:00", end: "17:30", breakMinutes: 0,
                                                quotes: .init(start: "09:00", end: "17:30"))])
        let proposed = try ShiftCheck.checkShiftLine(line, answer: answer, today: today, zone: zone)
        let shifts = try #require(proposed)
        #expect(shifts.count == 1)
        let shift = try #require(shifts.first)
        #expect(shift.date == "2026-11-02")
        #expect(shift.start == "2026-11-02T09:00:00-05:00")
        #expect(shift.end == "2026-11-02T17:30:00-05:00")
        #expect(shift.unpaidBreakMinutes == 0)
    }
}
