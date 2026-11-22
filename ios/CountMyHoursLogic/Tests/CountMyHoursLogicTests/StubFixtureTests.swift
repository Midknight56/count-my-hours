import CountMyHoursLogic
import Testing

struct StubFixtureTests {
    @Test("F3 $name", arguments: try Fixtures.stubs())
    func checksStub(_ fixture: StubCase) {
        #expect(StubCheck.checkStub(fixture.answer, sourceText: fixture.text) == fixture.expected)
    }
}
