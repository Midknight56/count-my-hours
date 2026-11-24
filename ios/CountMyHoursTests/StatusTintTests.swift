import SwiftUI
import Testing
import UIKit
@testable import CountMyHours

/// The pay stub list's status words (Match, Open, Gap) read at 4.5 to 1 on their card in light and dark. Open used the
/// waiting chip's fill as its text colour: 1.1 to 1 in dark.
@MainActor
struct StatusTintTests {
  static func luminance(_ color: UIColor) -> Double {
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    color.getRed(&r, green: &g, blue: &b, alpha: &a)
    func lin(_ c: CGFloat) -> Double { let c = Double(c); return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
  }

  @Test(arguments: ["s07.match", "s07.open", "s07.gap"])
  func theStatusWordReadsOnItsCard(_ key: String) {
    for style in [UIUserInterfaceStyle.light, .dark] {
      let traits = UITraitCollection(userInterfaceStyle: style)
      let text = UIColor(HoursStubsScreen.statusTint(key)).resolvedColor(with: traits)
      let card = UIColor(T.p.surface).resolvedColor(with: traits)
      let (a, b) = (Self.luminance(text), Self.luminance(card))
      let ratio = (max(a, b) + 0.05) / (min(a, b) + 0.05)
      #expect(ratio >= 4.5, "\(key) in \(style == .dark ? "dark" : "light"): \(ratio)")
    }
  }
}
