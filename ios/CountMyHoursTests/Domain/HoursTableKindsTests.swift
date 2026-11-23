import CountMyHoursLogic
import Foundation
import HybridKit
import Testing
@testable import CountMyHours

@MainActor
struct HoursTableKindsTests {
  private func shift(_ id: String) -> ShiftInput {
    ShiftInput(id: id, date: "2026-11-02", start: "2026-11-02T09:00-05:00", end: "2026-11-02T17:00-05:00",
               unpaidBreakMinutes: 30, source: .typed, planned: false, note: "", struck: false)
  }

  @Test func theTableTakesARevisionOnlyUnderItsShiftOrStub() {
    let wire = SyncWire(syncOn: false)
    defer { wire.fixture.cleanUp() }
    let table = wire.app.syncTable
    let base = AppModel.workspacePath
    #expect(table.top == ["cards", "shifts", "stubs"])
    #expect(table.children(of: "shifts") == ["revisions"])
    #expect(table.children(of: "stubs") == ["revisions"])
    guard case let .app(collection, id)? = table.target("\(base)/shifts/s1/revisions/r1") else {
      Issue.record("a shift's revision is an app row")
      return
    }
    #expect(collection == "revisions" && id == "r1")
    #expect(table.target("\(base)/revisions/r1") == nil, "a flat revision is refused, as the rules refuse it")
  }

  @Test func rowsSavedUnderTheOldKindsMoveOnceAndSync() async throws {
    let wire = SyncWire(syncOn: false)
    defer { wire.fixture.cleanUp() }
    let app = wire.app
    try #require(app.addShift(shift("s1"), at: "2026-11-02T18:00:00.000Z"))
    try #require(app.editShift("s1", patch: ShiftPatch(unpaidBreakMinutes: 45), at: "2026-11-03T18:00:00.000Z"))
    let revisions = AppModel.revisionsKind(shift: "s1")
    let revisionKey = try #require(app.store.records.keys.first { $0.hasPrefix(revisions + "/") })
    let revisionId = String(revisionKey.dropFirst(revisions.count + 1))
    // Put the rows back the way the first iOS build kept them.
    let old: [(kind: String, id: String, value: JSONValue)] = [
      ("shift", "s1", try #require(app.store.records["shifts/s1"])),
      ("revision", revisionId, try #require(app.store.records[revisionKey])),
    ]
    try app.store.replace(kinds: ["shifts"], with: old)
    #expect(app.hoursShifts.isEmpty)

    app.moveHoursRowsToTableKinds()
    #expect(app.store.records["shift/s1"] == nil)
    #expect(app.store.records["revision/\(revisionId)"] == nil)
    #expect(app.hoursShifts.map(\.input.id) == ["s1"])
    #expect(app.recordForShift("s1")?.revisions.map(\.id) == [revisionId])
    await app.syncChain?.value
    let paths = try await #require(app.syncJournal).all().map(\.path)
    #expect(paths.contains("\(AppModel.workspacePath)/shifts/s1/revisions/\(revisionId)"))

    app.moveHoursRowsToTableKinds()
    #expect(app.hoursShifts.count == 1, "a second run finds nothing to move")
  }
}
