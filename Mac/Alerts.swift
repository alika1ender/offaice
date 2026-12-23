import AppKit
import Carbon.HIToolbox
import SwiftUI
import UserNotifications

struct Alert: Decodable {
  let id, kind: String
  let seconds: Int?
}

/// Decides which events deserve attention, and where to send them.
final class Alerts: ObservableObject {
  static let shared = Alerts()
  private let store = UserDefaults.standard
  static let sounds = ["Glass", "Ping", "Pop", "Submarine", "Tink"]
  /// Turns shorter than this are answered while the user is still watching.
  static let longTurn = 45

  @Published var finished: Bool { didSet { store.set(finished, forKey: "alertFinished") } }
  @Published var problems: Bool { didSet { store.set(problems, forKey: "alertProblems") } }
  @Published var sound: String { didSet { store.set(sound, forKey: "alertSound") } }
  @Published var quiet: Bool { didSet { store.set(quiet, forKey: "quiet") } }
  @Published var quietFrom: Int { didSet { store.set(quietFrom, forKey: "quietFrom") } }
  @Published var quietTo: Int { didSet { store.set(quietTo, forKey: "quietTo") } }
  @Published var hook: String { didSet { store.set(hook, forKey: "pushURL") } }
  @Published var hookState = ""
  #if TESTING
    var test: ((String, String) -> Void)?
  #endif
  init() {
    store.register(defaults: [
      "alertFinished": true, "alertProblems": true, "alertSound": "Glass", "quietFrom": 23,
      "quietTo": 8,
    ])
    finished = store.bool(forKey: "alertFinished")
    problems = store.bool(forKey: "alertProblems")
    sound = store.string(forKey: "alertSound") ?? ""
    quiet = store.bool(forKey: "quiet")
    quietFrom = store.integer(forKey: "quietFrom")
    quietTo = store.integer(forKey: "quietTo")
    hook = store.string(forKey: "pushURL") ?? ""
  }
  static func silent(_ hour: Int, from: Int, to: Int) -> Bool {
    from <= to ? (from..<to).contains(hour) : hour >= from || hour < to
  }
  var silenced: Bool {
    quiet
      && Self.silent(
        Calendar.current.component(.hour, from: Date()), from: quietFrom, to: quietTo)
  }
  static func duration(_ seconds: Int) -> String {
    seconds < 60 ? "\(seconds) sn" : seconds < 3600 ? "\(seconds / 60) dk"
      : "\(seconds / 3600) sa \(seconds % 3600 / 60) dk"
  }
  func text(_ alert: Alert, _ agent: Agent) -> String? {
    switch alert.kind {
    case "waiting": return Office.shared.muted ? nil : "Yanıtını bekliyor."
    case "done":
      let seconds = alert.seconds ?? 0
      return finished && seconds >= Self.longTurn
        ? "İşini bitirdi · " + Self.duration(seconds) : nil
    case "conflict":
      guard problems, let c = agent.conflicts?.first else { return nil }
      return "\(c.name) dosyasını \(Office.shared.sessionName(c.with)) da düzenliyor."
    case "stuck":
      return problems ? agent.stuckText : nil
    default: return nil
    }
  }
  func receive(_ alert: Alert, _ agent: Agent) {
    guard let body = text(alert, agent) else { return }
    Office.shared.event(agent.id, body)
    // The approval window already asks for attention.
    if alert.kind == "waiting" && Office.shared.pendingOwners.contains(agent.id) { return }
    if alert.kind == "done", let pid = agent.pid {
      // Skip the news while the user is already looking at that app.
      let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
      DispatchQueue.global(qos: .utility).async {
        let host = Terminal.host(Int32(pid), Terminal.processes())?.processIdentifier
        DispatchQueue.main.async {
          if host == nil || host != front { self.post(agent.title, body, session: agent.id) }
        }
      }
      return
    }
    post(agent.title, body, session: agent.id)
  }
  func post(_ title: String, _ body: String, session: String = "") {
    #if TESTING
      if let test { test(title, body) }
      return
    #else
      guard !silenced else { return }
      push(title, body)
      let center = UNUserNotificationCenter.current()
      center.requestAuthorization(options: [.alert, .sound]) { allowed, _ in
        guard allowed else { return }
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.sound = nil
        let id = session.isEmpty ? UUID().uuidString : session
        center.add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
      }
      NSSound(named: sound)?.play()
    #endif
  }
  /// Slack and Discord expect JSON. Other addresses, such as ntfy topics, take plain text.
  static func request(_ address: String, _ title: String, _ body: String) -> URLRequest? {
    guard let url = URL(string: address.trimmingCharacters(in: .whitespaces)),
      url.scheme == "https" || (url.scheme == "http" && url.host == "localhost"),
      let host = url.host
    else { return nil }
    var r = URLRequest(url: url, timeoutInterval: 10)
    r.httpMethod = "POST"
    let key = host == "hooks.slack.com" ? "text" : host.hasSuffix("discord.com") ? "content" : nil
    if let key {
      r.setValue("application/json", forHTTPHeaderField: "Content-Type")
      r.httpBody = try? JSONSerialization.data(withJSONObject: [key: title + " · " + body])
    } else {
      r.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
      r.httpBody = Data((title + " · " + body).utf8)
    }
    return r
  }
  func push(_ title: String, _ body: String) {
    guard !hook.isEmpty else { return }
    guard let r = Self.request(hook, title, body) else {
      hookState = "Geçerli bir https adresi gir."
      return
    }
    URLSession.shared.dataTask(with: r) { _, response, issue in
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      DispatchQueue.main.async {
        self.hookState =
          issue?.localizedDescription ?? ((200..<300).contains(code) ? "Gönderildi" : "Hata \(code)")
      }
    }.resume()
  }
}

/// ⌃⌥⌘O works in every app and needs no accessibility permission.
enum Hotkey {
  private static var ref: EventHotKeyRef?
  static func install() {
    var kind = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, _, _ in
        DispatchQueue.main.async { Office.shared.nextWaiting() }
        return noErr
      }, 1, &kind, nil, nil)
    RegisterEventHotKey(
      UInt32(kVK_ANSI_O), UInt32(controlKey | optionKey | cmdKey),
      EventHotKeyID(signature: 0x504F_4646, id: 1), GetApplicationEventTarget(), 0, &ref)
  }
}
