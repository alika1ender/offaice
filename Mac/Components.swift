import SwiftUI

struct Press: ButtonStyle {
  var fill: Color = .clear
  var radius: CGFloat = 8
  var highlight: Color = .ink.opacity(0.055)
  @Environment(\.accessibilityReduceMotion) private var reduced
  func makeBody(configuration: Configuration) -> some View {
    Surface(
      configuration: configuration, fill: fill, radius: radius, hoverColor: highlight,
      reduced: reduced)
  }
  private struct Surface: View {
    let configuration: ButtonStyleConfiguration
    let fill: Color
    let radius: CGFloat
    let hoverColor: Color
    let reduced: Bool
    @State private var hover = false
    @Environment(\.isEnabled) var enabled
    var body: some View {
      configuration.label.contentShape(Rectangle())
        .background(fill, in: RoundedRectangle(cornerRadius: radius))
        .background(
          hover && enabled ? hoverColor : Color.clear, in: RoundedRectangle(cornerRadius: radius)
        )
        .opacity(!enabled ? 0.32 : configuration.isPressed ? 0.78 : 1)
        .scaleEffect(configuration.isPressed && !reduced ? 0.97 : 1)
        .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.12), value: configuration.isPressed)
        .animation(.easeOut(duration: 0.12), value: hover)
        .onHover { hover = $0 }
    }
  }
}
struct Tool: View {
  let symbol: String
  let tip: String
  let action: () -> Void
  init(_ symbol: String, _ tip: String, action: @escaping () -> Void) {
    self.symbol = symbol
    self.tip = tip
    self.action = action
  }
  var body: some View {
    Button(action: action) {
      Image(systemName: symbol).font(.system(size: 15, weight: .medium)).frame(
        width: 32, height: 32)
    }
    .buttonStyle(Press()).help(tip).accessibilityLabel(tip)
  }
}
struct Paper: ViewModifier {
  func body(content: Content) -> some View {
    content.background(Color.panel, in: RoundedRectangle(cornerRadius: 11))
      .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.black.opacity(0.09)))
      .shadow(color: .black.opacity(0.05), radius: 3, y: 2)
  }
}
struct SectionLabel: View {
  let title: String
  init(_ title: String) { self.title = title }
  var body: some View {
    Text(title).font(.system(size: 11, weight: .semibold)).tracking(0.85).foregroundStyle(Color.dim)
  }
}
struct ModePicker: View {
  @ObservedObject var office: Office
  @Environment(\.accessibilityReduceMotion) var reduced
  var body: some View {
    HStack(spacing: 0) {
      ForEach([false, true], id: \.self) { demo in
        Button {
          if office.demo != demo { office.toggleDemo() }
        } label: {
          HStack(spacing: 6) {
            if demo {
              Image(systemName: "play.fill").font(.system(size: 9))
            } else {
              Circle().fill(Color.mintInk).frame(width: 7, height: 7)
            }
            Text(demo ? "Demo" : "Canlı")
          }.font(.system(size: 12, weight: .semibold)).frame(width: 72, height: 28)
            .foregroundStyle(office.demo == demo ? Color.ink : Color.dim)
        }.buttonStyle(Press(radius: 7)).accessibilityAddTraits(
          office.demo == demo ? .isSelected : [])
      }
    }.background(alignment: .leading) {
      RoundedRectangle(cornerRadius: 7).fill(Color.panel).shadow(
        color: .black.opacity(0.12), radius: 1.5, y: 1
      )
      .frame(width: 72, height: 28).offset(x: office.demo ? 72 : 0)
      .animation(reduced ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.19), value: office.demo)
    }.padding(3).background(Color.track, in: RoundedRectangle(cornerRadius: 10))
  }
}
struct GridPaper: View {
  var body: some View {
    Canvas { ctx, size in
      var dots = Path()
      for x in stride(from: 10.0, to: size.width, by: 20) {
        for y in stride(from: 10.0, to: size.height, by: 20) {
          dots.addEllipse(in: CGRect(x: x, y: y, width: 1.5, height: 1.5))
        }
      }
      ctx.fill(dots, with: .color(.ink.opacity(0.145)))
    }.background(Color.canvas).allowsHitTesting(false)
  }
}
struct Usage: View {
  var agents: [Agent]
  var body: some View {
    let input = agents.reduce(0) { $0 + $1.input }
    let output = agents.reduce(0) { $0 + $1.output }
    let total = input + output
    VStack(alignment: .leading, spacing: 11) {
      HStack(alignment: .firstTextBaseline) {
        Text("Token kullanımı").font(.system(size: 13, weight: .medium))
        Spacer()
        Text(total.formatted()).font(.system(size: 15, weight: .semibold, design: .rounded))
          .monospacedDigit()
      }
      GeometryReader { geo in
        HStack(spacing: 2) {
          ForEach(0..<48, id: \.self) { i in
            let split = Int((48 * Double(input) / Double(max(1, total))).rounded())
            RoundedRectangle(cornerRadius: 1).fill(
              total == 0 ? Color.line : i < split ? Color.usage : Color.accent)
          }
        }
      }.frame(height: 13).accessibilityHidden(true)
      HStack {
        ForEach([false, true], id: \.self) { out in
          if out { Spacer() }
          HStack(spacing: 5) {
            Circle().fill(out ? Color.accent : Color.usage).frame(width: 6, height: 6)
            Text(out ? "Çıkış" : "Giriş")
            Text((out ? output : input).formatted()).monospacedDigit()
          }
        }
      }.font(.system(size: 11)).foregroundStyle(Color.dim)
    }.padding(.horizontal, 21).padding(.vertical, 18)
  }
}
