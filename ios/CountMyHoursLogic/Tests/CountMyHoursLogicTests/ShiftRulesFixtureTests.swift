import CountMyHoursLogic
import Testing

struct ShiftRulesFixtureTests {
    @Test("Rules $name", arguments: try Fixtures.shiftRules())
    func readsShiftByRules(_ fixture: ShiftRulesCase) {
        #expect(ShiftRules.readShiftByRules(fixture.line, today: fixture.today, zone: fixture.zone) == fixture.expected)
    }
}
