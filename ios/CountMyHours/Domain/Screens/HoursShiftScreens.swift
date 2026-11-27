import CountMyHoursLogic
import SwiftUI

struct HoursShiftDraft {
  var day: Date?
  var start: Date?
  var end: Date?
  var breakMinutes: Int
  var planned = false

  init(date: String?, start: String = "09:00", end: String = "17:00", breakMinutes: Int = 0) {
    day = date.map(HoursPickerDate.date)
    self.start = start.isEmpty ? nil : HoursPickerDate.time(Self.clock(start))
    self.end = end.isEmpty ? nil : HoursPickerDate.time(Self.clock(end))
    self.breakMinutes = breakMinutes
  }

  static func clock(_ stamp: String) -> String {
    stamp.count == 5 ? stamp : String(stamp.dropFirst(11).prefix(5))
  }

  func input(_ id: String, source: ShiftSource, zone: String, note: String = "") -> ShiftInput? {
    guard let day, let start, let end else { return nil }
    let date = HoursPickerDate.day(day)
    let starts = HoursPickerDate.clock(start)
    let ends = HoursPickerDate.clock(end)
    guard starts != ends,
          let endDay = ends < starts ? try? DayRef.addDays(date, 1) : date,
          let startStamp = try? Time.localStamp(date, time: starts, zone: zone),
          let endStamp = try? Time.localStamp(endDay, time: ends, zone: zone) else { return nil }
    return ShiftInput(id: id, date: date, start: startStamp, end: endStamp, unpaidBreakMinutes: breakMinutes,
                      source: source, planned: planned, note: note, struck: false)
  }
}

struct HoursShiftPickers: View {
  let prefix: String
  @Binding var draft: HoursShiftDraft
  var suggestedDay: String? = nil
  @State private var pickingDate = false
  @State private var dateToPick = Date()
  @State private var pickingTime: ClockField?
  @State private var timeToPick = Date()

  private enum ClockField: String, Identifiable {
    case start, end
    var id: Self { self }
  }

  var body: some View {
    HairRows {
      row(T.icon.date) {
        if let selection = Binding($draft.day) {
          HoursDatePicker(label: S.t(prefix + ".date"), selection: selection, components: .date)
            .accessibilityIdentifier(prefix + ".date")
        } else {
          HoursLabeledRow(label: S.t(prefix + ".date")) {
            Button(S.t("common.real_date")) {
              dateToPick = suggestedDay.map(HoursPickerDate.date) ?? .now
              pickingDate = true
            }
            .buttonStyle(.bordered)
          }
        }
      }
      clockRow(.start, selection: $draft.start)
      clockRow(.end, selection: $draft.end)
      Stepper(value: $draft.breakMinutes, in: 0...960) {
        HoursValue(key: prefix + ".break", value: String(draft.breakMinutes))
      }
      .accessibilityIdentifier(prefix + ".break")
      Toggle(S.t("s06.planned"), isOn: $draft.planned)
    }
    .font(T.smallBold)
    .sheet(item: $pickingTime) { field in
      VStack(spacing: T.gap) {
        HoursDatePicker(label: S.t(prefix + "." + field.rawValue), selection: $timeToPick, components: .hourAndMinute)
        HoursAction(key: "common.done", primary: true) {
          switch field {
          case .start: draft.start = timeToPick
          case .end: draft.end = timeToPick
          }
          pickingTime = nil
        }
      }
      .padding(T.gap)
      .presentationDetents([.medium])
    }
    .sheet(isPresented: $pickingDate) {
      VStack(spacing: T.gap) {
        DatePicker(S.t(prefix + ".date"), selection: $dateToPick, displayedComponents: .date)
          .datePickerStyle(.graphical)
        HoursAction(key: "common.done", primary: true) {
          draft.day = dateToPick
          pickingDate = false
        }
      }
      .padding(T.edge)
    }
  }

  private func clockRow(_ field: ClockField, selection: Binding<Date?>) -> some View {
    let key = prefix + "." + field.rawValue
    return row(T.icon.time) {
      if let value = Binding(selection) {
        HoursDatePicker(label: S.t(key), selection: value, components: .hourAndMinute)
          .accessibilityIdentifier(key)
      } else {
        HoursLabeledRow(label: S.t(key)) {
          Button(S.t(key)) {
            timeToPick = HoursPickerDate.time(field == .start ? "09:00" : "17:00")
            pickingTime = field
          }
          .buttonStyle(.bordered)
          .accessibilityIdentifier(key)
        }
      }
    }
  }

