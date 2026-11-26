import CountMyHoursLogic
import HybridKit
import PhotosUI
import SwiftUI

/// S06: read my row from a photo of the posted schedule (device only), confirm each day as a planned shift, and mark
/// a past planned shift as worked. With no device model that reads pictures, the shifts are typed instead.
struct HoursScheduleScreen: View {
  @Environment(AppModel.self) private var app
  let back: () -> Void
  let type: () -> Void
  let edit: (String) -> Void
  @State private var name: String?
  @State private var item: PhotosPickerItem?
  @State private var picture: FilePart?
  @State private var rows: [Row] = []
  @State private var droppedDays: [String] = []
  @State private var busy = false
  @State private var problem: String?
  @State private var readSide: SourceChip.Side?
  /// LocalStore is not observed: a save here bumps this, so the planned list draws again.
  @State private var saves = 0

  private struct Row: Identifiable {
    let id = UUID()
    let writtenDay: String
    var draft: HoursShiftDraft
  }

  private var writtenName: Binding<String> {
    Binding(get: { name ?? app.hoursNames.nameOnSchedule }, set: { name = $0 })
  }

  static func titleKey(canReadSchedulePhoto: Bool, hasDemoPicture: Bool) -> String {
    canReadSchedulePhoto || hasDemoPicture ? "s06.title" : "s06.title_typed"
  }

  static func droppedDayMessage(_ day: String) -> String {
    S.t(.scheduleDayLeftOut, ["day": plainAnswer(day)])
  }

  var body: some View {
    let needsModel = app.hoursReadModelCard(for: .schedule, demoPicture: demoPicture != nil)
    HoursPageView(title: Self.titleKey(canReadSchedulePhoto: app.canReadSchedulePhoto,
                                       hasDemoPicture: demoPicture != nil), back: back) {
      if app.canReadSchedulePhoto || demoPicture != nil {
        HoursField(key: "s06.name", value: writtenName)
        if let demoPicture {
          HoursAction(key: "s06.camera") { picture = demoPicture }
        } else {
          PhotosPicker(selection: $item, matching: .images) {
            Text(S.t("s06.camera")).frame(maxWidth: .infinity)
          }
          .buttonStyle(.sandbagSecond)
          .accessibilityIdentifier("s06.camera")
          .onChange(of: item) { _, value in Task { await load(value) } }
        }
        HoursAction(key: busy ? (app.hoursCredentialWaitKey(for: .schedule) ?? "common.reading") : "s06.read", id: "s06.read", primary: true) { read() }
          .disabled(busy || picture == nil || writtenName.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty)
      }
      if needsModel {
        HoursReadModelCard(state: app.gateState, canUseDevice: AppModel.deviceReadsPictures,
                           typedHint: "s06.no_model", onType: type)
      }
      if let problem, !(needsModel && problem == "s06.missed") { ErrorLine(text: S.t(problem)) }
      if let readSide { SourceChip(side: readSide) }
      ForEach(droppedDays.indices, id: \.self) { index in
        Text(Self.droppedDayMessage(droppedDays[index])).font(T.small)
      }
      ForEach(rows) { row in
        CardBox {
          VStack(alignment: .leading, spacing: T.gap) {
            if row.draft.start == nil || row.draft.end == nil {
              Text(S.t("s06.enter_times", ["day": plainAnswer(row.writtenDay)])).font(T.small)
            }
            HoursShiftPickers(prefix: "s04", draft: draftBinding(for: row), suggestedDay: app.today())
            HoursAction(key: "s06.confirm") { confirm(row) }
              .disabled(busy || row.draft.day == nil || row.draft.start == nil || row.draft.end == nil)
          }
        }
      }
      ForEach(plannedShifts(saves), id: \.input.id) { shift in
        CardBox {
          VStack(alignment: .leading, spacing: T.space.cozy) {
            Text(HoursFormat.day(shift.input.date)).font(T.bodyBold)
            HoursValue(key: "s05.start", value: HoursFormat.time(shift.input.start))
            HoursValue(key: "s05.end", value: HoursFormat.time(shift.input.end))
            Text(S.t("s06.planned")).font(T.small).foregroundStyle(T.p.waitingText)
            if String(shift.input.end.prefix(10)) < app.today() {
              HoursAction(key: "s06.worked") {
                if app.editShift(shift.input.id, patch: ShiftPatch(planned: false), action: "worked_as_planned") { saves += 1 }
                else { problem = "err.save" }
              }
            }
            HoursAction(key: "s06.edit") { edit(shift.input.id) }
          }
        }
      }
      HoursAction(key: "s06.type", action: type)
    } footer: {
      EmptyView()
    }
  }

  private var demoPicture: FilePart? {
    #if DEBUG
    HoursDemo.schedulePicture(on: app)
    #else
    nil
    #endif
  }

  private func plannedShifts(_: Int) -> [Shift] {
    app.hoursShifts.filter { $0.input.planned && !$0.input.struck }
  }

  private func draftBinding(for row: Row) -> Binding<HoursShiftDraft> {
    // The picker can still read its binding while the confirmed row leaves the view.
    Binding(get: { rows.first { $0.id == row.id }?.draft ?? row.draft }, set: { draft in
      if let index = rows.firstIndex(where: { $0.id == row.id }) { rows[index].draft = draft }
    })
  }

  private func load(_ item: PhotosPickerItem?) async {
    guard let data = try? await item?.loadTransferable(type: Data.self) else { picture = nil; return }
    let png = data.starts(with: [0x89, 0x50, 0x4E, 0x47])
    picture = FilePart(mimeType: png ? "image/png" : "image/jpeg", data: data)
  }

  private func read() {
    guard let picture, !busy else { return }
    busy = true
    problem = nil
    rows = []
    droppedDays = []
    readSide = nil
    let written = writtenName.wrappedValue
    Task {
      let result = await app.readSchedule(picture, name: written)
      readSide = result?.side
      droppedDays = result?.droppedDays ?? []
      let days = result?.days ?? []
      let today = app.today()
      rows = days.map { day in
        var draft = HoursShiftDraft(date: DayRef.scheduleDate(day.day, today: today), start: day.start, end: day.end)
        draft.planned = true
        return Row(writtenDay: day.day, draft: draft)
      }
      if rows.isEmpty && droppedDays.isEmpty { problem = "s06.missed" }
      busy = false
    }
  }

  private func confirm(_ row: Row) {
    guard let shift = row.draft.input(Dates.newId(), source: .schedule, zone: app.hoursZone),
          app.confirmScheduleShift(shift) else { problem = "s04.bad_shift"; return }
    rows.removeAll { $0.id == row.id }
    problem = nil
    saves += 1
  }
}
