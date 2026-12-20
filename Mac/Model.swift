import SwiftUI
import UserNotifications

extension NSColor {
  convenience init(hex: Int) {
    self.init(
      srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
      blue: CGFloat(hex & 255) / 255, alpha: 1)
  }
}
extension Color {
  init(_ value: Int) { self.init(nsColor: NSColor(hex: value)) }
  static func pair(_ light: Int, _ dark: Int) -> Color {
    Color(
      nsColor: NSColor(
        name: nil,
        dynamicProvider: { appearance in
          NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        }))
  }
  static let ink = pair(0x292925, 0xf3f2ed), line = pair(0xe4e2db, 0x3c3c38)
  static let rust = pair(0xcd5d30, 0xf58d57), canvas = pair(0xf1f0eb, 0x202120)
  static let panel = pair(0xfcfbf8, 0x292a28), mintInk = pair(0x26745b, 0x8cd9b5)
  static let amber = pair(0xa94817, 0xffb986), dim = pair(0x6c6b64, 0xbabbb4)
  static let notice = pair(0xffead8, 0x49362b), track = pair(0xe3e2dc, 0x171816)
  static let usage = pair(0x696961, 0xb6b8ad)
}
struct Agent: Decodable, Identifiable {
  let id: String
  let seat: Int
  let cwd: String
  var status: String
  var tool: String
  let start: Int
  let input, output: Int
  let cost: Double?
  let prompt, message, parent: String
  var title: String {
    let project = (cwd as NSString).lastPathComponent
    return (parent.isEmpty ? "" : "↳ ") + (project.isEmpty ? "Claude Code" : project)
  }
  var label: String {
    switch status {
    case "waiting": return "Seni bekliyor"
    case "tool": return tool
    case "idle": return "Boşta"
    default: return "Düşünüyor"
    }
  }
  var tint: Color { status == "waiting" ? .amber : status == "idle" ? .dim : .mintInk }
  var pose: Int { status == "waiting" ? 3 : status == "tool" ? 5 : status == "thinking" ? 4 : 0 }
  static func examples() -> [Agent] {
    ["atlas-web", "pixel-office", "api-server", "docs", "design-kit"].enumerated().map { i, n in
      Agent(
        id: "demo-\(i)", seat: i, cwd: "~/Projects/" + n,
        status: ["tool", "waiting", "tool", "idle", "thinking"][i],
        tool: ["Read", "Bash", "Bash", "Edit", ""][i],
        start: Int(Date().timeIntervalSince1970) - [640, 245, 55, 480, 122][i],
        input: [24800, 13400, 7130, 6140, 4320][i], output: 1300 + i * 38,
        cost: 0.091 + Double(i) * 0.014,
        prompt: [
          "Bileşenleri incele.", "Testleri çalıştır.", "Sunucuyu başlat.", "Kurulumu belgele.",
          "Renk paletini kontrol et.",
        ][i], message: i == 1 ? "Test komutu için terminalde izin gerekiyor." : "",
        parent: i == 4 ? "demo-0" : "")
    }
  }
}
struct LogEntry: Decodable {
  let id: String
  let label: String
  let ts: Int
}
struct Message: Decodable {
  let agents: [String: Agent]?
  let logs: [LogEntry]?
  let alerts: [String]?
  let installed: Bool?
  let error: String?
}
enum Sheet: String, Identifiable {
  case settings, events
  var id: String { rawValue }
}
func receiveCore(_ ptr: UnsafePointer<CChar>?, _ count: Int) {
  guard let ptr else { return }
  let bytes = Data(bytes: ptr, count: count)
  DispatchQueue.main.async {
    do { Office.shared.receive(try JSONDecoder().decode(Message.self, from: bytes)) } catch {
      Office.shared.error = error.localizedDescription
    }
  }
}

final class Office: ObservableObject {
  static let shared = Office()
  let scene = OfficeScene()
  @Published var real: [Agent] = []
  @Published var samples = Agent.examples()
  @Published var demo = false
  @Published var selected: String?
  @Published var floor = 0
  @Published var dark = UserDefaults.standard.bool(forKey: "dark") {
    didSet {
      UserDefaults.standard.set(dark, forKey: "dark")
      applyTheme?()
    }
  }
  var applyTheme: (() -> Void)?
  @Published var sidebar = true
  @Published var zoom = 100 {
    didSet { scene.zoomTo(zoom) }
  }
  @Published var mini = false {
    didSet { zoom = 100 }
  }
  @Published var sheet: Sheet?
  @Published var installed = false
  @Published var logs: [LogEntry] = []
  @Published var error: String?
  @Published var muted = UserDefaults.standard.bool(forKey: "mute") {
    didSet { UserDefaults.standard.set(muted, forKey: "mute") }
  }
  var toggleWindow: (() -> Void)?
  var updateMenu: (() -> Void)?
  var demoTimer: Timer?
  var agents: [Agent] { demo ? samples : real }
  var pages: Int { (agents.map(\.seat).max() ?? 0) / 6 + 1 }
  var waiting: Int { agents.filter { $0.status == "waiting" }.count }
  var current: Agent? { agents.first { $0.id == selected } }
  func sync(reset: Bool = false) {
    if selected != nil && current == nil { selected = nil }
    if floor >= pages { floor = pages - 1 }
    scene.sync(agents, selected: selected, floor: floor, reset: reset)
  }
  func choose(_ id: String?) {
    selected = id
    if let current {
      if mini { toggleWindow?() }
      sidebar = true
      floor = current.seat / 6
    }
    sync()
  }
  func toggleDemo() {
    demo.toggle()
    zoom = 100
    selected = nil
    floor = 0
    demoTimer?.invalidate()
    if demo {
      samples = Agent.examples()
      demoTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
        guard let self, self.scene.view?.window?.occlusionState.contains(.visible) == true else {
          return
        }
        let t = self.samples[0].tool
        self.samples[0].tool = t == "Read" ? "Edit" : t == "Edit" ? "Bash" : "Read"
        self.sync()
      }
    }
    sync(reset: true)
  }
  func receive(_ message: Message) {
    if let installed = message.installed {
      self.installed = installed
      error = nil
    }
    if let issue = message.error { error = issue }
    guard let agents = message.agents else { return }
    real = agents.values.sorted { $0.seat < $1.seat }
    logs = Array(((message.logs ?? []).reversed() + logs).prefix(100))
    if !demo { sync() }
    updateMenu?()
    for id in message.alerts ?? [] {
      if let a = agents[id], !muted { notify(a) }
    }
  }
  func notify(_ agent: Agent) {
    let center = UNUserNotificationCenter.current()
    center.requestAuthorization(options: [.alert, .sound]) { allowed, problem in
      guard allowed else {
        DispatchQueue.main.async {
          self.error =
            problem?.localizedDescription
            ?? "Sistem Ayarları’nda Pixel Office bildirimlerine izin ver."
        }
        return
      }
      let c = UNMutableNotificationContent()
      c.title = agent.title
      c.body = "Claude Code seni bekliyor."
      c.userInfo = ["session": agent.id]
      c.sound = .default
      center.add(UNNotificationRequest(identifier: agent.id, content: c, trigger: nil)) { issue in
        if let issue { DispatchQueue.main.async { self.error = issue.localizedDescription } }
      }
    }
  }
}
