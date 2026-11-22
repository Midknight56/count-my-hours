import Foundation
import SwiftUI
import Testing
@testable import CountMyHours

/// The app palette and the shared word table.
@MainActor
struct ThemeTests {
  static func hex(_ c: Color) -> UInt32 {
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
    return (UInt32((r * 255).rounded()) << 16) | (UInt32((g * 255).rounded()) << 8) | UInt32((b * 255).rounded())
  }

  @Test func paletteMatchesThePunchCardTokens() {
    let expected: [(Color, UInt32)] = [
      (T.p.background, 0x0F3D3E), (T.punchCard, 0xF4F1EA),
      (T.punchGap, 0xFF6F59), (T.punchMatch, 0x7FE0B0),
    ]
    for (token, value) in expected { #expect(Self.hex(token) == value) }
  }

  @Test func theLaunchFlagForAnotherPaletteIsGone() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    let files = FileManager.default.enumerator(at: root.appending(path: "CountMyHours"), includingPropertiesForKeys: nil)!.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    #expect(files.contains { $0.lastPathComponent == "Theme.swift" })
    for f in files {
      let text = try String(contentsOf: f, encoding: .utf8)
      #expect(!text.contains("-palette"), "\(f.lastPathComponent) still reads a palette flag")
      #expect(!text.contains("dryLand") && !text.contains("blueTarp"), "\(f.lastPathComponent) still has palette B or C")
    }
  }

  @Test func theWordsComeFromTheSharedFile() {
    #expect(S.t("common.cancel") == "Cancel")
    #expect(S.t("common.bytes", ["n": 2]) == "2 bytes")
    #expect(S.t("tab.home") == "Home")
    #expect(S.t("not.a.key") == "not.a.key")
  }
}
