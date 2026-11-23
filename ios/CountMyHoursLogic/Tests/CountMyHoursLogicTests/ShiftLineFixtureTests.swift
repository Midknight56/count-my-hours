import CountMyHoursLogic
import Testing

struct ShiftLineFixtureTests {
    @Test("F1 $name", arguments: try Fixtures.lines())
    func checksShiftLine(_ fixture: LineCase) throws {
        #expect(try ShiftCheck.checkShiftLine(fixture.line, answer: fixture.answer, today: fixture.today, zone: fixture.zone)
                == fixture.expected)
    }
}