  /// A picker row with the board's icon at the right edge.
  private func row(_ icon: String, @ViewBuilder _ picker: () -> some View) -> some View {
    HStack(spacing: T.pad) {
      picker()
      SymbolIcon(icon).accessibilityHidden(true)
    }
  }
}

struct HoursAddShiftScreen: View {
  @Environment(AppModel.self) private var app
  let back: () -> Void
  let saved: (String) -> Void
  @State private var line = ""
  @State private var drafts: [HoursShiftDraft] = []
  @State private var source = ShiftSource.picker
  @State private var busy = false
  @State private var problem: String?
  @State private var preview: CloudLine?
  @State private var ruled = false
  @State private var readSide: SourceChip.Side?
  @FocusState private var writing: Bool

  private var modelReady: Bool { app.gateState == .ready }

  var body: some View {
    let needsModel = app.hoursReadModelCard(for: .shift, line: line)
    HoursPageView(title: "s04.title", back: back) {
      // The line field shows with or without the device model: the rules read needs none (as web and Android).
      HoursField(key: "s04.line", value: $line, hint: S.t("s04.example"), multiline: true)
        .focused($writing)
        .onChange(of: line) { _, value in
          if value.count > app.shiftLineLimit { line = String(value.prefix(app.shiftLineLimit)) }
          preview = nil
          if source == .typed {
            drafts = []
            ruled = false
            readSide = nil
          }
        }
      HoursButtonPair {
        let key = busy ? (app.hoursCredentialWaitKey(for: .shift) ?? "common.reading") : "s04.read"
        HoursAction(key: key, id: "s04.read", primary: drafts.isEmpty) { read() }
          .disabled(busy || line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        if drafts.isEmpty || source == .typed {
          HoursAction(key: "s04.manual") {
            problem = nil
            startManual()
          }.disabled(busy)
        }
      }
      if needsModel {
        HoursReadModelCard(state: app.gateState, canUseDevice: true) {
          if !busy {
            writing = false
            problem = nil
            startManual()
          }
        }
      }
      if let problem, !(needsModel && problem == "s04.could_not_read") {
        ErrorLine(text: S.t(problem))
      }
      if let preview {
        CardBox {
          VStack(alignment: .leading, spacing: T.gap) {
            Text(S.t("s04.cloud_preview")).font(T.bodyBold)
            Text(preview.line).font(T.body)
            Text(S.t("up.free_line")).font(T.small).foregroundStyle(T.p.secondText)
            HoursAction(key: "s04.send", primary: true) {
              self.preview = nil
              busy = true
              let input = line
              Task {
                let result = await app.sendShiftLine(preview)
                if line == input { apply(result) }
                busy = false
              }
            }.disabled(busy)
            HoursAction(key: "s04.cancel") { self.preview = nil; startManual() }
          }
        }
      }
      ForEach(drafts.indices, id: \.self) { index in
        PunchCard {
          if ruled && index == 0 {
            ChipView(text: S.t("s04.source_rules"), kind: .plain, icon: T.icon.readByRules)
              .accessibilityIdentifier("s04.source_rules")
          } else if let readSide, index == 0 {
            SourceChip(side: readSide)
          }
          HoursShiftPickers(prefix: "s04", draft: $drafts[index])
        }
      }
    } footer: {
      if !drafts.isEmpty {
        HoursAction(key: "s04.save", primary: true, action: save).disabled(busy)
      }
    }
    .task {
      if !modelReady { startManual() }
      #if DEBUG
      if HoursDemo.screen == "S04-proposal" { line = S.t("s04.example"); read() }
      if HoursDemo.screen == "S04-refused" { line = "Worked a shift"; read() }
      if HoursDemo.screen == "S04-no-model" { line = S.t("s04.example") }
      #endif
    }
  }

  private func read() {
    writing = false
    busy = true
    problem = nil
    ruled = false
    readSide = nil
    let input = line
    Task {
      let result = await app.readShiftLine(input)
      if line == input { apply(result) }
      busy = false
    }
  }

  private func apply(_ result: ShiftReading) {
    ruled = false
    readSide = nil
    switch result {
    case .manual:
      // A read that failed, stalled or could not go up never leaves the screen silent.
      startManual()
      problem = "s04.could_not_read"
    case .noTimes:
      // As web and Android: every failed read says the same plain words.
      startManual()
      problem = "s04.could_not_read"
    case .refused:
      startManual()
      problem = "s04.could_not_read"
    case let .preview(value):
      preview = value
    case let .ruled(values):
      ruled = true
      fill(values)
    case let .proposals(values, side):
      readSide = side
      fill(values)
    }
  }

  private func fill(_ values: [ProposedShift]) {
    source = .typed
    drafts = values.map { HoursShiftDraft(date: $0.date, start: $0.start, end: $0.end, breakMinutes: $0.unpaidBreakMinutes) }
  }

  private func startManual() {
    writing = false
    ruled = false
    readSide = nil
    if source == .typed || drafts.isEmpty { drafts = [HoursShiftDraft(date: app.today())] }
    source = .picker
  }

  private func save() {
    let inputs = drafts.compactMap { $0.input(Dates.newId(), source: source, zone: app.hoursZone) }
    guard inputs.count == drafts.count, let day = inputs.map(\.date).max(), app.addShifts(inputs) else {
      problem = "s04.bad_shift"
      return
    }
    saved(day)
  }
}

struct HoursShiftScreen: View {
  @Environment(AppModel.self) private var app
  let id: String
  let back: () -> Void
  @State private var draft: HoursShiftDraft?
  @State private var editNote = ""
  @State private var confirm = false
  @State private var problem: String?

