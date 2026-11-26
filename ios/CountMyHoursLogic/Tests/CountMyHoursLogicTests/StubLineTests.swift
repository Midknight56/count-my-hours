import CountMyHoursLogic
import Testing

struct StubLineTests {
    static let fixturePath = "logic/stub_line_cases.json"

    struct StubLineCase: Decodable, NamedCase {
        let name: String
        let source: String
        let answer: StubAnswer
        let expected: CheckedStub
    }

    static func cases() throws -> [StubLineCase] {
        try Fixtures.load(fixturePath, as: Cases<StubLineCase>.self).cases
    }

    @Test("a pasted stub whose quote is only the label", arguments: try StubLineTests.cases())
    func pastedStub(_ fixture: StubLineCase) {
        #expect(StubCheck.checkStub(fixture.answer, sourceText: fixture.source) == fixture.expected)
    }

    @Test("a photo has no pasted text to look along")
    func photo() throws {
        let fixture = try #require(try Self.cases().first)
        #expect(StubCheck.checkStub(fixture.answer) == StubCheck.checkStub(StubAnswer()))
    }
}
