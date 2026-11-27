import CountMyHoursLogic
import SwiftUI

struct HoursPageView<Content: View, Footer: View>: View {
  let title: String
  var back: (() -> Void)?
  @ViewBuilder var content: () -> Content
  @ViewBuilder var footer: () -> Footer
  @Environment(\.dynamicTypeSize) private var textSize
  @State private var keyboardUp = false

  var body: some View {
    // At accessibility text sizes a keyboard and a pinned bar left the form no space (setup at 200% had 15 points), so
    // while a keyboard is up the footer ends the page instead; at other sizes it stays pinned.
    let inline = textSize.isAccessibilitySize && keyboardUp
    VStack(spacing: T.space.none) {
      if let back {
        Header(title: HoursWords.text(title)) {
          Button(action: back) { BackLabel(text: S.t("common.back")) }.accessibilityIdentifier("common.back")
        }
      } else {
        Header(title: HoursWords.text(title), row1: false) { EmptyView() }
      }
      ScrollView {
        VStack(alignment: .leading, spacing: T.gap) {
          content()
          if inline { footerControls }
        }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, T.edge)
          .padding(.bottom, T.edge)
      }
      .scrollDismissesKeyboard(.interactively)
      // The pinned bar shows only when the footer has a control in it now.
      if !inline { footerControls.pinnedBarIfAny() }
    }
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
    .foregroundStyle(T.p.text)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(T.p.background)
  }
}

extension HoursPageView {
  /// The footer's controls, side by side, or stacked at accessibility text sizes (side by side broke their words).
  private var footerControls: some View {
    Group(subviews: footer()) { controls in
      if !controls.isEmpty {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: T.gap)) : AnyLayout(HStackLayout(spacing: T.gap))
        layout { ForEach(controls) { $0 } }
      }
    }
  }
}

private extension View {
  /// The pinned bar, drawn only when the view has something in it.
  func pinnedBarIfAny() -> some View {
    Group(subviews: self) { parts in
      if !parts.isEmpty { VStack(spacing: T.space.none) { ForEach(parts) { $0 } }.pinnedBar() }
    }
  }
}

extension HoursPageView where Footer == EmptyView {
  init(title: String, back: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) {
    self.init(title: title, back: back, content: content, footer: { EmptyView() })
  }
}

struct HoursAction: View {
  let key: String
  var id: String?
  var primary = false
  /// An icon before the words, as the board draws Add a shift, Write, Edit, Copy and the rest.
  var icon: String?
  let action: () -> Void

  var body: some View {
    if primary {
      button.buttonStyle(.sandbag)
    } else {
      button.buttonStyle(.sandbagSecond)
    }
  }

  private var button: some View {
    Button(action: action) {
      if let icon {
        HStack(spacing: T.pad) { SymbolIcon(icon); Text(HoursWords.text(key)) }.accessibilityElement(children: .combine)
      } else {
        Text(HoursWords.text(key))
      }
    }
    .accessibilityIdentifier(id ?? key)
  }
}

struct HoursField: View {
  let key: String
  @Binding var value: String
  var hint = ""
  var label: String?
  var keyboard = UIKeyboardType.default
  var multiline = false

  var body: some View {
    VStack(alignment: .leading, spacing: T.space.tight) {
      let title = label ?? S.t(key)
      Text(title).font(T.smallBold).foregroundStyle(T.p.secondText)
      TextField(title, text: $value, prompt: Text(hint).foregroundStyle(T.p.secondText),
                axis: multiline ? .vertical : .horizontal)
        .font(T.body)
        .accessibilityIdentifier(key)
        .keyboardType(keyboard)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .padding(.horizontal, T.gap).padding(.vertical, T.pad)
        .frame(minHeight: T.size.field)
        .background(T.p.surface, in: RoundedRectangle(cornerRadius: T.radius.field))
        .overlay(RoundedRectangle(cornerRadius: T.radius.field).strokeBorder(T.p.line, lineWidth: T.stroke.edge))
    }
  }
}

struct HoursValue: View {
  let key: String
  let value: String
  var id: String?
  /// Body size words and a 17 point number, for the totals rows and the punch card.
  var large = false

  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      Text(HoursWords.text(key)).font(large ? T.body : T.smallBold).foregroundStyle(large ? T.p.text : T.p.secondText)
      Spacer(minLength: T.gap)
      Text(value).font(large ? T.money(17, .semibold) : T.moneySmall).multilineTextAlignment(.trailing)
        .accessibilityIdentifier(id ?? key + ".value")
    }
  }
}

struct HoursRuleSource: View {
  let source: RuleSource
  var expanded = true

