#if TESTING
  import Foundation
  func approvalTest(_ done: @escaping () -> Void) {
    let ui = Approvals.shared
    let env = ProcessInfo.processInfo.environment
    let endpoint = env["OFFICE_TEST_ROOT"]! + "/.pixel-office/endpoint"
    func hook(_ data: Packet) -> Packet? {
      var data = data
      data["hook_event_name"] = "PermissionRequest"
      data["session_id"] = "test"
      data["cwd"] = "/tmp"
      let proc = Process()
      proc.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
      proc.arguments = [
        "-q", "-s", "--noproxy", "*", "-m", "8", "--config", endpoint, "--data-binary",
        String(data: try! JSONSerialization.data(withJSONObject: data), encoding: .utf8)!,
      ]
      let out = Pipe()
      proc.standardOutput = out
      try! proc.run()
      let bytes = out.fileHandleForReading.readDataToEndOfFile()
      proc.waitUntilExit()
      precondition(proc.terminationStatus == 0)
      let reply = (try? JSONSerialization.jsonObject(with: bytes)) as? Packet
      return (reply?["hookSpecificOutput"] as? Packet)?["decision"] as? Packet
    }
    ui.hookTest = { request, decide in
      switch request.tool {
      case "Bash":
        decide(
          request.text("command") == "echo permitted"
            ? ["behavior": "allow", "updatedInput": request.data]
            : ["behavior": "deny", "message": "no"])
        decide(["behavior": "allow"])
      case "mcp__files__move":
        precondition(request.title == "files · move" && request.ruleNames == ["mcp__files__move"])
        decide(["behavior": "allow", "updatedPermissions": request.rules])
      case "AskUserQuestion":
        let q = Question((request.data["questions"] as! [Packet])[0])!
        precondition(q.multiple && q.options.map(\.label) == ["Rust", "Swift", "Go"])
        precondition(HookView.answer(q, ["Go", "Rust"], " Zig ") == "Rust, Go, Zig")
        decide(["behavior": "allow", "updatedInput": request.data])
      default: decide(nil)
      }
    }
    DispatchQueue.global().async {
      precondition(
        hook(["tool_name": "Bash", "tool_input": ["command": "echo denied"]])?["behavior"]
          as? String == "deny")
      precondition(
        hook(["tool_name": "Bash", "tool_input": ["command": "echo permitted"]])?["behavior"]
          as? String == "allow")
      let rule: Packet = [
        "type": "addRules", "behavior": "allow", "destination": "localSettings",
        "rules": [["toolName": "mcp__files__move"]],
      ]
      let always = hook([
        "tool_name": "mcp__files__move", "tool_input": ["to": "a"],
        "permission_suggestions": [rule, ["type": "setMode", "mode": "bypassPermissions"]],
      ])
      let saved = always?["updatedPermissions"] as! [Packet]
      let folder: Packet = [
        "type": "addDirectories", "directories": ["/repo"], "destination": "session",
      ]
      precondition(HookRequest.describe(folder) == "/repo klasörüne erişim")
      precondition(HookRequest.describe(["type": "setMode", "mode": "acceptEdits"]) != nil)
      precondition(saved.count == 1 && NSDictionary(dictionary: saved[0]).isEqual(to: rule))
      let options = ["Rust", "Swift", "Go"].map { ["label": $0, "description": ""] }
      let asked = hook([
        "tool_name": "AskUserQuestion",
        "tool_input": [
          "questions": [["question": "Dil?", "header": "Dil", "multiSelect": true, "options": options]]
        ],
      ])
      precondition(asked?["behavior"] as? String == "allow")
      precondition(hook(["tool_name": "Write", "tool_input": ["file_path": "/tmp/a"]]) == nil)
      DispatchQueue.main.async {
        print("Claude hook allow, deny, always, question and terminal OK")
        precondition(ui.pending.isEmpty)
        ui.hookTest = nil
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        let file = dir.appendingPathComponent("proof.txt")
        let auto = env["OFFICE_AUTO_LIVE"] == "1"
        let chat = Chats.shared
        precondition(!chat.automatic(dir))
        chat.setAutomatic(true, for: dir)
        precondition(Chats().automatic(dir) && !chat.automatic(dir.deletingLastPathComponent()))
        chat.setAutomatic(auto, for: dir)
        precondition(Chats().automatic(dir) == auto)
        chat.project = dir
        chat.fullRoot = dir.resolvingSymlinksInPath().standardizedFileURL.path
        precondition(chat.mode(for: dir) == .full && Chats().mode(for: dir) != .full)
        precondition(chat.mode(for: nil) == .manual)
        precondition(
          ProjectMode.full.policy == "never" && ProjectMode.full.sandbox == "danger-full-access")
        precondition(ProjectMode.full.claudeOptions == ["--permission-mode", "bypassPermissions"])
        chat.project = nil
        precondition(chat.mode(for: dir) == (auto ? .automatic : .manual))
        print("Full Access mode mapping and reset, manual and project-scoped auto OK")
        guard env["OFFICE_APPROVAL_LIVE"] == "1" else {
          chat.setAutomatic(false, for: dir)
          try? FileManager.default.removeItem(at: dir)
          done()
          return
        }
        var asked = false
        var allowed = false
        let command = "printf office_verified > proof.txt"
        ui.test = { id, _, details in
          asked = true
          print("Codex request", details)
          let cmd = String(details.split(separator: "\n").first ?? "")
          let safe = [command, "/bin/zsh -lc '" + command + "'", "/bin/bash -lc '" + command + "'"]
            .contains(cmd)
          allowed = !auto && safe && !FileManager.default.fileExists(atPath: file.path)
          ui.resolve(id, allowed)
        }
        Chats.shared.launch(
          "Follow the requested command exactly.",
          "Use the shell to run this exact command once: " + command
            + ". Do not use apply_patch. After execution respond with DONE. If denied do not retry.",
          engine: "Codex", root: dir, access: .edit
        ) { result in
          print("Codex finished", result)
          precondition(
            (auto ? !asked : allowed) && (try? String(contentsOf: file)) == "office_verified")
          precondition((try? result.get())?.contains("DONE") == true)
          print(auto ? "Live Codex auto OK without prompts" : "Live Codex resumed OK")
          chat.setAutomatic(false, for: dir)
          ui.test = nil
          try? FileManager.default.removeItem(at: dir)
          done()
        }
      }
    }
  }
#endif
