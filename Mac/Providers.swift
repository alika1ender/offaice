import SwiftUI

enum Provider: String, CaseIterable, Identifiable {
  case codex = "Codex"
  case claude = "Claude Code"
  var id: Self { self }
  var command: String { self == .codex ? "codex" : "claude" }
  var login: String { self == .codex ? "codex login" : "claude auth login" }
  var executable: URL? {
    let home = NSHomeDirectory()
    var paths = ["/opt/homebrew/bin/", "/usr/local/bin/", home + "/.local/bin/"].map {
      $0 + command
    }
    if self == .codex {
      paths += [
        "/Applications/Codex.app/Contents/Resources/codex",
        "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
      ]
    }
    if let inherited = ProcessInfo.processInfo.environment["PATH"] {
      for folder in inherited.split(separator: ":") where folder.first == "/" {
        paths.append(String(folder) + "/" + command)
      }
    }
    guard let path = paths.first(where: FileManager.default.isExecutableFile(atPath:)) else {
      return nil
    }
    return URL(fileURLWithPath: path)
  }

  enum Status: String {
    case missing = "Kurulu değil", signedIn = "Oturum açık"
    case signIn = "Giriş gerekli", failed = "Kontrol edilemedi"
  }
  func check(_ receive: @escaping (Status) -> Void) {
    guard let program = executable else {
      receive(.missing)
      return
    }
    let process = Process()
    process.executableURL = program
    process.currentDirectoryURL = Skills.home
    process.arguments = self == .codex ? ["login", "status"] : ["auth", "status", "--text"]
    var env = ProcessInfo.processInfo.environment
    env.removeValue(forKey: "CLAUDECODE")
    env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (env["PATH"] ?? "/usr/bin:/bin")
    process.environment = env
    // No credentials, email addresses or command output are read into the app.
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    process.standardInput = FileHandle.nullDevice
    process.terminationHandler = { child in
      let result: Status =
        child.terminationStatus == 0 ? .signedIn : child.terminationStatus == 1 ? .signIn : .failed
      DispatchQueue.main.async { receive(result) }
    }
    do { try process.run() } catch {
      receive(.failed)
      return
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 12) {
      if process.isRunning { process.terminate() }
    }
  }
}

struct AccountPane: View {
  @State private var states: [Provider: Provider.Status] = [:]
  func refresh() {
    states.removeAll()
    for provider in Provider.allCases {
      #if TESTING
        states[provider] = provider == .codex ? .signedIn : .signIn
      #else
        provider.check { state in states[provider] = state }
      #endif
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("Ajan oturumları").font(.headline)
        Spacer()
        Tool("arrow.clockwise", "Oturumları kontrol et", action: refresh)
          .disabled(states.count < Provider.allCases.count)
      }
      ForEach(Provider.allCases) { provider in
        HStack(spacing: 8) {
          Text(provider.rawValue).fontWeight(.medium)
          Spacer()
          if let status = states[provider] {
            if status == .signIn {
              Text(provider.login).font(.system(.caption, design: .monospaced)).textSelection(
                .enabled
              )
              .foregroundStyle(Color.dim).help("Terminal’de çalıştır ve ardından yenile.")
            }
            Circle().fill(status == .signedIn ? Color.mintInk : Color.accentInk).frame(
              width: 7, height: 7)
            Text(status.rawValue).foregroundStyle(status == .signedIn ? Color.mintInk : Color.accentInk)
          } else {
            ProgressView().controlSize(.small)
          }
        }
      }
    }.onAppear(perform: refresh)
  }
}
