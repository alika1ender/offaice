import AppKit

/// Finds the window a session runs in, and opens finished sessions again.
enum Terminal {
  struct Row {
    let parent: Int32
    let tty: String
  }
  static func run(_ program: String, _ arguments: [String], in folder: String? = nil) -> String? {
    let p = Process()
    let out = Pipe()
    p.executableURL = URL(fileURLWithPath: program)
    p.arguments = arguments
    if let folder { p.currentDirectoryURL = URL(fileURLWithPath: folder) }
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    p.standardInput = FileHandle.nullDevice
    guard (try? p.run()) != nil else { return nil }
    let bytes = out.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return p.terminationStatus == 0 ? String(data: bytes, encoding: .utf8) : nil
  }
  static func processes() -> [Int32: Row] {
    var table = [Int32: Row]()
    for line in (run("/bin/ps", ["-axo", "pid=,ppid=,tty="]) ?? "").split(separator: "\n") {
      let f = line.split(whereSeparator: \.isWhitespace)
      if f.count == 3, let pid = Int32(f[0]), let parent = Int32(f[1]) {
        table[pid] = Row(parent: parent, tty: String(f[2]))
      }
    }
    return table
  }
  /// The app at the top of the session's process chain.
  static func host(_ pid: Int32, _ table: [Int32: Row]) -> NSRunningApplication? {
    var next = pid
    for _ in 0..<32 {
      guard let row = table[next], row.parent > 1 else { return nil }
      next = row.parent
      if let app = NSRunningApplication(processIdentifier: next), app.activationPolicy == .regular {
        return app
      }
    }
    return nil
  }
  static let scripts = [
    "com.apple.Terminal": """
      on run {ttyName, folder}
        tell application id "com.apple.Terminal"
          repeat with w in windows
            repeat with t in tabs of w
              if (tty of t) is ttyName then
                set selected of t to true
                set index of w to 1
                return "ok"
              end if
            end repeat
          end repeat
        end tell
        error "missing"
      end run
      """,
    "com.googlecode.iterm2": """
      on run {ttyName, folder}
        tell application id "com.googlecode.iterm2"
          repeat with w in windows
            repeat with t in tabs of w
              repeat with s in sessions of t
                if (tty of s) is ttyName then
                  select w
                  select t
                  select s
                  return "ok"
                end if
              end repeat
            end repeat
          end repeat
        end tell
        error "missing"
      end run
      """,
    "com.mitchellh.ghostty": """
      on run {ttyName, folder}
        tell application id "com.mitchellh.ghostty"
          focus (first terminal whose working directory is folder)
        end tell
        return "ok"
      end run
      """,
  ]
  /// Reports a problem as text, or nil when the window came forward.
  static func reveal(_ agent: Agent, _ done: @escaping (String?) -> Void) {
    let pid = Int32(agent.pid ?? 0)
    let folder = agent.cwd
    DispatchQueue.global(qos: .userInitiated).async {
      let table = processes()
      let app = pid > 0 ? host(pid, table) : nil
      // Come forward first: the tab script may wait for the user's Automation consent.
      if let app { DispatchQueue.main.async { app.activate() } }
      var exact = true
      if let id = app?.bundleIdentifier, let script = scripts[id] {
        let tty = "/dev/" + (table[pid]?.tty ?? "")
        exact = run("/usr/bin/osascript", ["-e", script, tty, folder]) != nil
      }
      DispatchQueue.main.async {
        guard let app else {
          done("Bu oturumun penceresi bulunamadı.")
          return
        }
        done(
          exact
            ? nil
            : "\(app.localizedName ?? "Terminal") öne getirildi ama sekme seçilemedi. Sistem Ayarları › Gizlilik ve Güvenlik › Otomasyon iznini kontrol et."
        )
      }
    }
  }
  static func quote(_ s: String) -> String {
    "'" + s.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
  }
  static func resumeScript(_ id: String, _ folder: String) -> String {
    """
    #!/bin/zsh -l
    rm -f -- "$0"
    cd \(quote(folder)) || exit 1
    exec claude --resume \(quote(id))

    """
  }
  /// Opens the user's default terminal with the finished conversation.
  static func resume(_ id: String, _ folder: String) -> String? {
    guard UUID(uuidString: id) != nil, FileManager.default.fileExists(atPath: folder) else {
      return "Oturumun klasörü artık yok."
    }
    let file = FileManager.default.temporaryDirectory
      .appendingPathComponent("pixel-office-\(UUID().uuidString).command")
    guard
      FileManager.default.createFile(
        atPath: file.path, contents: Data(resumeScript(id, folder).utf8),
        attributes: [.posixPermissions: 0o700]), NSWorkspace.shared.open(file)
    else { return "Terminal açılamadı." }
    return nil
  }
  /// Uncommitted work in a session's folder, such as "3 dosya · +20 −4".
  static func changes(_ folder: String, _ done: @escaping (String?) -> Void) {
    DispatchQueue.global(qos: .utility).async {
      let git = "/usr/bin/git"
      var text: String?
      if FileManager.default.fileExists(atPath: folder),
        let status = run(git, ["status", "--porcelain"], in: folder)
      {
        let files = status.split(separator: "\n").count
        var plus = 0
        var minus = 0
        for line in (run(git, ["diff", "HEAD", "--numstat"], in: folder) ?? "").split(
          separator: "\n")
        {
          let f = line.split(separator: "\t")
          plus += f.first.flatMap { Int($0) } ?? 0
          minus += f.dropFirst().first.flatMap { Int($0) } ?? 0
        }
        text = files == 0 ? "Temiz" : "\(files) dosya · +\(plus) −\(minus)"
      }
      DispatchQueue.main.async { done(text) }
    }
  }
}
