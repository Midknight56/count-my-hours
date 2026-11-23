import CountMyHoursLogic
import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import CountMyHours

@MainActor
struct HoursEventsTests {
  /// iOS has no schedule photo screen yet, so its two events have no place to fire.
  static let notOnIOS: Set<String> = ["schedule_read", "schedule_confirm"]

  @Test func everyDomainEventHasAPlaceInTheCode() throws {
    let url = AppInfo.sharedURL.appending(path: "tables/events.domain.json")
    let names = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]).keys
    let root = StringsOnlyTests.sourceRoot
    let files = (FileManager.default.enumerator(atPath: root.path)?.allObjects as? [String] ?? []).filter { $0.hasSuffix(".swift") }
    let code = try files.map { try String(contentsOf: root.appending(path: $0), encoding: .utf8) }.joined()
    let missing = names.filter { !Self.notOnIOS.contains($0) && !code.contains("log(\"\($0)\"") }.sorted()
    #expect(missing.isEmpty, "domain events iOS never logs: \(missing)")
  }

  @Test func aWeekOfWorkLogsItsEvents() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    let settings = HoursSettings(rate: 15, currency: "USD", periodKind: .biweekly, periodAnchor: app.today(),
                                 weekStart: 1, overtime: .weekly(thresholdHours: 40, multiplier: 1.5), rounding: .none)
    try #require(app.startHours(settings, names: HoursNames(ownName: "Alex Lee", employerName: "Elm Street Diner",
                                                             nameOnSchedule: "Alex L")))
    let day = app.today()
    let shift = ShiftInput(id: "s1", date: day, start: "\(day)T09:00-05:00", end: "\(day)T17:00-05:00",
                           unpaidBreakMinutes: 30, source: .picker, planned: false, note: "", struck: false)
    let kept = ShiftInput(id: "s2", date: day, start: "\(day)T09:00-05:00", end: "\(day)T17:00-05:00",
                          unpaidBreakMinutes: 30, source: .picker, planned: false, note: "", struck: false)
    try #require(app.addShifts([shift, kept]))
    try #require(app.editShift("s1", patch: ShiftPatch(unpaidBreakMinutes: 45)))
    try #require(app.strikeShift("s1"))
    // Paid 4 hours for the 7.5 hours of the kept shift: short.
    var draft = HoursStubDraft(period: try #require(settings.period(on: day)))
    draft.change(.regularHours, to: "4")
    draft.change(.overtimeHours, to: "0")
    let stub = try #require(app.saveStub(draft))
    #expect(app.hoursReview(stub) != nil, "the stub has a review to write about")
    _ = await app.writeHoursNote(for: stub)

    let ring = app.telemetry.ring
    func params(_ name: String) -> [[String: TelemetryValue]] { ring.filter { $0.name == name }.map(\.params) }
    #expect(params("hours_setup") == [["period_kind": .word("biweekly"), "rule_kind": .word("weekly")]])
    #expect(params("hours_rule_change") == [["kind": .word("weekly")]])
    #expect(params("shift_save") == [["source": .word("picker")]])
    #expect(params("shift_change") == [["action": .word("edit"), "result": .word("success")],
                                       ["action": .word("delete"), "result": .word("success")]])
    #expect(params("stub_check") == [["state": .word("short")]])
    #expect(params("payroll_note_write") == [["source": .word("builtin"), "result": .word("success")]])
  }
}
