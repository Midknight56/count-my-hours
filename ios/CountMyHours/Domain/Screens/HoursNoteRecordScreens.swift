import CountMyHoursLogic
import HybridKit
import SwiftUI

struct HoursPayrollNoteScreen: View {
  @Environment(AppModel.self) private var app
  let id: String
  let back: () -> Void
  @State private var editing = false
  @State private var typing = false
  @State private var subject = ""
  @State private var bodyText = ""
  @State private var slotValues: [String: String] = [:]
  @State private var writing = false
  @State private var copied = false
  @State private var failed = false
  @State private var readSide: SourceChip.Side?

  var body: some View {
    let saved = app.hoursNote(id)
    let needsModel = app.hoursReadModelCard(for: .note)
    let displayed = saved.map {
      Note(subject: HoursFormat.noteText($0.note.subject), body: HoursFormat.noteText($0.note.body))
    }
    let ready = displayed.map(HoursNote.exportable) == true && !editing
    HoursPageView(title: "s10.title", back: back) {
      if !editing || readSide != nil {
        FlowLayout(spacing: T.gap) {
          if !editing {
            let waitKey = writing ? app.hoursCredentialWaitKey(for: .note) : nil
            HoursAction(key: waitKey ?? "s10.write", id: "s10.write", icon: T.icon.write, action: write)
              .fixedSize(horizontal: waitKey == nil, vertical: false)
              .disabled(writing)
          }
          if let readSide { SourceChip(side: readSide) }
        }
      }
      if needsModel && !editing {
        HoursReadModelCard(state: app.gateState, canUseDevice: true) {
          if !writing {
            subject = displayed.map { plainAnswer($0.subject) } ?? ""
            bodyText = displayed.map { plainAnswer($0.body) } ?? ""
            failed = false
            typing = true
            editing = true
          }
        }
      }
      if editing {
        let missing = typing ? [] : displayed.map(HoursNote.missingSlots(in:)) ?? []
        if missing.isEmpty {
          HoursField(key: "s10.subject", value: $subject)
          HoursField(key: "s10.body", value: $bodyText, multiline: true)
        } else {
          ForEach(missing, id: \.self) { slot in
            HoursField(key: HoursPlatformWord.slotKey(slot), value: Binding(
              get: { slotValues[slot, default: ""] }, set: { slotValues[slot] = $0 }),
              hint: S.t("s08.blank"), label: slotLabel(slot))
          }
        }
        HoursAction(key: "common.save", primary: true) {
          let note: Note
          if missing.isEmpty {
            // Keep the original wording in fields the user did not edit.
            note = Note(
              subject: displayed.map { subject == plainAnswer($0.subject) ? $0.subject : subject } ?? subject,
              body: displayed.map { bodyText == plainAnswer($0.body) ? $0.body : bodyText } ?? bodyText
            )
          } else if let displayed {
            note = HoursNote.fill(displayed, values: slotValues)
          } else {
            return
          }
          save(note, sentAt: saved?.sentAt)
        }
        .disabled(typing && !HoursNote.exportable(Note(subject: subject, body: bodyText)))
        HoursAction(key: "common.cancel") { editing = false; typing = false }
      } else if let saved, let displayed {
        box("s10.subject") { preview(displayed.subject).font(T.body) }
        box("s10.body") { preview(displayed.body).font(T.body).accessibilityIdentifier("s10.rendered_body") }
        if saved.sentAt != nil { Text(S.t("s10.sent")).font(T.smallBold) }
        if !ready { ErrorLine(text: S.t("s10.unfilled")) }
        HoursButtonPair {
          HoursAction(key: "s10.edit", icon: T.icon.edit) {
            subject = plainAnswer(displayed.subject)
            bodyText = plainAnswer(displayed.body)
            slotValues = [:]
            editing = true
            app.log("payroll_note_action", ["action": .word("edit"), "result": .word("success")])
          }
          HoursAction(key: "s10.mark_sent", icon: T.icon.check) {
            let sent = save(displayed, sentAt: Dates.stamp())
            app.log("payroll_note_action", ["action": .word("mark_sent"), "result": .word(sent ? "success" : "failed")])
          }
          .disabled(!ready || saved.sentAt != nil)
        }
      }
      if failed { ErrorLine(text: S.t("err.save")) }
    } footer: {
      if !editing, let displayed {
        HoursAction(key: copied ? "s10.copied" : "s10.copy", id: "s10.copy", icon: T.icon.copy) {
          UIPasteboard.general.string = displayed.subject + "\n\n" + displayed.body
          copied = true
          app.log("payroll_note_action", ["action": .word("copy"), "result": .word("success")])
        }
        .disabled(!ready)
        ShareLink(item: displayed.body, subject: Text(displayed.subject)) {
          HStack(spacing: T.pad) { SymbolIcon(T.icon.share); Text(S.t("s10.share")) }.accessibilityElement(children: .combine)
        }
        .buttonStyle(.sandbag).accessibilityIdentifier("s10.share").disabled(!ready)
        .simultaneousGesture(TapGesture().onEnded {
          app.log("payroll_note_action", ["action": .word("share"), "result": .word("success")])
        })
      }
    }
  }

