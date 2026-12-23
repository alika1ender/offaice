import SwiftUI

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
  static let accent = pair(0x007aff, 0x0a84ff), canvas = pair(0xf1f0eb, 0x202120)
  static let panel = pair(0xfcfbf8, 0x292a28), mintInk = pair(0x26745b, 0x8cd9b5)
  static let accentInk = pair(0x0062c4, 0x6bb5ff), dim = pair(0x6c6b64, 0xbabbb4)
  static let accentSoft = pair(0xe3f0ff, 0x1d3349), track = pair(0xe3e2dc, 0x171816)
  static let danger = pair(0xc4291c, 0xff8a80), dangerSoft = pair(0xffe9e7, 0x482a29)
  static let usage = pair(0x696961, 0xb6b8ad)
}
struct Conflict: Decodable, Equatable {
  let file, with: String
  var name: String { (file as NSString).lastPathComponent }
}
struct Agent: Decodable, Identifiable {
  let id: String
  var seat: Int
  let cwd: String
  var status: String
  var tool: String
  let start: Int
  let input, output: Int
  let cost: Double?
  let prompt: String
  var message: String
  let parent: String
  var avatar: Int?
  var provider: String?
  var role: String?
  var leader: Bool?
  var project, name, host, branch, model, effort, reply, stuck: String?
  var pid, context, window, done, todo, updated: Int?
  var conflicts: [Conflict]?
  /// Share of the context window in use, from 0 to 1.
  var fill: Double? {
    guard let context, let window, context > 0, window > 0 else { return nil }
    return min(1, Double(context) / Double(window))
  }
  var steps: String? { (todo ?? 0) > 0 ? "\(done ?? 0)/\(todo ?? 0)" : nil }
  var stuckText: String? {
    switch stuck ?? "" {
    case "repeat": return "Aynı işlemi tekrar ediyor. Döngüye girmiş olabilir."
    case "errors": return "Art arda hata alıyor."
    default: return nil
    }
  }
  /// Minutes without any activity while the agent should be working.
  func silence(_ now: Date) -> Int? {
    guard status == "tool" || status == "thinking", let updated, updated > 0 else { return nil }
    let minutes = (Int(now.timeIntervalSince1970) - updated) / 60
    return minutes >= 5 ? minutes : nil
  }
  var appearance: Int { avatar ?? seat % 16 }
  var title: String {
    if start == 0 { return cwd }
    let folder = ((project ?? cwd) as NSString).lastPathComponent
    return (parent.isEmpty ? "" : "↳ ") + (folder.isEmpty ? "Claude Code" : folder)
  }
  var label: String {
    if start == 0 && status == "idle" { return tool }
    switch status {
    case "waiting": return "Seni bekliyor"
    case "tool": return Office.activity(tool)
    case "idle": return "Boşta"
    default: return "Düşünüyor"
    }
  }
  var tint: Color { status == "waiting" ? .accentInk : status == "idle" ? .dim : .mintInk }
  var pose: Int { status == "waiting" ? 3 : status == "tool" ? 5 : status == "thinking" ? 4 : 0 }
  static func examples() -> [Agent] {
    ["atlas-web", "offaice", "api-server", "docs", "design-kit"].enumerated().map { i, n in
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
        ][i], message: i == 1 ? "Test komutu izin bekliyor." : "",
        parent: i == 4 ? "demo-0" : "",
        branch: ["feat/checkout", "main", "fix/auth", "docs/setup", "feat/checkout"][i],
        model: i == 3 ? "claude-haiku-5-5" : "claude-opus-5-6",
        context: [412_000, 96_000, 861_000, 54_000, 120_000][i], window: 1_000_000,
        done: [3, 1, 0, 4, 0][i], todo: [5, 4, 0, 4, 0][i])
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
  let alerts: [Alert]?
  let approval: HookRequest?
  let expired: String?
  let installed, outdated: Bool?
  let error: String?
}
enum Sheet: String, Identifiable {
  case settings, events, report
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
      scene.dark = dark
      applyTheme?()
    }
  }
  var applyTheme: (() -> Void)?
  @Published var showNames = UserDefaults.standard.bool(forKey: "namesVisible") {
    didSet {
      scene.namesVisible = showNames
      UserDefaults.standard.set(showNames, forKey: "namesVisible")
    }
  }
  @Published var sidebar = true
  @Published var zoom = 100 {
    didSet { scene.zoomTo(zoom) }
  }
  @Published var mini = false {
    didSet { zoom = 100 }
  }
  @Published var sheet: Sheet?
  @Published var installed = false
  @Published var outdated = false
  @Published var logs: [LogEntry] = []
  @Published var error: String?
  @Published var muted = UserDefaults.standard.bool(forKey: "mute") {
    didSet { UserDefaults.standard.set(muted, forKey: "mute") }
  }
  var toggleWindow: (() -> Void)?
  var updateMenu: (() -> Void)?
  var demoTimer: Timer?
  @Published var profiles: [Persona] = []
  @Published var team: OfficeTeam?
  @Published var projectName: String?
  @Published var teamOnly = false
  @Published var usage: [String: (Int, Int)] = [:]
  @Published var currentTool: String?
  func event(_ owner: String, _ label: String) {
    guard !owner.isEmpty else { return }
    let entry = LogEntry(id: owner, label: label, ts: Int(Date().timeIntervalSince1970))
    logs = [entry] + logs.prefix(99)
  }
  func record(_ id: String, _ input: Int, _ output: Int) {
    guard !id.isEmpty, input > 0 || output > 0 else { return }
    let last = usage[id] ?? (0, 0)
    usage[id] = (last.0 + input, last.1 + output)
  }
  func toolChanged(_ owner: String, _ tool: String?) {
    guard speaking == owner, currentTool != tool else { return }
    currentTool = tool
    if let tool { event(owner, Self.activity(tool)) }
    sync()
  }
  static func activity(_ tool: String) -> String {
    switch tool {
    case "Shell", "Bash": return "Komut çalıştırıyor"
    case "Edit", "Write": return "Dosya düzenliyor"
    case "Read": return "Dosya okuyor"
    case "Grep", "Glob", "Search": return "Arıyor"
    case "WebSearch", "WebFetch": return "Webde araştırıyor"
    case "Agent", "Task": return "Alt ajan başlatıyor"
    default:
      // mcp__server__tool, where some servers are named only by an id.
      let parts = tool.components(separatedBy: "__")
      guard parts.count > 2, parts[0] == "mcp" else { return tool }
      let server = parts[1].replacingOccurrences(of: "_", with: " ")
      return UUID(uuidString: parts[1]) == nil ? server : parts[2]
    }
  }
  @Published var pendingOwners = Set<String>()
  @Published var speaking: String?
  var agents: [Agent] {
    if demo { return samples }
    var roster = team?.ordered.compactMap { id in profiles.first { $0.id == id } } ?? []
    let focused = teamOnly && team != nil
    let ids = Set(roster.map(\.id))
    roster += profiles.filter {
      !ids.contains($0.id) && (!focused || $0.id == speaking || pendingOwners.contains($0.id))
    }
    var result = roster.enumerated().map { seat, p -> Agent in
      let working = speaking == p.id
      let status =
        pendingOwners.contains(p.id)
        ? "waiting" : working ? (currentTool == nil ? "thinking" : "tool") : "idle"
      let counts = usage[p.id] ?? (0, 0)
      return Agent(
        id: p.id, seat: seat, cwd: p.name, status: status,
        tool: working ? currentTool ?? p.roleLabel : p.roleLabel,
        start: 0, input: counts.0, output: counts.1, cost: nil, prompt: p.instructions, message: "",
        parent: p.parent.isEmpty ? "office" : p.parent, avatar: p.appearance, provider: p.provider,
        role: p.roleLabel, leader: team?.leader == p.id)
    }
    for var item in real.sorted(by: { $0.seat < $1.seat }) {
      if pendingOwners.contains(item.id) { item.status = "waiting" }
      if focused && item.status != "waiting" { continue }
      item.avatar = (item.seat + roster.count) % 16
      item.seat = result.count
      item.provider = "Claude"
      result.append(item)
    }
    return result
  }
  /// Live sessions the team view leaves out.
  var hiddenSessions: Int {
    guard !demo, teamOnly, team != nil else { return 0 }
    let shown = Set(agents.map(\.id))
    return real.filter { !shown.contains($0.id) }.count
  }
  var pages: Int { (agents.map(\.seat).max() ?? 0) / 6 + 1 }
  var waiting: Int { agents.filter { $0.status == "waiting" }.count }
  var current: Agent? { agents.first { $0.id == selected } }
  func sync(reset: Bool = false) {
    if let current {
      let target = current.seat / 6
      if floor != target { floor = target }
    } else if selected != nil {
      selected = nil
    }
    if floor >= pages { floor = pages - 1 }
    scene.sync(agents, selected: selected, floor: floor, reset: reset)
  }
  func sessionName(_ id: String) -> String {
    real.first { $0.id == id }?.title ?? String(id.prefix(8))
  }
  /// Goes to whatever has waited for the user, wherever it runs.
  func nextWaiting() {
    if Approvals.shared.showNext() { return }
    if let a = real.first(where: { $0.status == "waiting" }) {
      reveal(a)
    } else {
      showWindow?()
    }
  }
  func reveal(_ agent: Agent) {
    Terminal.reveal(agent) { self.error = $0 }
  }
  var showWindow: (() -> Void)?
  func activateAgent(_ id: String) {
    guard agents.contains(where: { $0.id == id }) else { return }
    choose(id)
    if Approvals.shared.show(id) || demo { return }
    // Sessions from other apps show their details; the chat opens from there.
    if Chats.shared.profile(id) != nil { Chats.shared.show(id) }
  }
  func choose(_ id: String?) {
    selected = id
    if current != nil {
      if mini { toggleWindow?() }
      sidebar = true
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
    if let id = message.expired { Approvals.shared.resolve(id) }
    if let a = message.approval {
      Approvals.shared.ask(a)
    }
    if let installed = message.installed {
      self.installed = installed
      outdated = message.outdated ?? false
      error = nil
    }
    if let issue = message.error { error = issue }
    guard let agents = message.agents else { return }
    real = agents.values.sorted { $0.seat < $1.seat }
    logs = Array(((message.logs ?? []).reversed() + logs).prefix(100))
    if !demo { sync() }
    updateMenu?()
    for alert in message.alerts ?? [] {
      if let a = agents[alert.id] { Alerts.shared.receive(alert, a) }
    }
  }
}
