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
        row(period: period, state: "s07.open", tint: T.p.waiting) { check(period) }
      }
      ForEach(stubs) { stub in
        let state = app.hoursReview(stub)?.gap.state ?? stub.verdict.state
        let key = state == .match ? "s07.match" : state == .cannotTell ? "s07.open" : "s07.gap"
        let tint = state == .match ? T.p.deviceChip : state == .cannotTell ? T.p.waiting : T.p.error
        row(period: stub.period, state: key, tint: tint) { open(stub.id) }
      }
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
          Image(systemName: "chevron.right")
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
  @FocusState private var pasteFocus: Bool

  init(draft: HoursStubDraft, back: @escaping () -> Void, checked: @escaping (String) -> Void) {
    _draft = State(initialValue: draft)
    self.back = back
    self.checked = checked
  }

  var body: some View {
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
      if fallback || app.gateState != .ready {
        Text(S.t("s08.no_model")).font(T.small)
      }
      if pasting {
        HoursField(key: "s08.paste_label", value: $pasted, multiline: true).focused($pasteFocus)
        HoursAction(key: busy ? "common.reading" : "common.next", id: "s08.read", primary: true, action: read)
          .disabled(busy || pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      } else {
        if draft.side == .device { Text(S.t("s08.review")).font(T.body) }
        ForEach(HoursStubField.allCases) { field in
          let value = Binding(get: { draft.values[field] ?? "" }, set: { draft.change(field, to: $0) })
          HoursField(key: field.titleKey, value: value, hint: S.t("s08.blank"),
                     keyboard: field.isDate ? .numbersAndPunctuation : .decimalPad)
          if let quote = draft.quotes[field] {
            VStack(alignment: .leading, spacing: T.space.hair) {
              Text(S.t("s08.quote")).font(T.smallBold)
              Text(quote).font(T.small).foregroundStyle(T.p.secondText)
            }
          }
        }
      }
      if let problem { ErrorLine(text: S.t(problem)) }
    } footer: {
      if !pasting {
        HoursAction(key: "s08.check", primary: true) {
          if let stub = app.saveStub(draft) { checked(stub.id) }
          else { problem = "common.not_saved" }
        }
      }
    }
    .task {
      #if DEBUG
      if HoursDemo.screen == "S08-blank", let source = await app.readStub("Regular 32 hours") {
        draft = HoursStubDraft(source)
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
        draft = HoursStubDraft(result)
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
    HoursPageView(title: "s09.title", back: back) {
      if let stub = app.hoursStubs.first(where: { $0.id == id }),
         let review = app.hoursReview(stub), let currency = app.hoursSettings?.currency {
        let gap = review.gap
        Text(HoursFormat.period(review.period)).font(T.moneySmall).foregroundStyle(T.p.secondText)
        VStack(alignment: .leading, spacing: T.space.cozy) {
          Capsule().fill(gap.state == .match ? T.punchMatch : gap.state == .cannotTell ? T.p.waiting : T.punchGap)
            .frame(width: T.size.tabWaveWidth, height: T.size.tabWaveHeight)
            .accessibilityHidden(true)
          Text(gap.line).font(T.title)
            .accessibilityIdentifier("s09.line")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(T.edge)
        .foregroundStyle(T.punchInk)
        .background(T.punchCard, in: RoundedRectangle(cornerRadius: T.radius.card))
        if gap.state == .cannotTell {
          Text(S.t("s09.missing")).font(T.small)
          HoursAction(key: "s08.type", action: reviewStub)
        }
        HoursValue(key: "s09.regular", value: HoursFormat.hours(review.totals.regularMinutes))
        HoursValue(key: "s09.overtime", value: HoursFormat.hours(review.totals.overtimeMinutes), id: "s09.overtime-value")
        HoursValue(key: "s09.expected", value: HoursFormat.money(gap.expectedGrossCents, currency: currency))
        if let gross = stub.gross, let cents = Int(exactly: (gross * 100).rounded()) {
          HoursValue(key: "s09.gross", value: HoursFormat.money(cents, currency: currency))
        }
        if let roundingLine = review.roundingLine {
          Text(roundingLine).font(T.small).foregroundStyle(T.p.secondText)
        }
        Text(S.t("s09.weeks")).font(T.bodyBold)
        ForEach(review.totals.weeks, id: \.start) { week in
          CardBox {
            VStack(alignment: .leading, spacing: T.space.cozy) {
              Text(HoursFormat.week(week.start)).font(T.bodyBold)
              HoursValue(key: "s09.logged", value: HoursFormat.hours(week.loggedMinutes))
              HoursValue(key: "s09.overtime", value: HoursFormat.hours(week.overtimeMinutes))
            }
          }
        }
        if gap.state == .short || gap.state == .over {
          HoursAction(key: "s09.note", primary: true, action: write)
        }
      }
    }
  }
}
