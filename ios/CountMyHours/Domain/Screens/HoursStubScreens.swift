import CountMyHoursLogic
import SwiftUI

struct HoursStubsScreen: View {
  @Environment(AppModel.self) private var app
  let check: (Period?) -> Void
  let open: (String) -> Void

  var body: some View {
    let settings = app.hoursSettings
    let current = settings?.period(on: app.today())
    let periods = ([current].compactMap { $0 } + app.hoursShifts.compactMap { settings?.period(on: $0.input.date) })
      .reduce(into: [String: Period]()) { $0[$1.start] = $1 }
    let stubs = app.hoursStubs
    let openPeriods = periods.values.filter { period in !stubs.contains { $0.period == period } }
      .sorted { $0.start > $1.start }
    HoursPageView(title: "s07.title") {
      HoursAction(key: "s07.add", primary: true) { check(current) }.disabled(settings == nil)
      if openPeriods.isEmpty && stubs.isEmpty { Text(S.t("s07.empty")).font(T.small) }
      ForEach(openPeriods, id: \.start) { period in
        row(period: period, state: "s07.open", tint: Self.statusTint("s07.open")) { check(period) }
      }
      ForEach(stubs) { stub in
        let state = app.hoursReview(stub)?.gap.state ?? stub.verdict.state
        let key = state == .match ? "s07.match" : state == .cannotTell ? "s07.open" : "s07.gap"
        row(period: stub.period, state: key, tint: Self.statusTint(key)) { open(stub.id) }
      }
    }
  }

  /// A status word's colour: text roles, so it reads on the card (a chip's fill as text was 1.1 to 1 in dark).
  static func statusTint(_ key: String) -> Color {
    switch key {
    case "s07.match": T.p.ok
    case "s07.open": T.p.waitingText
    default: T.p.error
    }
  }

  private func row(period: Period?, state: String, tint: Color, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      CardBox {
        HStack {
          VStack(alignment: .leading, spacing: T.space.tight) {
            Text(S.t("s07.period")).font(T.small)
            Text(period.map(HoursFormat.period) ?? S.t("s08.blank")).font(T.moneySmall)
          }
          Spacer()
          Text(S.t(state)).font(T.smallBold).foregroundStyle(tint)
          SymbolIcon(T.icon.chevronRight)
        }
      }
      .foregroundStyle(T.p.text)
    }
    .buttonStyle(.plain)
  }
}

struct HoursStubCheckScreen: View {
  @Environment(AppModel.self) private var app
  let back: () -> Void
  let checked: (String) -> Void
  @State private var draft: HoursStubDraft
  @State private var pasting = false
  @State private var pasted = ""
  @State private var busy = false
  @State private var fallback = false
  @State private var problem: String?
  @State private var readSide: SourceChip.Side?
  @FocusState private var pasteFocus: Bool

  init(draft: HoursStubDraft, back: @escaping () -> Void, checked: @escaping (String) -> Void) {
    _draft = State(initialValue: draft)
    self.back = back
    self.checked = checked
  }

  static func missingFieldPrompt(_ field: HoursStubField, in draft: HoursStubDraft) -> String? {
    guard draft.side == .device, draft.values[field]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
    else { return nil }
    return S.t(.stubEnterField, ["field": S.t(field.titleKey).localizedLowercase])
  }

