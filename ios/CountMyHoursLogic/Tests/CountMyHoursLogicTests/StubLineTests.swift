import CountMyHoursLogic
import Testing

struct StubLineTests {
    static let fixturePath = "logic/stub_line_cases.json"
    static let rangeFixturePath = "logic/stub_period_ranges.json"
    static let rateFixturePath = "logic/stub_rates.json"

    struct StubLineCase: Decodable, NamedCase {
        let name: String
        let source: String
        let answer: StubAnswer
        let expected: CheckedStub
    }

    struct PeriodCase: Decodable, NamedCase {
        enum Side: String, Decodable { case period_start, period_end }

        let name: String
        let source: String?
        let answer: StubAnswer
        let side: Side
        let device: Bool
        let expected: Quoted<String>?
    }

    struct RateCase: Decodable, NamedCase {
        enum Field: String, Decodable { case rate_cents, overtime_minutes }

        let name: String
        let source: String?
        let answer: StubAnswer
        let field: Field
        let expected: Quoted<Int>?
    }

    static func ranges() throws -> [PeriodCase] {
        try Fixtures.load(rangeFixturePath, as: Cases<PeriodCase>.self).cases
    }

    static func rates() throws -> [RateCase] {
        try Fixtures.load(rateFixturePath, as: Cases<RateCase>.self).cases
    }

    @Test("a pay period with one written year", arguments: try StubLineTests.ranges())
    func periodRange(_ fixture: PeriodCase) {
        let stub = StubCheck.checkStub(fixture.answer, sourceText: fixture.source, device: fixture.device)
        let value = fixture.side == .period_start ? stub.periodStart : stub.periodEnd
        #expect(value == fixture.expected)
    }

    @Test("a stub with a potential multiplier or premium", arguments: try StubLineTests.rates())
    func rateEvidence(_ fixture: RateCase) {
        let stub = StubCheck.checkStub(fixture.answer, sourceText: fixture.source)
        let value = fixture.field == .rate_cents ? stub.rateCents : stub.overtimeMinutes
        #expect(value == fixture.expected)
    }

    @Test func aCloudRateQuoteWithPremiumWordsIsRefused() {
        let source = "Regular rate $18.50\nOvertime premium $27.75"
        let answer = StubAnswer(rate: .init(value: 18.5, quote: source))
        #expect(StubCheck.checkStub(answer, sourceText: source).rateCents == nil)
    }

    @Test func slashPeriodUsesTheOrderProvenByTheRange() {
        let source = "Period 01/10/2026 to 14/10/2026"
        let answer = StubAnswer(periodStart: .init(value: "01/10/2026", quote: source),
                                periodEnd: .init(value: "14/10/2026", quote: source))
        let checked = StubCheck.checkStub(answer, sourceText: source, device: true)
        #expect(checked.periodStart?.value == "2026-10-01")
        #expect(checked.periodEnd?.value == "2026-10-14")
    }

    @Test func ambiguousSlashPeriodDoesNotBorrowOrderFromUnrelatedDates() {
        let source = "Period 10/01/2026 to 10/11/2026\nPaid October 1, 2026"
        let answer = StubAnswer(periodStart: .init(value: "10/01/2026", quote: "10/01/2026"),
                                periodEnd: .init(value: "10/11/2026", quote: "10/11/2026"))
        let checked = StubCheck.checkStub(answer, sourceText: source, device: true)
        #expect(checked.periodStart == nil)
        #expect(checked.periodEnd == nil)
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
