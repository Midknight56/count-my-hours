import CountMyHoursLogic
import Testing
@testable import CountMyHours

@MainActor
struct NoteSlotsTests {
  @Test func aModelDigitFallsBackToTheTemplate() throws {
    let model = Note(subject: "A question 2 for {{PERIOD}}",
                     body: "{{NAME}} {{EMPLOYER}} {{HOURS_LOGGED}} {{HOURS_PAID}} {{GAP_HOURS}} {{GAP_MONEY}}")
    let template = try HoursNote.template(model: model, shared: AppInfo.sharedURL)
    #expect(template.subject == S.t("s10.builtin_subject"))
    #expect(template.body == S.t("s10.builtin_body"))
  }

  @Test func anUnfilledSlotBlocksExport() throws {
    let rig = Rig()
    defer { rig.fixture.cleanUp() }
    let incomplete = Note(subject: "Hours", body: "Please check {{PERIOD}}.")
    #expect(!HoursNote.exportable(incomplete))
    try #require(rig.app.saveHoursNote(HoursNote(id: "example", note: incomplete, sentAt: nil)))
    #expect(rig.app.exportHours(.csv) == nil)
    #expect(rig.app.exportHours(.pdf) == nil)

    let complete = Note(subject: "Hours", body: "Please check my Monday hours.")
    #expect(HoursNote.exportable(complete))
    try #require(rig.app.saveHoursNote(HoursNote(id: "example", note: complete, sentAt: nil)))
    #expect(rig.app.exportHours(.csv) != nil)
    #expect(rig.app.exportHours(.pdf) != nil)
  }
}
