import CountMyHoursLogic
import Foundation
import PDFKit
import Testing
@testable import CountMyHours

@MainActor
struct ShiftStoreTests {
  @Test func saveEditStrikeJournalAndReload() async throws {
    let wire = SyncWire(syncOn: false)
    defer { wire.fixture.cleanUp() }
    let app = wire.app
    let entered = "2026-11-02T18:00:00.000Z"
    let edited = "2026-11-03T18:00:00.000Z"
    let struck = "2026-11-04T18:00:00.000Z"
    let shift = ShiftInput(id: "shift-one", date: "2026-11-02", start: "2026-11-02T09:00-05:00",
                           end: "2026-11-02T17:00-05:00", unpaidBreakMinutes: 30, source: .typed,
                           planned: false, note: "", struck: false)
    try #require(app.addShift(shift, at: entered))
    try #require(app.editShift(shift.id, patch: ShiftPatch(unpaidBreakMinutes: 45), at: edited))
    try #require(app.strikeShift(shift.id, at: struck))
    await app.syncChain?.value

    let journal = try #require(app.syncJournal)
    let changes = try await journal.all()
    let path = "workspaces/\(AppModel.workspaceId)"
    #expect(changes.filter { $0.path == "\(path)/shifts/\(shift.id)" }.count == 3)
    #expect(changes.filter { $0.path.hasPrefix("\(path)/shifts/\(shift.id)/revisions/") }.count == 2, "revisions sit under their shift, as the rules and web")
    #expect(changes.filter { $0.path.hasPrefix("\(path)/revisions/") }.isEmpty)

    let reopened = wire.fixture.makeApp()
    let stored = try #require(reopened.store.get("shifts", shift.id, as: Shift.self))
    #expect(stored.enteredAt == entered)
    #expect(stored.input.unpaidBreakMinutes == 45)
    #expect(stored.input.struck)
    let revisions = reopened.store.all("shifts/\(shift.id)/revisions", as: Revision.self).sorted { $0.at < $1.at }
    #expect(revisions.map(\.target) == [shift.id, shift.id])
    #expect(revisions.map(\.field) == [.unpaidBreakMinutes, .struck])
    #expect(revisions.map(\.at) == [edited, struck])
    #expect(revisions.map(\.old) == [.minutes(30), .flag(false)])
    #expect(revisions.map(\.new) == [.minutes(45), .flag(true)])

    let data = try #require(reopened.hoursData)
    let csv = try #require(reopened.exportHours(.csv))
    #expect(try Data(contentsOf: csv) == Record.buildCSV(reopened.hoursRecord, data: data))
    let pdfURL = try #require(reopened.exportHours(.pdf))
    let pdf = try #require(PDFDocument(url: pdfURL)?.string)
    #expect(pdf.contains(entered))
    #expect(pdf.contains(struck))
  }
}