  /// A labelled box as the board draws Subject and Note: the label over a field shaped box.
  private func box(_ key: String, @ViewBuilder _ content: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: T.space.tight) {
      Text(S.t(key)).font(T.smallBold).foregroundStyle(T.p.secondText)
      content()
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, T.gap).padding(.vertical, T.pad)
        .frame(minHeight: T.size.field)
        .background(T.p.surface, in: RoundedRectangle(cornerRadius: T.radius.field))
        .overlay(RoundedRectangle(cornerRadius: T.radius.field).strokeBorder(T.p.line, lineWidth: T.stroke.edge))
    }
    .accessibilityElement(children: .contain)
  }

  private func preview(_ content: String) -> Text {
    HoursNote.parts(of: plainAnswer(content)).reduce(Text(verbatim: "")) { text, part in
      switch part {
      case let .text(value): return Text("\(text)\(Text(verbatim: value))")
      case let .blank(slot):
        let blank = Text(verbatim: slotLabel(slot)).foregroundColor(T.p.secondText).underline()
        return Text("\(text)\(blank)")
      }
    }
  }

  private func slotLabel(_ slot: String) -> String {
    HoursPlatformWord(rawValue: HoursPlatformWord.slotKey(slot)).map { S.t($0) } ?? S.t("s08.blank")
  }

  private func write() {
    guard let stub = app.hoursStubs.first(where: { $0.id == id }), let scope = app.activeHoursScope?.id else { return }
    writing = true
    Task {
      if let result = await app.writeHoursNote(for: stub), scope == app.activeHoursScope?.id {
        failed = !app.saveHoursNote(result.note)
        if !failed { readSide = result.side }
      } else {
        failed = true
      }
      copied = false
      writing = false
    }
  }

  @discardableResult
  private func save(_ note: Note, sentAt: String?) -> Bool {
    failed = !app.saveHoursNote(HoursNote(id: id, note: note, sentAt: sentAt))
    if !failed { editing = false; typing = false }
    copied = false
    return !failed
  }
}

struct HoursRecordScreen: View {
  @Environment(AppModel.self) private var app
  let open: (String) -> Void
  @State private var file: URL?
  @State private var failed = false

  var body: some View {
    let blocked = app.hoursExportBlocked
    HoursPageView(title: "s11.title") {
      if app.hoursShifts.isEmpty {
        Text(S.t("s11.empty")).font(T.small)
      }
      if blocked { ErrorLine(text: S.t("s10.unfilled")) }
      HoursButtonPair {
        HoursAction(key: "s11.pdf", primary: true) { export(.pdf) }.disabled(blocked)
        HoursAction(key: "s11.csv") { export(.csv) }.disabled(blocked)
      }
      if failed { ErrorLine(text: S.t("export.failed")) }
      if let file, !blocked {
        ShareLink(item: file) { Text(S.t("s11.save_copy")) }
          .buttonStyle(.sandbagSecond).accessibilityIdentifier("s11.export_ready")
      }
      ForEach(app.hoursShifts.reversed(), id: \.input.id) { shift in
        VStack(alignment: .leading, spacing: T.space.tight) {
          HoursShiftRow(shift: shift) { open(shift.input.id) }
          HoursValue(key: "s11.col_entered", value: HoursFormat.stamp(shift.enteredAt))
        }
      }
    }
  }

  private func export(_ format: HoursExport) {
    file = app.exportHours(format)
    failed = file == nil
  }
}