  var body: some View {
    VStack(alignment: .leading, spacing: T.space.tight) {
      Link(destination: source.url) {
        Text(source.sourceName).font(T.smallBold).multilineTextAlignment(.leading)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      if expanded {
        Text(source.section).font(T.small)
        Text(source.quote).font(T.small).foregroundStyle(T.p.secondText)
        Text(S.t("s12.read_date", ["date": HoursFormat.day(source.readDate)])).font(T.small)
      }
    }
  }
}

enum HoursPickerDate {
  static func date(_ day: String) -> Date {
    if let parts = try? Date.ISO8601FormatStyle(includingFractionalSeconds: false)
      .parse(day + "T12:00:00Z") {
      let utc = Calendar(identifier: .iso8601)
      var calendar = utc
      calendar.timeZone = .gmt
      return Calendar.current.date(from: calendar.dateComponents([.year, .month, .day], from: parts)) ?? parts
    }
    return .now
  }

  static func day(_ date: Date) -> String {
    let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
  }

  static func clock(_ date: Date) -> String {
    let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
    return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
  }

  static func time(_ clock: String) -> Date {
    let parts = clock.split(separator: ":").compactMap { Int($0) }
    return Calendar.current.date(bySettingHour: parts.first ?? 0, minute: parts.last ?? 0, second: 0, of: .now) ?? .now
  }
}

/// A label and its control side by side; at the accessibility sizes the label sits above, so no word breaks.
struct HoursLabeledRow<Control: View>: View {
  let label: String
  @ViewBuilder var control: () -> Control
  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    if textSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: T.space.cozy) {
        Text(label).font(T.body)
        control()
      }
    } else {
      HStack {
        Text(label).font(T.body)
        Spacer()
        control()
      }
    }
  }
}

/// A date or time picker whose label moves above it at the accessibility sizes.
struct HoursDatePicker: View {
  let label: String
  @Binding var selection: Date
  let components: DatePickerComponents
  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    if textSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: T.space.cozy) {
        Text(label).font(T.body).accessibilityHidden(true)
        DatePicker(label, selection: $selection, displayedComponents: components).labelsHidden()
      }
    } else {
      DatePicker(label, selection: $selection, displayedComponents: components)
    }
  }
}

/// The punch card: the card colour, radius 14 with the top right corner clipped, and an ink edge. The clip is the
/// board's sign that this is the card the app keeps for you.
struct PunchCard<Content: View>: View {
  @ViewBuilder var content: () -> Content

  var body: some View {
    VStack(alignment: .leading, spacing: T.gap, content: content)
      .padding(T.edge)
      .frame(maxWidth: .infinity, alignment: .leading)
      .foregroundStyle(T.punchInk)
      .background {
        CutCorner(r: T.radius.card, cut: T.size.cut).fill(T.punchCard)
        CutCorner(r: T.radius.card, cut: T.size.cut).stroke(T.punchInk, lineWidth: T.stroke.pass)
      }
      // The card stays card coloured on deep green: its words and controls take the light colours in dark mode too.
      .environment(\.colorScheme, .light)
  }
}

/// A rounded box with its top right corner cut on the diagonal.
struct CutCorner: Shape {
  /// The card radius and the clip (T.radius.card and T.size.cut); stored so the path needs no main actor read.
  var r: CGFloat = 14
  var cut: CGFloat = 24

  nonisolated func path(in rect: CGRect) -> Path {
    var p = Path()
    p.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
    p.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.minY))
    p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + cut))
    p.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: r)
    p.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.minY), radius: r)
    p.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY), radius: r)
    p.closeSubpath()
    return p
  }
}

/// Rows divided by a hairline, for the rows inside a punch card.
struct HairRows<Content: View>: View {
  @ViewBuilder var content: () -> Content

  var body: some View {
    VStack(spacing: T.space.none) {
      Group(subviews: content()) { rows in
        ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
          if index > 0 { Rectangle().fill(T.p.hair).frame(height: T.stroke.hairline).accessibilityHidden(true) }
          row.frame(minHeight: T.buttonHeight)
        }
      }
    }
  }
}

/// A dashed tear line across a card.
struct TearRule: View {
  var body: some View {
    Rule().stroke(T.punchInk.opacity(T.fade.off), style: StrokeStyle(lineWidth: T.stroke.edge, dash: T.stroke.dash))
      .frame(height: T.stroke.edge)
      .accessibilityHidden(true)
  }

  private struct Rule: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
      var p = Path()
      p.move(to: CGPoint(x: rect.minX, y: rect.midY))
      p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
      return p
    }
  }
}

/// Two buttons side by side, one above the other when the text is too large for a row.
struct HoursButtonPair<Content: View>: View {
  @ViewBuilder var content: () -> Content
  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    // At accessibility text sizes the pair stacks: side by side, each word broke over two lines ("Expor t PDF").
    if textSize.isAccessibilitySize {
      VStack(spacing: T.gap) { content() }
    } else {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: T.gap) { content().fixedSize(horizontal: false, vertical: true) }
        VStack(spacing: T.gap) { content() }
      }
    }
  }
}