  var body: some View {
    HoursPageView(title: "s05.title", back: back) {
      if let record = app.recordForShift(id) {
        let shift = record.shift.input
        Text(S.t(shift.struck ? "s05.deleted" : shift.planned ? "s06.planned" : record.revisions.isEmpty ? "s05.logged" : "s05.edited"))
          .font(T.bodyBold)
        if draft != nil {
          HoursShiftPickers(prefix: "s05", draft: Binding(
            get: { draft ?? HoursShiftDraft(date: shift.date) }, set: { draft = $0 }))
          HoursField(key: "s05.note", value: $editNote, multiline: true)
          HoursAction(key: "s05.save", primary: true) { save(shift) }
        } else {
          VStack(spacing: T.space.cozy) {
            HoursValue(key: "s05.date", value: HoursFormat.day(shift.date))
            HoursValue(key: "s05.start", value: HoursFormat.time(shift.start))
            HoursValue(key: "s05.end", value: HoursFormat.time(shift.end))
            HoursValue(key: "s05.break", value: String(shift.unpaidBreakMinutes))
            if !shift.note.isEmpty { HoursValue(key: "s05.note", value: shift.note) }
            HoursValue(key: "s05.entered", value: HoursFormat.stamp(record.shift.enteredAt))
          }
          .strikethrough(shift.struck)
          if !shift.struck {
            HStack {
              HoursAction(key: "s05.edit", primary: true) {
                draft = HoursShiftDraft(date: shift.date, start: shift.start, end: shift.end, breakMinutes: shift.unpaidBreakMinutes)
                draft?.planned = shift.planned
                editNote = shift.note
              }
              HoursAction(key: "s05.delete") { confirm = true }
            }
            if shift.planned && shift.date <= app.today() {
              HoursAction(key: "s06.worked") {
                if app.editShift(id, patch: ShiftPatch(planned: false), action: "worked_as_planned") { draft = nil }
                else { problem = "err.save" }
              }
            }
          }
        }
        if let problem { ErrorLine(text: S.t(problem)) }
        Text(S.t("s05.history")).font(T.bodyBold)
        if record.revisions.isEmpty { Text(S.t("s05.no_history")).font(T.small) }
        ForEach(record.revisions, id: \.id) { revision in
          CardBox {
            VStack(alignment: .leading, spacing: T.space.cozy) {
              Text(revision.hoursTitle).font(T.bodyBold)
              HoursValue(key: "s11.col_old", value: shownValue(revision.old, for: revision.field))
              HoursValue(key: "s11.col_new", value: shownValue(revision.new, for: revision.field))
              HoursValue(key: "s11.col_changed", value: HoursFormat.stamp(revision.at))
            }
          }
        }
      }
    }
    .alert(S.t("s05.delete_prompt"), isPresented: $confirm) {
      Button(S.t("s05.keep"), role: .cancel) {}
      Button(S.t("s05.delete"), role: .destructive) {
        if !app.strikeShift(id) { problem = "err.save" }
      }
    }
  }

  private func shownValue(_ value: RevisionValue, for field: RevisionField) -> String {
    guard case let .text(text) = value else { return value.hoursDescription }
    switch field {
    case .date: return HoursFormat.day(text)
    case .start, .end: return HoursFormat.stamp(text)
    default: return value.hoursDescription
    }
  }

  private func save(_ shift: ShiftInput) {
    guard let input = draft?.input(id, source: shift.source, zone: app.hoursZone, note: editNote),
          app.editShift(id, patch: ShiftPatch(date: input.date, start: input.start, end: input.end,
                                            unpaidBreakMinutes: input.unpaidBreakMinutes, planned: input.planned, note: input.note)) else {
      problem = "s04.bad_shift"
      return
    }
    problem = nil
    draft = nil
  }
}