  var body: some View {
    let needsModel = app.hoursReadModelCard(for: .stub)
    HoursPageView(title: "s08.title", back: back) {
      if app.gateState == .ready {
        HStack {
          HoursAction(key: "s08.paste") {
            pasting = true
            problem = nil
          }
          HoursAction(key: "s08.type") {
            pasting = false
            pasteFocus = false
            problem = nil
          }
        }
      }
      if fallback && !needsModel {
        Text(S.t("s08.no_model")).font(T.small)
      }
      if pasting {
        HoursField(key: "s08.paste_label", value: $pasted, multiline: true).focused($pasteFocus)
        HoursAction(key: busy ? (app.hoursCredentialWaitKey(for: .stub) ?? "common.reading") : "common.next", id: "s08.read", primary: true, action: read)
          .disabled(busy || pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
      if needsModel {
        HoursReadModelCard(state: app.gateState, canUseDevice: true, typedHint: "s08.no_model") {
          if !busy {
            pasting = false
            pasteFocus = false
            problem = nil
          }
        }
      }
      if let problem { ErrorLine(text: S.t(problem)) }
      if !pasting, draft.side == .device { Text(S.t("s08.review")).font(T.body) }
      if let readSide { SourceChip(side: readSide) }
      if !pasting {
        ForEach(HoursStubField.allCases) { field in
          let value = Binding(get: { draft.values[field] ?? "" }, set: { draft.change(field, to: $0) })
          HoursField(key: field.titleKey, value: value, hint: S.t("s08.blank"),
                     keyboard: field.isDate ? .numbersAndPunctuation : .decimalPad)
          if let prompt = Self.missingFieldPrompt(field, in: draft) {
            Text(prompt).font(T.small)
          }
          if let quote = draft.quotes[field] {
            VStack(alignment: .leading, spacing: T.space.hair) {
              Text(S.t("s08.quote")).font(T.smallBold)
              Text(quote).font(T.small).foregroundStyle(T.p.secondText)
            }
          }
        }
      }
    } footer: {
      if !pasting {
        HoursAction(key: "s08.check", primary: true) {
          if let stub = app.saveStub(draft) { checked(stub.id) }
          else { problem = "err.save" }
        }
      }
    }
    .task {
      #if DEBUG
      if HoursDemo.screen == "S08-blank", let result = await app.readStub("Regular 32 hours") {
        draft = HoursStubDraft(result.stub)
        readSide = result.side
      }
      #endif
    }
  }

  private func read() {
    pasteFocus = false
    busy = true
    let source = pasted
    Task {
      if let result = await app.readStub(source) {
        let editingID = draft.editingID
        draft = HoursStubDraft(result.stub)
        readSide = result.side
        draft.editingID = editingID
        fallback = false
      } else {
        fallback = true
      }
      pasting = false
      busy = false
    }
  }
}

struct HoursVerdictScreen: View {
  @Environment(AppModel.self) private var app
  let id: String
  let back: () -> Void
  let write: () -> Void
  let reviewStub: () -> Void

  var body: some View {
    let stub = app.hoursStubs.first(where: { $0.id == id })
    let review = stub.flatMap { app.hoursReview($0) }
    HoursPageView(title: "s09.title", back: back) {
      if let stub, let review, let currency = app.hoursSettings?.currency {
        let gap = review.gap
        Text(HoursFormat.period(review.period)).font(T.moneySmall).foregroundStyle(T.p.secondText)
        PunchCard { VerdictLines(gap: gap) }
        if gap.state == .cannotTell {
          Text(S.t("s09.missing")).font(T.small)
          HoursAction(key: "s08.type", action: reviewStub)
        }
        Text(S.t("s09.weeks")).font(T.bodyBold).accessibilityAddTraits(.isHeader)
        ListCard {
          ForEach(review.totals.weeks, id: \.start) { week in
            VStack(alignment: .leading, spacing: T.space.tight) {
              Text(HoursFormat.week(week.start)).font(T.smallBold)
              ViewThatFits(in: .horizontal) {
                HStack(spacing: T.gap) { weekPairs(week) }
                VStack(alignment: .leading, spacing: T.space.tight) { weekPairs(week) }
              }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, T.gap).padding(.vertical, T.pad)
          }
        }
        ListCard {
          Group {
            HoursValue(key: "s09.regular", value: HoursFormat.hours(review.totals.regularMinutes), large: true)
            HoursValue(key: "s09.overtime", value: HoursFormat.hours(review.totals.overtimeMinutes),
                       id: "s09.overtime-value", large: true)
            HoursValue(key: "s09.expected", value: HoursFormat.money(gap.expectedGrossCents, currency: currency), large: true)
            if let gross = stub.gross, let cents = Int(exactly: (gross * 100).rounded()) {
              HoursValue(key: "s09.gross", value: HoursFormat.money(cents, currency: currency), large: true)
            }
          }
          .padding(.horizontal, T.gap)
          .frame(minHeight: T.size.cardRow - T.pad)
        }
        if let roundingLine = review.roundingLine {
          Text(roundingLine).font(T.small).foregroundStyle(T.p.secondText)
        }
      }
    } footer: {
      if let gap = review?.gap, gap.state == .short || gap.state == .over {
        HoursAction(key: "s09.note", primary: true, icon: T.icon.write, action: write)
      }
    }
  }

  /// "Logged hours 17.5  Overtime hours 0": each label small with its number in the mono face.
  @ViewBuilder private func weekPairs(_ week: WorkWeek) -> some View {
    pair("s09.logged", HoursFormat.hours(week.loggedMinutes))
    pair("s09.overtime", HoursFormat.hours(week.overtimeMinutes))
  }

  private func pair(_ key: String, _ value: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: T.space.snug) {
      Text(S.t(key)).font(T.small).foregroundStyle(T.p.secondText)
      Text(value).font(T.money(17, .semibold))
    }
    .accessibilityElement(children: .combine)
  }
}

/// The verdict on the card. A gap line ("Paid 32 h. You logged 35.5 h. $52.50 short.") shows as its three sentences:
/// paid and logged each over a bar of its length, and the money in a dashed box with the error mark. The words stay
/// one string; any other line shows whole.
private struct VerdictLines: View {
  let gap: GapVerdict

