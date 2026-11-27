import CountMyHoursLogic
import Foundation
import Testing

struct StubFoldQuoteTests {
    // The stub-05 text, with the runs of spaces a pasted pay stub keeps.
    static let source = "Regular       72.00     1,332.00\nOvertime 1.5x  4.00       111.00\nGross pay               1,443.00\nOct 1, 2026 - Oct 14, 2026"

    // Two answers the Mac's on-device model gave for stub-05 (live run, 27 Nov).
    static let answers = [
        #"{"regular_hours": {"value": 72, "quote": "Regular 72.00"}, "gross": {"quote": "Gross pay 1,443.00", "value": 1443}, "period_end": {"quote": "Oct 1, 2026 - Oct 14, 2026", "value": "Oct 14, 2026"}, "overtime_hours": {"quote": "Overtime 1.5x", "value": 4}, "rate": {"value": 72, "quote": "Regular 32.00"}, "period_start": {"value": "Oct 1, 2026", "quote": "Oct 1, 2026 - Oct 14, 2026"}}"#,
        #"{"gross": {"quote": "Gross pay 1,443.00", "value": 1443}, "period_start": {"quote": "Oct 1, 2026", "value": "Oct 1, 2026"}, "regular_hours": {"value": 72, "quote": "Regular 72.00"}, "rate": {"value": 1332, "quote": "Regular 32.00"}, "period_end": {"quote": "Oct 14, 2026", "value": "Oct 14, 2026"}, "overtime_hours": {"value": 4, "quote": "Overtime 1.5x 4.00"}}"#,
    ]

    @Test(arguments: answers.indices)
    func modelStubKeepsTheSourceQuotes(_ index: Int) throws {
        let answer = try JSONDecoder().decode(StubAnswer.self, from: Data(Self.answers[index].utf8))
        let model = StubCheck.checkModelStub(answer, sourceText: Self.source, device: true, readSlashDate: { _, _ in nil })
        #expect(model.regularMinutes == Quoted(value: 4_320, quote: "Regular       72.00"))
        #expect(model.grossCents == Quoted(value: 144_300, quote: "Gross pay               1,443.00"))
        #expect(model.overtimeMinutes == (index == 0 ? nil : Quoted(value: 240, quote: "Overtime 1.5x  4.00")))
        #expect(model.periodStart?.value == "2026-10-01")
        #expect(model.periodEnd?.value == "2026-10-14")
        #expect(model.rateCents == nil)
    }

    @Test(arguments: [false, true])
    func refusesRateWhenRegularPayExceedsGross(_ model: Bool) throws {
        let raw = #"{"rate": {"value": 1332, "quote": "1,332.00"}, "period_end": {"value": "Oct 14, 2026", "quote": "Oct 14, 2026"}, "gross": {"value": 1443, "quote": "Gross pay 1,443.00"}, "period_start": {"quote": "Oct 1, 2026", "value": "Oct 1, 2026"}, "regular_hours": {"value": 72, "quote": "Regular 72.00"}, "overtime_hours": {"value": 4, "quote": "Overtime 1.5x"}}"#
        let stub = try checkedStub(raw, source: Self.source, model: model)
        #expect(stub.rateCents == nil)
        #expect(stub.regularMinutes?.value == 4_320)
        #expect(stub.grossCents?.value == 144_300)
        #expect(stub.periodStart?.value == "2026-10-01")
        #expect(stub.periodEnd?.value == "2026-10-14")
    }

    @Test(arguments: [false, true])
    func keepsRateWhenRegularPayIsBelowGross(_ model: Bool) throws {
        let raw = #"{"rate": {"value": 18.50, "quote": "Hourly rate 18.50"}, "regular_hours": {"value": 72, "quote": "Regular 72.00"}, "gross": {"value": 1443, "quote": "Gross pay 1,443.00"}}"#
        let stub = try checkedStub(raw, source: Self.source + "\nHourly rate 18.50", model: model)
        #expect(stub.rateCents?.value == 1_850)
        #expect(stub.regularMinutes?.value == 4_320)
        #expect(stub.grossCents?.value == 144_300)
    }

    @Test(arguments: [false, true])
    func comparesFractionalHoursWithoutRoundingPay(_ model: Bool) throws {
        let equal = #"{"rate": {"value": 0.70, "quote": "Hourly rate 0.70"}, "regular_hours": {"value": 0.10, "quote": "Regular 0.10"}, "gross": {"value": 0.07, "quote": "Gross pay 0.07"}}"#
        let above = #"{"rate": {"value": 1.01, "quote": "Hourly rate 1.01"}, "regular_hours": {"value": 0.25, "quote": "Regular 0.25"}, "gross": {"value": 0.25, "quote": "Gross pay 0.25"}}"#
        #expect(try checkedStub(equal, source: "Hourly rate 0.70\nRegular 0.10\nGross pay 0.07", model: model).rateCents?.value == 70)
        #expect(try checkedStub(above, source: "Hourly rate 1.01\nRegular 0.25\nGross pay 0.25", model: model).rateCents == nil)
    }

    private func checkedStub(_ raw: String, source: String, model: Bool) throws -> CheckedStub {
        let answer = try JSONDecoder().decode(StubAnswer.self, from: Data(raw.utf8))
        if model {
            return StubCheck.checkModelStub(answer, sourceText: source, device: true, readSlashDate: { _, _ in nil })
        }
        return StubCheck.checkStub(answer, sourceText: source, device: true)
    }

    @Test func labelColonAndCaseFoldButOtherWordsDoNot() throws {
        let source = "From 01.10.2026 to 14.10.2026, regular hours: 72, hourly rate: 18.50, gross pay: 1332.00"
        let raw = #"{"regular_hours": {"value": 72, "quote": "Regular hours 72"}, "gross": {"value": 1332, "quote": "Gross pay 1332.00"}, "rate": {"value": 18.5, "quote": "Rate per hour 18.50"}}"#
        let answer = try JSONDecoder().decode(StubAnswer.self, from: Data(raw.utf8))
        let model = StubCheck.checkModelStub(answer, sourceText: source, device: true, readSlashDate: { _, _ in nil })
        #expect(model.regularMinutes?.value == 4_320)
        #expect(model.grossCents?.value == 133_200)
        // "Rate per hour 18.50" rewords the stub: not a fold, so it stays out.
        #expect(model.rateCents == nil)
    }
}
