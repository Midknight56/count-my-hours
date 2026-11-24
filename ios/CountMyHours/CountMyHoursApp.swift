import SwiftUI

@main
struct CountMyHoursApp: App {
  @State private var app: AppModel
  @State private var nav = Nav()
  @State private var ask = HoursAsk.shared

  init() {
    _ = S.table
    T.registerFonts()
    let model: AppModel
    if Launch.fresh {
      // Like a reinstall: the kit gives a new sign in, so forget the last run's owner too, or the new id reads as an
      // account switch that reloads the store in the middle of setup.
      UserDefaults.standard.removeObject(forKey: AppModel.ownerKey)
      let temp = FileManager.default.temporaryDirectory.appending(path: "count-my-hours-fresh-\(UUID().uuidString)")
      model = AppModel(folder: temp, online: !Launch.offline, now: { HoursPickerDate.day(.now) })
    } else {
      model = AppModel(online: !Launch.offline, now: { HoursPickerDate.day(.now) })
    }
    model.moveHoursRowsToTableKinds()
    #if DEBUG
    if let out = Launch.value("-renderIcon") { Icon.render(to: out); exit(0) }
    if Launch.screen == "S2" { model.prefs.tourDone = true; model.savePrefs() }
    if Launch.seed { model.startWorkspace(name: S.nameHint, fields: WorkspaceSample.fields) }
    HoursDemo.prepare(model)
    _app = State(initialValue: ShellTestScenario.launched?.prepare(model) ?? model)
    #else
    _app = State(initialValue: model)
    #endif
  }

  var body: some Scene {
    WindowGroup {
      root
        .environment(app)
        .environment(nav)
        .preferredColorScheme(T.p.hasDark ? nil : .light)
        .tint(T.p.accent)
        .onOpenURL { GoogleSignInReturn.handle($0) }
        .sheet(item: $ask.request) { request in
          SendSheet(request: request, queued: ask.queued, onSend: { ask.finish(true) }, onNotNow: { ask.finish(false) })
            .environment(app)
        }
        .sheet(isPresented: .constant(!app.syncConflicts.isEmpty)) {
          if let c = app.syncConflicts.first { ConflictSheet(change: c).environment(app) }
        }
    }
  }

  @ViewBuilder private var root: some View {
    #if DEBUG
    let view = Group {
      if let scenario = ShellTestScenario.launched {
        scenario.root(app: app)
      } else {
        RootView()
      }
    }
    if Launch.textScale != nil {
      view.dynamicTypeSize(.xxxLarge)
    } else {
      view
    }
    #else
    RootView()
    #endif
  }
}

/// An existing workspace always opens the main tabs.
struct RootView: View {
  @Environment(AppModel.self) private var app
  @Environment(Nav.self) private var nav
  @State private var launched = false

  var body: some View {
    @Bindable var nav = nav
    Group {
      if app.storeUnreadable {
        // A damaged or locked file: say so and save nothing until it reads (never start empty over it).
        VStack(alignment: .leading, spacing: T.gap) {
          ErrorLine(text: S.t("err.load"))
          Button(S.t("common.retry")) { app.retryLoad() }.buttonStyle(.sandbag).accessibilityIdentifier("store-retry")
        }
        .padding(T.pad)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(T.p.background)
      } else if let workspace = app.workspace {
        MainTabs(workspace: workspace).id(workspace.createdAt)
      } else if !app.prefs.tourDone {
        TourScreen { app.finishTour(skipped: $0) }
      } else {
        SetupScreen { nav.tab = .home }
      }
    }
    .background(T.p.background.ignoresSafeArea())
    .frame(maxWidth: Launch.value("-width").flatMap(Double.init).map { CGFloat($0) } ?? .infinity)
    .fullScreenCover(item: $nav.sheet) { sheet in
      SheetHost(sheet: sheet)
        .environment(app).environment(nav)
        .preferredColorScheme(T.p.hasDark ? nil : .light)
        .tint(T.p.accent)
    }
    .onAppear {
      guard !launched else { return }
      launched = true
      Launcher.apply(nav: nav)
    }
  }
}

struct MainTabs: View {
  let workspace: Workspace

  var body: some View {
    HomeScreen(workspace: workspace)
  }
}
