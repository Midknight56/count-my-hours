import CountMyHoursLogic
import SwiftUI

struct HoursDashboard: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  let workspace: Workspace

  private enum Page: Hashable {
    case addShift, schedule, shift(String)
    case stubCheck(String?, String?, String?)
    case verdict(String), note(String), rules
  }

  @State private var pages: [Page] = []
  @State private var opened = false
  @State private var selectedDay: String?

  var body: some View {
    @Bindable var nav = nav
    VStack(spacing: T.space.none) {
      if let page = pages.last {
        screen(page).id(page)
      } else {
        TopBar(title: nil, showStatus: { nav.sheet = .status }, openLedger: { nav.sheet = .ledger })
        tabBody
        BottomBar(tab: $nav.tab)
          .layoutPriority(1)
      }
    }
    .background(T.p.background.ignoresSafeArea())
    .task {
      if !opened {
        opened = true
        #if DEBUG
        openDemoScreen()
        #endif
      }
      await app.loadLinkedHours()
      await app.prepareHoursQueue()
      await app.runQueue()
      applyRules()
    }
    .onChange(of: app.jobs) { _, _ in applyRules() }
    .onChange(of: app.online) { _, online in
      if online { Task { await app.loadLinkedHours() } }
    }
    .onChange(of: app.cloudHelpPassesGlobal) { _, allowed in
      if allowed { Task { await app.runQueue() } }
    }
  }

  #if DEBUG
  /// The kit's 320 point layout test form in place of the week page.
  private var layoutForm: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: T.gap) {
        Text(workspace.name).font(T.title).foregroundStyle(T.p.text).accessibilityAddTraits(.isHeader)
        TabLayoutForm()
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(T.edge)
    }
    .scrollDismissesKeyboard(.never)
    .accessibilityIdentifier("test.tabs.form")
  }
  #endif

  @ViewBuilder private var tabBody: some View {
    switch nav.tab {
    #if DEBUG
    case .home where ShellTestScenario.launched == .tabLayout:
      layoutForm
    #endif
    case .home:
      HoursWeekScreen(workspace: workspace, add: { pages.append(.addShift) }, schedule: { pages.append(.schedule) },
                      check: { openStub(app.hoursSettings?.period(on: selectedDay ?? app.today())) },
                      openShift: { pages.append(.shift($0)) }, selectedDay: $selectedDay)
    case .stubs:
      HoursStubsScreen(check: openStub, open: { pages.append(.verdict($0)) })
    case .record:
      HoursRecordScreen(open: { pages.append(.shift($0)) })
    case .more:
      MoreScreen(top: AnyView(HoursAction(key: "s12.title") { pages.append(.rules) }))
    }
  }

  @ViewBuilder private func screen(_ page: Page) -> some View {
    switch page {
    case .addShift:
      HoursAddShiftScreen(back: back, saved: { day in
        selectedDay = day
        back()
      })
    case .schedule:
      HoursScheduleScreen(back: back, type: { pages[pages.count - 1] = .addShift }, edit: { pages.append(.shift($0)) })
    case let .shift(id):
      HoursShiftScreen(id: id, back: back)
    case let .stubCheck(start, end, id):
      let period = start.flatMap { first in end.map { Period(start: first, end: $0) } }
      let stub = app.hoursStubs.first { $0.id == id }
      let draft = stub.map { HoursStubDraft($0, quotes: app.stubQuotes($0.id)) } ?? HoursStubDraft(period: period)
      HoursStubCheckScreen(draft: draft, back: back, checked: { saved in
        guard let last = pages.indices.last else { return }
        if pages.dropLast().last == .verdict(saved) { back() }
        else { pages[last] = .verdict(saved) }
      })
    case let .verdict(id):
      HoursVerdictScreen(id: id, back: back, write: { pages.append(.note(id)) },
                         reviewStub: { pages.append(.stubCheck(nil, nil, id)) })
    case let .note(id):
      HoursPayrollNoteScreen(id: id, back: back)
    case .rules:
      HoursRulesScreen(back: back)
    }
  }

  private func openStub(_ period: Period?) { pages.append(.stubCheck(period?.start, period?.end, nil)) }

  private func back() { _ = pages.popLast() }

  private func applyRules() {
    for job in app.jobs { _ = app.applyHoursRulesJob(job) }
  }

  #if DEBUG
  private func openDemoScreen() {
    guard let state = HoursDemo.screen else { return }
    switch state.prefix(3) {
    case "S04":
      pages = [.addShift]
    case "S06":
      pages = [.schedule]
    case "S05":
      if let shift = app.hoursShifts.first { pages = [.shift(shift.input.id)] }
    case "S07":
      nav.tab = .stubs
    case "S08":
      openStub(nil)
    case "S09":
      if let stub = app.hoursStubs.first { pages = [.verdict(stub.id)] }
    case "S10":
      if let stub = app.hoursStubs.first { pages = [.verdict(stub.id), .note(stub.id)] }
    case "S11":
      nav.tab = .record
    case "S12":
      pages = [.rules]
    default:
      break
    }
  }
  #endif
}
