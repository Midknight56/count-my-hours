import CountMyHoursLogic
import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import CountMyHours

@MainActor
struct HoursShiftRulesTests {
  /// The proof line from the brief: read at once by the shared rules, break from the line, and no model call.
  @Test func aCommonLineIsReadByRulesWithNoModelCall() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    let backend = try #require(app.ai.backend as? FakeBackend)
    let settings = HoursSettings(rate: 15, currency: "USD", periodKind: .weekly, periodAnchor: app.today(),
                                 weekStart: 1, overtime: .none, rounding: .none)
    try #require(app.startHours(settings, names: HoursNames(ownName: "Alex Lee", employerName: "Elm Street Diner",
                                                             nameOnSchedule: "Alex L")))
    guard case let .ruled(shifts) = await app.readShiftLine("Worked 9 to 5:30, 30 min unpaid lunch") else {
      Issue.record("the rules should read a common line")
      return
    }
    #expect(shifts.count == 1)
    #expect(shifts.first?.date == app.today())
    #expect(shifts.first?.unpaidBreakMinutes == 30)
    #expect(backend.requests.isEmpty, "a rules read makes no model call, so the Ledger counts no answer")
    #expect(app.telemetry.ring.filter { $0.name == "shift_read" }.map(\.params)
            == [["source": .word("rules"), "rows": .number(1), "result": .word("success")]])
  }

  /// A line the rules cannot be sure of still goes to the device model.
  @Test func aLineTheRulesDeclineGoesToTheModel() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = fixture.makeApp()
    let backend = try #require(app.ai.backend as? FakeBackend)
    let settings = HoursSettings(rate: 15, currency: "USD", periodKind: .weekly, periodAnchor: app.today(),
                                 weekStart: 1, overtime: .none, rounding: .none)
    try #require(app.startHours(settings, names: HoursNames(ownName: "Alex Lee", employerName: "Elm Street Diner",
                                                             nameOnSchedule: "Alex L")))
    let line = "Opened the cafe at 9 and closed up around 5:30"
    #expect(ShiftRules.readShiftByRules(line, today: app.today(), zone: app.hoursZone) == nil)
    backend.push(.fail(.deviceBusy))
    _ = await app.readShiftLine(line)
    #expect(backend.requests.count == 1)
    #expect(backend.requests.first?.route.startsOnDevice == true)
  }

  @Test func theShiftReadHasATwentySecondDeviceLimit() {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    #expect(fixture.makeApp().hoursSpec(.shift).deviceTimeout == .seconds(20))
  }
}
