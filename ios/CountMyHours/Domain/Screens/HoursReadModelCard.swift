import HybridKit
import SwiftUI

struct HoursReadModelCard: View {
  let state: ModelGate.State
  let canUseDevice: Bool
  var typedHint: String? = nil
  let onType: () -> Void
  @Environment(\.openURL) private var openURL

  var body: some View {
    CardBox {
      VStack(alignment: .leading, spacing: T.gap) {
        Text(S.t("gate.not_ready")).font(T.bodyBold)
        if canUseDevice {
          Text(ModelGate.defaultSentence(state)).font(T.small).foregroundStyle(T.p.secondText)
        }
        if let typedHint {
          Text(S.t(typedHint)).font(T.small).foregroundStyle(T.p.secondText)
            .accessibilityIdentifier(typedHint)
        }
        HoursAction(key: "gate.type_it", action: onType)
        if canUseDevice && ModelGate.canOpenSettings(state) {
          HoursAction(key: "gate.get") {
            if let settings = URL(string: "App-prefs:") ?? URL(string: UIApplication.openSettingsURLString) {
              openURL(settings)
            }
          }
        }
      }
    }
    .accessibilityIdentifier("model-missing")
  }
}
