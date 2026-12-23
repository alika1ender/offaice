import SwiftUI

/// A tool call that Claude Code wants permission for.
struct HookRequest: Decodable {
  let id, session, folder, tool, input: String
  let suggestions: String?
  var data: Packet {
    (try? JSONSerialization.jsonObject(with: Data(input.utf8))) as? Packet ?? [:]
  }
  func text(_ key: String) -> String { data[key] as? String ?? "" }
  /// Changes Claude Code proposes for "always allow". Modes that skip every check are left out.
  var rules: [Packet] {
    let list = suggestions.flatMap {
      try? JSONSerialization.jsonObject(with: Data($0.utf8))
    }
    return (list as? [Packet] ?? []).filter { Self.describe($0) != nil }
  }
  var ruleNames: [String] { rules.compactMap(Self.describe) }
  /// True when nothing outlives the session.
  var temporary: Bool { rules.allSatisfy { $0["destination"] as? String == "session" } }
  static func describe(_ change: Packet) -> String? {
    switch change["type"] as? String {
    case "addRules" where change["behavior"] as? String == "allow":
      let list = (change["rules"] as? [Packet] ?? []).map { rule -> String in
        let tool = rule["toolName"] as? String ?? ""
        return (rule["ruleContent"] as? String).map { "\(tool)(\($0))" } ?? tool
      }
      return list.isEmpty ? nil : list.joined(separator: ", ")
    case "addDirectories":
      let list = change["directories"] as? [String] ?? []
      return list.isEmpty ? nil : list.joined(separator: ", ") + " klasörüne erişim"
    case "setMode" where change["mode"] as? String == "acceptEdits":
      return "dosya düzenlemelerini sormadan uygulama"
    default: return nil
    }
  }
  var title: String {
    switch tool {
    case "Bash": return "Komut çalıştırma"
    case "Edit", "MultiEdit", "NotebookEdit": return "Dosya düzenleme"
    case "Write": return "Dosya yazma"
    case "WebFetch", "WebSearch": return "Web erişimi"
    case "AskUserQuestion": return "Ajan sana soruyor"
    case "ExitPlanMode": return "Plan onayı"
    default:
      return tool.hasPrefix("mcp__")
        ? tool.dropFirst(5).replacingOccurrences(of: "__", with: " · ") : tool
    }
  }
  var details: String {
    switch tool {
    case "Bash": return text("command")
    case "Write": return text("file_path") + "\n\n" + text("content")
    case "ExitPlanMode": return text("plan")
    default:
      let bytes = try? JSONSerialization.data(
        withJSONObject: data, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
      return bytes.flatMap { String(data: $0, encoding: .utf8) } ?? input
    }
  }
}

/// Plain-language warnings for calls that are hard to undo. A hint, not a security boundary.
enum Risk {
  private static let patterns: [(String, String)] = [
    (#"\brm\s+(-\w+\s+)*-\w*[rRf]"#, "Dosyaları geri dönüşsüz siler"),
    (#"\bsudo\b"#, "Yönetici yetkisiyle çalışır"),
    (#"\b(curl|wget)\b[^|;]*\|\s*(sudo\s+)?(ba|z)?sh\b"#, "İnternetten indirdiği betiği çalıştırır"),
    (#"\bgit\s+push\b.*(--force|\s-f\b)"#, "Uzak depodaki geçmişin üzerine yazar"),
    (#"\bgit\s+(reset\s+--hard|clean\s+-\w*f|checkout\s+--\s|restore\s)"#, "Kaydedilmemiş değişiklikleri siler"),
    (#"\b(dd\s+.*of=|mkfs|diskutil\s+(erase|partition))"#, "Diske doğrudan yazar"),
    (#"\bchmod\s+(-R\s+)?0?777\b"#, "Dosyaları herkese açar"),
    (#"(?i)\b(drop\s+(table|database|schema)|truncate\s+table)\b"#, "Veritabanı içeriğini siler"),
    (#"(?i)\bdelete\s+from\s+\w+\s*(;|"|'|$)"#, "Tablodaki tüm satırları siler"),
    (#"(\.env\b|\.ssh/|id_rsa|id_ed25519|\.aws/credentials|\.netrc|find-generic-password)"#, "Gizli bilgilere dokunur"),
    (#"\b(npm|pnpm|yarn|cargo)\s+publish\b|\bgh\s+release\s+create\b"#, "Herkese açık bir yayın yapar"),
    (#"\b(killall|pkill)\b"#, "Başka süreçleri kapatır"),
  ]
  static func warnings(_ command: String) -> [String] {
    patterns.filter { command.range(of: $0.0, options: .regularExpression) != nil }.map(\.1)
  }
  static func warnings(_ r: HookRequest) -> [String] {
    if r.tool == "Bash" { return warnings(r.text("command")) }
    let file = r.text("file_path")
    guard !file.isEmpty else { return [] }
    var list = warnings(file)
    let home = URL(fileURLWithPath: r.folder).standardizedFileURL.path
    if !URL(fileURLWithPath: file).standardizedFileURL.path.hasPrefix(home + "/") {
      list.append("Proje klasörünün dışında")
    }
    return list
  }
}

struct Question: Identifiable {
  let id: String
  let header: String
  let options: [(label: String, detail: String)]
  let multiple: Bool
  init?(_ p: Packet) {
    guard let text = p["question"] as? String, let list = p["options"] as? [Packet] else {
      return nil
    }
    id = text
    header = p["header"] as? String ?? ""
    multiple = p["multiSelect"] as? Bool ?? false
    options = list.compactMap { o in
      (o["label"] as? String).map { ($0, o["description"] as? String ?? "") }
    }
  }
}

private struct Warnings: View {
  let list: [String]
  var body: some View {
    if !list.isEmpty {
      VStack(alignment: .leading, spacing: 5) {
        ForEach(list, id: \.self) { Label($0, systemImage: "exclamationmark.triangle.fill") }
      }.font(.callout.weight(.medium)).foregroundStyle(Color.danger).padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.dangerSoft, in: RoundedRectangle(cornerRadius: 9))
    }
  }
}
private struct CodeBox: View {
  let text: String
  var body: some View {
    ScrollView {
      Text(verbatim: text).font(.system(.body, design: .monospaced)).textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
    }.background(Color.canvas, in: RoundedRectangle(cornerRadius: 9))
  }
}
struct DiffLine: Identifiable, Equatable {
  let id: Int
  let sign: Character
  let text: String
  /// Every old and new line in order, so nothing is hidden from the person approving.
  static func compare(_ old: String, _ new: String) -> [DiffLine] {
    let a = old.isEmpty ? [] : old.components(separatedBy: "\n")
    let b = new.isEmpty ? [] : new.components(separatedBy: "\n")
    var removed = Set<Int>()
    var added = Set<Int>()
    for change in b.difference(from: a) {
      switch change {
      case .remove(let i, _, _): removed.insert(i)
      case .insert(let i, _, _): added.insert(i)
      }
    }
    var list = [DiffLine]()
    var i = 0
    var j = 0
    while i < a.count || j < b.count {
      if removed.contains(i) {
        list.append(DiffLine(id: list.count, sign: "−", text: a[i]))
        i += 1
      } else if added.contains(j) {
        list.append(DiffLine(id: list.count, sign: "+", text: b[j]))
        j += 1
      } else {
        list.append(DiffLine(id: list.count, sign: " ", text: a[i]))
        i += 1
        j += 1
      }
    }
    return list
  }
}
private struct DiffBox: View {
  let lines: [DiffLine]
  init(old: String, new: String) { lines = DiffLine.compare(old, new) }
  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        ForEach(lines) { line in
          Text(verbatim: "\(line.sign) " + line.text)
            .font(.system(.callout, design: .monospaced))
            .padding(.horizontal, 10).padding(.vertical, 1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
              Rectangle().fill(
                line.sign == "+"
                  ? Color.mintInk.opacity(0.13)
                  : line.sign == "−" ? Color.danger.opacity(0.13) : Color.clear)
            }
        }
      }.padding(.vertical, 8).textSelection(.enabled)
    }.background(Color.canvas, in: RoundedRectangle(cornerRadius: 9))
  }
}

/// The request window for sessions that run in a terminal or the Claude app.
struct HookView: View {
  let request: HookRequest
  let owner: String
  let decide: (String, Packet?) -> Void
  @State private var note = ""
  @State private var answers = [String: Set<String>]()
  @State private var custom = [String: String]()
  var questions: [Question] { (request.data["questions"] as? [Packet] ?? []).compactMap(Question.init) }
  static func answer(_ q: Question, _ picked: Set<String>, _ custom: String) -> String {
    let own = custom.trimmingCharacters(in: .whitespacesAndNewlines)
    let list = q.options.map(\.label).filter(picked.contains)
    return (own.isEmpty ? list : q.multiple ? list + [own] : [own]).joined(separator: ", ")
  }
  func reply(_ q: Question) -> String { Self.answer(q, answers[q.id] ?? [], custom[q.id] ?? "") }
  func deny() {
    let reason = note.trimmingCharacters(in: .whitespacesAndNewlines)
    decide(
      "İstek reddedildi",
      [
        "behavior": "deny",
        "message": reason.isEmpty
          ? "User declined this in offaice. Do not retry it."
          : "User declined this in offaice: " + reason,
      ])
  }
  func form(_ q: Question) -> some View {
    VStack(alignment: .leading, spacing: 7) {
      Text(q.id).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
      ForEach(q.options, id: \.label) { o in
        let on = answers[q.id]?.contains(o.label) == true
        Button {
          var set = answers[q.id] ?? []
          if q.multiple {
            if on { set.remove(o.label) } else { set.insert(o.label) }
          } else {
            set = [o.label]
            custom[q.id] = ""
          }
          answers[q.id] = set
        } label: {
          HStack(alignment: .firstTextBaseline, spacing: 9) {
            Image(
              systemName: q.multiple
                ? (on ? "checkmark.square.fill" : "square")
                : (on ? "largecircle.fill.circle" : "circle")
            ).foregroundStyle(on ? Color.accent : Color.dim)
            VStack(alignment: .leading, spacing: 2) {
              Text(o.label).fontWeight(.medium)
              if !o.detail.isEmpty {
                Text(o.detail).font(.callout).foregroundStyle(Color.dim)
                  .fixedSize(horizontal: false, vertical: true)
              }
            }
            Spacer(minLength: 0)
          }.padding(.horizontal, 10).padding(.vertical, 7)
        }.buttonStyle(Press(fill: on ? Color.accentSoft : .clear))
          .accessibilityAddTraits(on ? .isSelected : [])
      }
      TextField(
        "Kendi yanıtın",
        text: Binding(get: { custom[q.id] ?? "" }, set: { custom[q.id] = $0 })
      ).textFieldStyle(.roundedBorder)
    }
  }
  @ViewBuilder var content: some View {
    switch request.tool {
    case "AskUserQuestion" where !questions.isEmpty:
      ScrollView {
        VStack(alignment: .leading, spacing: 18) { ForEach(questions) { form($0) } }
          .frame(maxWidth: .infinity, alignment: .leading)
      }
    case "Edit":
      Text(request.text("file_path")).font(.callout.weight(.medium)).textSelection(.enabled)
      if request.data["replace_all"] as? Bool == true {
        Text("Dosyadaki tüm eşleşmeler değişecek.").font(.callout).foregroundStyle(Color.danger)
      }
      DiffBox(old: request.text("old_string"), new: request.text("new_string"))
    case "Write":
      Text(request.text("file_path")).font(.callout.weight(.medium)).textSelection(.enabled)
      DiffBox(old: "", new: request.text("content"))
    default:
      if request.tool == "Bash" && !request.text("description").isEmpty {
        Text(request.text("description")).fixedSize(horizontal: false, vertical: true)
      }
      CodeBox(text: request.details)
    }
  }
  var body: some View {
    let asking = request.tool == "AskUserQuestion" && !questions.isEmpty
    let risks = Risk.warnings(request)
    VStack(alignment: .leading, spacing: 13) {
      VStack(alignment: .leading, spacing: 4) {
        Label(
          owner + " · " + request.title,
          systemImage: asking ? "questionmark.bubble" : "lock.shield"
        ).font(.headline)
        Text(request.folder).font(.callout).foregroundStyle(Color.dim).lineLimit(1)
          .truncationMode(.middle).textSelection(.enabled)
      }
      Warnings(list: risks)
      content
      if !asking {
        TextField("Reddedersen nedenini yazabilirsin", text: $note).textFieldStyle(.roundedBorder)
      }
      let lasting = !asking && risks.isEmpty && !request.rules.isEmpty
      let always = request.temporary ? "Bu oturumda hep izin ver" : "Her zaman izin ver"
      if lasting {
        Text("“\(always)” şunu ekler: " + request.ruleNames.joined(separator: " · "))
          .font(.system(size: 11)).foregroundStyle(Color.dim).textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true)
      }
      HStack {
        Button("Terminalde yanıtla") { decide("Terminale bırakıldı", nil) }
          .help("Bu pencereyi kapatır ve soruyu Claude Code’un kendisine bırakır.")
        Spacer()
        if asking {
          Button("Gönder") {
            var input = request.data
            input["answers"] = Dictionary(uniqueKeysWithValues: questions.map { ($0.id, reply($0)) })
            decide("Yanıtlandı", ["behavior": "allow", "updatedInput": input])
          }.buttonStyle(.borderedProminent).disabled(questions.contains { reply($0).isEmpty })
        } else {
          Button("Reddet", action: deny)
          if lasting {
            Button(always) {
              decide(
                "Kalıcı izin verildi",
                [
                  "behavior": "allow", "updatedInput": request.data,
                  "updatedPermissions": request.rules,
                ])
            }
          }
          Button(request.tool == "ExitPlanMode" ? "Planı onayla" : "İzin ver") {
            decide("İzin verildi", ["behavior": "allow", "updatedInput": request.data])
          }.buttonStyle(.borderedProminent).tint(risks.isEmpty ? Color.accent : Color.gray)
        }
      }
    }.padding(20).background(Color.panel).foregroundStyle(Color.ink).tint(Color.accent)
  }
}

final class Approvals {
  static let shared = Approvals()
  struct Entry {
    let window: NSWindow
    let owner: String
    let since = Date()
    let reply: (Bool) -> Void
  }
  var pending = [String: Entry]() {
    didSet {
      Office.shared.pendingOwners = Set(pending.values.map(\.owner))
      Office.shared.sync()
      Office.shared.updateMenu?()
    }
  }
  #if TESTING
    var test: ((String, String, String) -> Void)?
    var hookTest: ((HookRequest, (Packet?) -> Void) -> Void)?
  #endif
  private func panel(_ size: NSSize, _ view: some View) -> NSPanel {
    // The panel appears above other apps without taking the keyboard from them.
    let w = NSPanel(
      contentRect: NSRect(origin: .zero, size: size),
      styleMask: [.titled, .resizable, .nonactivatingPanel], backing: .buffered, defer: false)
    w.title = "offaice · İzin isteği"
    w.isReleasedWhenClosed = false
    w.hidesOnDeactivate = false
    w.level = .floating
    w.contentMinSize = NSSize(width: 430, height: 280)
    w.appearance = NSAppearance(named: Office.shared.dark ? .darkAqua : .aqua)
    let host = NSHostingView(rootView: view)
    host.sizingOptions = []
    w.contentView = host
    w.center()
    let shift = CGFloat(pending.count % 6) * 26
    w.setFrameOrigin(NSPoint(x: w.frame.minX + shift, y: w.frame.minY - shift))
    return w
  }
  private func present(_ w: NSWindow) {
    w.orderFrontRegardless()
    NSApp.requestUserAttention(.informationalRequest)
  }
  func ask(_ r: HookRequest) {
    let owner = Office.shared.real.first { $0.id == r.session }?.title ?? "Claude Code"
    let decide: (String, Packet?) -> Void = { [weak self] label, decision in
      guard let self, self.pending[r.id] != nil else { return }
      Office.shared.event(r.session, label)
      self.resolve(r.id)
      let bytes = decision.flatMap { try? JSONSerialization.data(withJSONObject: $0) }
      office_answer(r.id, bytes.flatMap { String(data: $0, encoding: .utf8) })
    }
    let asking = r.tool == "AskUserQuestion"
    let view = HookView(request: r, owner: owner, decide: decide)
    let w = panel(NSSize(width: 580, height: asking ? 500 : 420), view)
    Office.shared.event(r.session, asking ? "Soru soruyor" : "İzin bekliyor")
    // The view answers through `decide`; closing the window only withdraws the request.
    pending[r.id] = Entry(window: w, owner: r.session) { _ in }
    #if TESTING
      if let hookTest {
        hookTest(r) { decide("Test", $0) }
        return
      }
    #endif
    present(w)
  }
  func ask(
    _ id: String, _ owner: String, _ title: String, _ path: String, _ details: String,
    scope: String = "Yalnızca bu istek için", _ reply: @escaping (Bool) -> Void
  ) {
    let view = VStack(alignment: .leading, spacing: 14) {
      Label(title, systemImage: "lock.shield").font(.headline)
      Text(path).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
      Warnings(list: Risk.warnings(details))
      CodeBox(text: details)
      HStack {
        Text(scope).foregroundStyle(.secondary)
        Spacer()
        Button("Reddet") { self.resolve(id, false) }
        Button("İzin ver") { self.resolve(id, true) }.buttonStyle(.borderedProminent)
      }
    }.padding(20).background(Color.panel).foregroundStyle(Color.ink).tint(Color.accent)
    let w = panel(NSSize(width: 540, height: 348), view)
    Office.shared.event(owner, "İzin bekliyor")
    pending[id] = Entry(window: w, owner: owner, reply: reply)
    #if TESTING
      if let test {
        test(id, title, details)
        return
      }
    #endif
    present(w)
  }
  func resolve(_ id: String, _ decision: Bool? = nil) {
    guard let entry = pending[id] else { return }
    pending[id] = nil
    entry.window.close()
    if let decision {
      Office.shared.event(entry.owner, decision ? "İzin verildi" : "İstek reddedildi")
      entry.reply(decision)
    }
  }
  func clear(_ owner: String) {
    for (id, e) in pending where e.owner == owner { resolve(id) }
  }
  func show(_ owner: String) -> Bool {
    guard let e = pending.values.filter({ $0.owner == owner }).min(by: { $0.since < $1.since })
    else { return false }
    e.window.makeKeyAndOrderFront(nil)
    return true
  }
  /// Brings up the oldest unanswered request.
  func showNext() -> Bool {
    guard let e = pending.values.min(by: { $0.since < $1.since }) else { return false }
    e.window.orderFrontRegardless()
    e.window.makeKey()
    return true
  }
}
