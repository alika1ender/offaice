#if TESTING
  import Foundation

  // Exercise the actual stdio encoders and request handlers, without executing a command.
  func protocolTest() {
    func decode(_ input: Pipe) -> [Packet] {
      input.fileHandleForReading.readDataToEndOfFile().split(separator: 10).map {
        try! JSONSerialization.jsonObject(with: $0) as! Packet
      }
    }
    for mode in ProjectMode.allCases {
      for e in Effort.levels(for: "Codex") {
        let input = Pipe()
        let p = Process()
        p.currentDirectoryURL = Skills.home
        let codex = Interactive(p, input, Pipe(), true, "protocol", "Example", mode, e) { _ in }
        codex.receive(["id": 1], "")
        codex.receive(["id": 2, "result": ["thread": ["id": "sample"]]], "Hello")
        codex.end()
        let messages = decode(input)
        precondition(messages.count == 3)
        let thread = messages[1]["params"] as! Packet
        precondition(thread["approvalPolicy"] as? String == mode.policy)
        precondition(thread["sandbox"] as? String == mode.sandbox)
        precondition(thread["ephemeral"] as? Bool == true)
        let turn = messages[2]["params"] as! Packet
        precondition((turn["effort"] as? String) == (e == .standard ? nil : e.rawValue))
      }
    }
    let chat = Chats.shared
    let office = Office.shared
    let approval = Approvals.shared
    for decision in [true, false] {
      let input = Pipe()
      let p = Process()
      p.currentDirectoryURL = Skills.home
      var answer = ""
      chat.speaking = "example"
      let claude = Interactive(p, input, Pipe(), false, "example", "Örnek", .manual, .high) {
        result in answer = (try? result.get()) ?? ""
      }
      let tool: Packet = ["type": "tool_use", "name": "Bash"]
      claude.receive(["type": "assistant", "message": ["content": [tool]]], "")
      precondition(office.currentTool == "Bash")
      approval.test = { id, _, command in
        precondition(command == "echo example" && office.pendingOwners.contains("example"))
        approval.resolve(id, decision)
      }
      let request: Packet = [
        "subtype": "can_use_tool", "tool_name": "Bash", "input": ["command": "echo example"],
      ]
      claude.receive(["type": "control_request", "request_id": "sample", "request": request], "")
      precondition(approval.pending.isEmpty)
      claude.receive(["type": "user"], "")
      precondition(office.currentTool == nil)
      claude.receive(
        ["type": "result", "result": "OK", "usage": ["input_tokens": 8, "output_tokens": 5]], "")
      precondition(
        answer == "OK" && claude.closed && claude.outputTokens == 5 && claude.inputTokens == 8)
      let messages = decode(input)
      precondition(messages.count == 1 && messages.first!["type"] as? String == "control_response")
      let response = messages[0]["response"] as! Packet
      precondition(response["request_id"] as? String == "sample")
      let payload = response["response"] as! Packet
      precondition(payload["behavior"] as? String == (decision ? "allow" : "deny"))
      chat.speaking = nil
      approval.test = nil
    }
    print(
      "Offline stdio · Codex all mode/effort combinations, Claude allow/deny, usage and continuation OK"
    )
  }
#endif
