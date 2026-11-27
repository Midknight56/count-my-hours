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

    @Test(arguments: answers)
    func modelStubKeepsEveryFieldTheDeviceCheckKeeps(_ raw: String) throws {
        let answer = try JSONDecoder().decode(StubAnswer.self, from: Data(raw.utf8))
        let model = StubCheck.checkModelStub(answer, sourceText: Self.source, device: true, readSlashDate: { _, _ in nil })
        let device = StubCheck.checkStub(answer, sourceText: Self.source, device: true)
        #expect(model.regularMinutes?.value == device.regularMinutes?.value)
        #expect(model.overtimeMinutes?.value == device.overtimeMinutes?.value)
        #expect(model.grossCents?.value == device.grossCents?.value)
        #expect(model.periodStart?.value == device.periodStart?.value)
        #expect(model.periodEnd?.value == device.periodEnd?.value)
        // A quote the stub does not hold is never kept.
        #expect(model.rateCents == nil)
    }

    @Test func modelStubKeepsSpacedGrossAndRegular() throws {
        let answer = try JSONDecoder().decode(StubAnswer.self, from: Data(Self.answers[1].utf8))
        let model = StubCheck.checkModelStub(answer, sourceText: Self.source, device: true, readSlashDate: { _, _ in nil })
        #expect(model.regularMinutes?.value == 4_320)
        #expect(model.grossCents?.value == 144_300)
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