  var body: some View {
    let sentences = Self.sentences(gap.line)
    if (gap.state == .short || gap.state == .over), sentences.count == 3, let paid = gap.paidMinutes {
      let most = Double(max(paid, gap.loggedMinutes, 1))
      VStack(alignment: .leading, spacing: T.space.cozy) {
        Text(sentences[0]).font(T.bodyBold)
        PunchBar(fraction: Double(paid) / most)
        Text(sentences[1]).font(T.bodyBold).padding(.top, T.space.tight)
        PunchBar(fraction: Double(gap.loggedMinutes) / most)
        HStack(spacing: T.pad) {
          SymbolIcon(T.icon.short)
          Text(sentences[2]).font(T.money(24, .bold, relativeTo: .title2))
        }
        .foregroundStyle(T.punchGapText)
        .padding(.horizontal, T.gap).padding(.vertical, T.pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: T.radius.field)
          .strokeBorder(T.punchGapText, style: StrokeStyle(lineWidth: T.stroke.edge, dash: T.stroke.dash)))
        .padding(.top, T.space.tight)
      }
      // A screen reader reads the line whole, as one sentence group, not three pieces and two bars.
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(gap.line)
      .accessibilityAddTraits(.isStaticText)
      .accessibilityIdentifier("s09.line")
    } else {
      Text(gap.line).font(T.title).accessibilityIdentifier("s09.line")
    }
  }

  /// "A. B. C." as ["A.", "B.", "C."]: a sentence ends at a full stop before a space or the end.
  static func sentences(_ line: String) -> [String] {
    var out: [String] = [], current = ""
    let chars = Array(line)
    for (i, ch) in chars.enumerated() {
      current.append(ch)
      if ch == ".", i + 1 == chars.count || chars[i + 1] == " " {
        out.append(current.trimmingCharacters(in: .whitespaces))
        current = ""
      }
    }
    if !current.trimmingCharacters(in: .whitespaces).isEmpty { out.append(current.trimmingCharacters(in: .whitespaces)) }
    return out
  }
}

/// A bar of punched slots, as long as its share of the larger of paid and logged hours.
private struct PunchBar: View {
  let fraction: Double

  var body: some View {
    Slots(fraction: fraction)
      .stroke(T.punchInk, style: StrokeStyle(lineWidth: T.size.punchBar, dash: [T.size.punchBar, 2]))
      .frame(height: T.size.punchBar)
      .accessibilityHidden(true)
  }

  private struct Slots: Shape {
    let fraction: Double
    nonisolated func path(in rect: CGRect) -> Path {
      var p = Path()
      p.move(to: CGPoint(x: rect.minX, y: rect.midY))
      p.addLine(to: CGPoint(x: rect.minX + rect.width * min(max(fraction, 0), 1), y: rect.midY))
      return p
    }
  }
}
