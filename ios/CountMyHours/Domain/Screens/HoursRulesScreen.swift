import CountMyHoursLogic
import SwiftUI
import UniformTypeIdentifiers

struct HoursRulesScreen: View {
  @Environment(AppModel.self) private var app
  let back: () -> Void
  @State private var adding = false
  @State private var showFile = false
  @State private var sourceName = ""
  @State private var page = ""
  @State private var reading = false
  @State private var message: String?
  /// The send sheet: a rule page goes up only after Send, as on web and Android.
  @State private var sending: AppModel.SendRequest?
  @FocusState private var entering: Bool

  var body: some View {
    HoursPageView(title: "s12.title", back: back) {
      Text(S.t("s12.current")).font(T.bodyBold)
      if let rule = app.hoursSettings?.overtime {
        CardBox {
          VStack(alignment: .leading, spacing: T.gap) {
            switch rule {
            case .none:
              Text(S.t("s02.none")).font(T.bodyBold)
            case let .weekly(threshold, factor), let .daily(threshold, factor):
              if let preset = app.hoursData?.federalRules.first, preset.rule == rule {
                Text(S.t("s02.preset")).font(T.bodyBold)
                HoursRuleSource(source: preset.source)
              } else {
                Text(S.t("s02.overtime")).font(T.bodyBold)
                Text(S.t(isDaily(rule) ? "s02.daily" : "s02.weekly")).font(T.smallBold)
                HoursValue(key: "s02.threshold", value: threshold.formatted())
                HoursValue(key: "s02.multiplier", value: factor.formatted())
              }
            }
          }
        }
      }
      HoursAction(key: "s12.add", primary: true) { adding = true }
      if adding {
        Text(S.t("up.free_line")).font(T.small).foregroundStyle(T.p.secondText)
        HoursField(key: "s12.source", value: $sourceName)
        HoursField(key: "s12.page", value: $page, multiline: true).focused($entering)
      }
      if let message { Text(S.t(message)).font(T.small) }
      if let key = app.hoursCredentialWaitKey(for: .rules) {
        Text(S.t(key)).font(T.small)
      } else if app.jobs.contains(where: { $0.kind == HoursFeature.rules.rawValue && $0.isLive }) {
        if !app.online { Text(S.t("s12.queued")).font(T.small) }
        else if !app.flags.isCloudOn { Text(S.t("err.cloud_help_off")).font(T.small) }
        else { Text(S.t("s12.waiting_cloud")).font(T.small) }
      }
      if !app.hoursCards.isEmpty { Text(S.t("s12.cards")).font(T.bodyBold) }
      ForEach(app.hoursCards) { card in
        CardBox {
          VStack(alignment: .leading, spacing: T.space.cozy) {
            Text(S.t("s12." + card.topic)).font(T.bodyBold)
            if let side = app.hoursCardSide(card) { SourceChip(side: side) }
            Text(card.quote).font(T.body)
            Text(card.sourceName).font(T.small).foregroundStyle(T.p.secondText)
          }
        }
      }
    } footer: {
      if adding {
        HStack {
          HoursAction(key: "s12.file") { showFile = true }
          HoursAction(key: reading ? "common.reading" : "s12.read", id: "s12.read", primary: true, action: read)
            .disabled(page.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || reading)
        }
      }
    }
    .sheet(item: $sending) { request in
      SendSheet(request: request, queued: true, onSend: { send(request) }, onNotNow: { sending = nil; reading = false })
    }
    .fileImporter(isPresented: $showFile, allowedContentTypes: [.plainText]) { result in
      guard let url = try? result.get() else { return }
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      if let text = try? String(contentsOf: url, encoding: .utf8) { page = text }
      else { message = "s12.no_cards" }
    }
  }

  private func isDaily(_ rule: OvertimeRule) -> Bool {
    if case .daily = rule { return true }
    return false
  }

  private func read() {
    entering = false
    message = nil
    if app.containsHoursPrivateText(page) {
      message = "up.personal"
    } else if let request = app.rulesSendRequest(page) {
      reading = true
      sending = request
    } else {
      message = "err.save"
    }
  }

  private func send(_ request: AppModel.SendRequest) {
    sending = nil
    let before = app.hoursCards.count
    let input = page
    let source = sourceName
    Task {
      if await app.sendRules(request, page: input, sourceName: source) {
        adding = false
        page = ""
        sourceName = ""
        if app.online && app.flags.isCloudOn && app.hoursCards.count == before { message = "s12.no_cards" }
      } else {
        message = "err.save"
      }
      reading = false
    }
  }
}
