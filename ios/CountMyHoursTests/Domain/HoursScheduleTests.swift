import CountMyHoursLogic
import Foundation
import HybridKit
import HybridKitTesting
import Testing
@testable import CountMyHours

@MainActor
struct HoursScheduleTests {
  private func setUp(_ fixture: WorkspaceFixture) throws -> AppModel {
    let app = fixture.makeApp()
    let settings = HoursSettings(rate: 15, currency: "USD", periodKind: .weekly, periodAnchor: app.today(),
                                 weekStart: 1, overtime: .none, rounding: .none)
    try #require(app.startHours(settings, names: HoursNames(ownName: "Alex Lee", employerName: "Elm Street Diner",
                                                             nameOnSchedule: "Alex L")))
    return app
  }

  /// A schedule photo never goes to the cloud, and the iPhone device model takes text only: the read is blocked,
  /// logged as blocked, and makes no model call. The written name is still kept for next time.
  @Test func aSchedulePhotoNeverLeavesThePhone() async throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = try setUp(fixture)
    let backend = try #require(app.ai.backend as? FakeBackend)
    app.setSync(true)
    app.remoteFresh = true
    app.answerEligibility(adult: true, country: app.cloudCountries.first)
    app.setCloudHelp(true)
    #expect(!app.canReadSchedulePhoto)
    let picture = FilePart(mimeType: "image/jpeg", data: Data([0xFF, 0xD8, 0xFF]))
    #expect(await app.readSchedule(picture, name: "A. Lee") == nil)
    #expect(backend.requests.isEmpty)
    #expect(app.hoursNames.nameOnSchedule == "A. Lee")
    #expect(app.telemetry.ring.filter { $0.name == "schedule_read" }.map(\.params)
            == [["source": .word("none"), "rows": .number(0), "result": .word("blocked")]])
  }

  @Test func aConfirmedDayIsAPlannedShiftFromTheSchedule() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = try setUp(fixture)
    var draft = HoursShiftDraft(date: app.today(), start: "09:00", end: "17:00")
    draft.planned = true
    let shift = try #require(draft.input("s-1", source: .schedule, zone: app.hoursZone))
    #expect(app.confirmScheduleShift(shift))
    let saved = try #require(app.hoursShifts.first)
    #expect(saved.input.planned && saved.input.source == .schedule)
    let ring = app.telemetry.ring
    #expect(ring.filter { $0.name == "shift_save" }.map(\.params) == [["source": .word("schedule")]])
    #expect(ring.filter { $0.name == "schedule_confirm" }.map(\.params) == [["rows": .number(1)]])
    #expect(app.editShift("s-1", patch: ShiftPatch(planned: false), action: "worked_as_planned"))
    #expect(app.hoursShifts.first?.input.planned == false, "worked as planned is no longer planned")
  }

  @Test func aScheduleProposalNeedsBothTimesBeforeConfirmingAnOvernightShift() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = try setUp(fixture)
    var draft = HoursShiftDraft(date: app.today(), start: "22:00", end: "")
    draft.planned = true
    #expect(draft.input("night", source: .schedule, zone: app.hoursZone) == nil)

    draft.end = HoursPickerDate.time("06:00")
    let shift = try #require(draft.input("night", source: .schedule, zone: app.hoursZone))
    let nextDay = try DayRef.addDays(app.today(), 1)
    #expect(shift.end.hasPrefix("\(nextDay)T06:00"))
    #expect(app.hoursShifts.isEmpty)
    #expect(app.confirmScheduleShift(shift))
    #expect(app.hoursShifts.first?.input.id == "night")
  }

  @Test func aPastPlannedShiftCanBeMarkedWorked() throws {
    let fixture = WorkspaceFixture()
    defer { fixture.cleanUp() }
    let app = try setUp(fixture)
    let day = try DayRef.addDays(app.today(), -1)
    let input = ShiftInput(id: "p-1", date: day, start: "\(day)T09:00-05:00", end: "\(day)T17:00-05:00",
                           unpaidBreakMinutes: 0, source: .schedule, planned: true, note: "", struck: false)
    #expect(app.addShifts([input], at: "2026-11-01T18:00:00.000Z"))
    #expect(app.editShift("p-1", patch: ShiftPatch(planned: false), action: "worked_as_planned"))
    #expect(app.hoursShifts.first?.input.planned == false)
  }
}
