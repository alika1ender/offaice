import Foundation

typealias Packet = [String: Any]

final class Interactive {
  let p: Process
  let writer: FileHandle
  let reader: FileHandle
  let codex: Bool
  let mode: ProjectMode
  let effort: Effort
  let folder, owner, name: String
  let finish: (Result<String, Error>) -> Void
  var closed = false
  var text = ""
  var inputTokens = 0, outputTokens = 0
  var requests = [String: String]()
  var changes = [String: String]()
  init(
    _ p: Process, _ input: Pipe, _ out: Pipe, _ codex: Bool, _ owner: String, _ name: String,
    _ mode: ProjectMode, _ effort: Effort,
    _ finish: @escaping (Result<String, Error>) -> Void
  ) {
    self.p = p
    self.writer = input.fileHandleForWriting
    self.reader = out.fileHandleForReading
    self.codex = codex
    self.mode = mode
    self.effort = effort
    self.folder = p.currentDirectoryURL!.path
    self.owner = owner
    self.name = name
    self.finish = finish
  }
  func send(_ packet: Packet) {
    guard !closed else { return }
    do {
      var data = try JSONSerialization.data(withJSONObject: packet)
      data.append(10)
      try writer.write(contentsOf: data)
    } catch { end(error.localizedDescription) }
  }
  func end(_ problem: String? = nil) {
    guard !closed else { return }
    closed = true
    Office.shared.record(owner, inputTokens, outputTokens)
    for id in requests.values { Approvals.shared.resolve(id) }
    try? writer.close()
    if p.isRunning { p.terminate() }
    if let problem {
      finish(
        .failure(
          NSError(
            domain: "PixelOffice", code: 1,
            userInfo: [NSLocalizedDescriptionKey: String(problem.prefix(600))])))
    } else {
      finish(.success(text))
    }
  }
  func start(_ prompt: String) {
    DispatchQueue.global().async {
      var buffer = Data()
      while true {
        let chunk = self.reader.availableData
        if chunk.isEmpty { break }
        buffer.append(chunk)
        while let i = buffer.firstIndex(of: 10) {
          let line = buffer[..<i]
          buffer.removeSubrange(...i)
          if let obj = (try? JSONSerialization.jsonObject(with: line)) as? Packet {
            DispatchQueue.main.async { self.receive(obj, prompt) }
          }
        }
      }
      DispatchQueue.main.async { self.end("Ajan bağlantısı kapandı. Oturumu kontrol et.") }
    }
    if codex {
      send([
        "id": 1, "method": "initialize",
        "params": [
          "clientInfo": [
            "name": "pixel_office",
            "version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
              as? String ?? "1.0.0",
          ]
        ],
      ])
    } else {
      send(["type": "user", "message": ["role": "user", "content": prompt]])
    }
  }
  func ask(
    _ key: String, _ path: String, _ detail: String, scope: String = "Yalnızca bu istek için",
    _ reply: @escaping (Bool) -> Void
  ) {
    let id = UUID().uuidString
    requests[key] = id
    Approvals.shared.ask(
      id, owner, name + (codex ? " · Codex" : " · Claude Code"), path, detail, scope: scope
    ) {
      yes in
      guard self.requests.removeValue(forKey: key) == id else { return }
      reply(yes)
    }
  }
  func receive(_ obj: Packet, _ prompt: String) {
    guard !closed else { return }
    if !codex {
      let key = obj["request_id"] as? String ?? ""
      switch obj["type"] as? String {
      case "assistant":
        if let message = obj["message"] as? Packet, let parts = message["content"] as? [Packet],
          let tool = parts.last(where: { $0["type"] as? String == "tool_use" })?["name"] as? String
        {
          Office.shared.toolChanged(owner, tool)
        }
      case "user": Office.shared.toolChanged(owner, nil)
      case "control_request":
        let req = obj["request"] as? Packet ?? [:]
        let input = req["input"] as? Packet ?? [:]
        let answer: (Bool) -> Void = { yes in
          let decision: Packet =
            yes
            ? ["behavior": "allow", "updatedInput": input]
            : ["behavior": "deny", "message": "User declined. Do not retry."]
          self.send([
            "type": "control_response",
            "response": ["subtype": "success", "request_id": key, "response": decision],
          ])
        }
        guard req["subtype"] as? String == "can_use_tool", req["tool_name"] as? String == "Bash",
          let cmd = input["command"] as? String
        else {
          answer(false)
          return
        }
        ask(key, folder, cmd, answer)
      case "control_cancel_request":
        if let id = requests.removeValue(forKey: key) { Approvals.shared.resolve(id) }
      case "result":
        if let usage = obj["usage"] as? Packet {
          inputTokens = promptTokens(usage)
          outputTokens = usage["output_tokens"] as? Int ?? 0
        }
        text = obj["result"] as? String ?? ""
        end(
          obj["is_error"] as? Bool == true || text.isEmpty
            ? (text.isEmpty ? "Claude yanıt vermedi." : text) : nil)
      default: break
      }
      return
    }
    let params = obj["params"] as? Packet ?? [:]
    if let method = obj["method"] as? String {
      if let id = obj["id"] {
        let key = String(describing: id)
        let detail: String
        switch method {
        case "item/permissions/requestApproval":
          let permissions = (params["permissions"] as? Packet ?? [:]).filter {
            !($0.value is NSNull)
          }
          let bytes = try? JSONSerialization.data(
            withJSONObject: permissions, options: [.prettyPrinted, .withoutEscapingSlashes])
          let reason = params["reason"] as? String ?? ""
          let description = String(data: bytes ?? Data(), encoding: .utf8) ?? ""
          ask(
            key, params["cwd"] as? String ?? folder,
            "Ek erişim · Bu turun sonuna kadar\n" + description + "\n" + reason,
            scope: "Bu tur için"
          ) { yes in
            let result: Packet = ["permissions": yes ? permissions : Packet(), "scope": "turn"]
            self.send(["id": id, "result": result])
          }
          return
        case "item/commandExecution/requestApproval":
          guard let cmd = params["command"] as? String, !cmd.isEmpty else {
            send(["id": id, "result": ["decision": "decline"]])
            return
          }
          detail = cmd
        case "item/fileChange/requestApproval":
          guard params["grantRoot"] as? String == nil,
            let diff = changes[params["itemId"] as? String ?? ""]
          else {
            send(["id": id, "result": ["decision": "decline"]])
            return
          }
          detail = diff
        default:
          send(["id": id, "error": ["code": -32601, "message": "Unsupported request"]])
          return
        }
        let reason = params["reason"] as? String ?? ""
        ask(key, params["cwd"] as? String ?? folder, detail + "\n\n" + reason) { yes in
          self.send(["id": id, "result": ["decision": yes ? "accept" : "decline"]])
        }
        return
      }
      switch method {
      case "thread/tokenUsage/updated":
        if let usage = params["tokenUsage"] as? Packet, let total = usage["total"] as? Packet {
          inputTokens = total["inputTokens"] as? Int ?? 0
          outputTokens = total["outputTokens"] as? Int ?? 0
        }
      case "item/started", "item/completed":
        guard let item = params["item"] as? Packet else { return }
        if let type = item["type"] as? String,
          let name = [
            "commandExecution": "Shell", "fileChange": "Edit", "webSearch": "Search",
            "mcpToolCall": "MCP",
          ][type]
        {
          Office.shared.toolChanged(owner, method == "item/started" ? name : nil)
        }
        if item["type"] as? String == "fileChange", let id = item["id"] as? String,
          let list = item["changes"] as? [Packet]
        {
          changes[id] = list.map {
            ($0["path"] as? String ?? "") + "\n" + ($0["diff"] as? String ?? "")
          }.joined(separator: "\n")
        }
        if method == "item/completed", item["type"] as? String == "agentMessage" {
          text = item["text"] as? String ?? ""
        }
      case "serverRequest/resolved":
        if let key = params["requestId"],
          let id = requests.removeValue(forKey: String(describing: key))
        {
          Approvals.shared.resolve(id)
        }
      case "turn/completed":
        let turn = params["turn"] as? Packet ?? [:]
        if turn["status"] as? String == "completed" && !text.isEmpty {
          end()
        } else {
          end((turn["error"] as? Packet)?["message"] as? String ?? "Codex görevi tamamlanamadı.")
        }
      default: break
      }
      return
    }
    if let error = obj["error"] as? Packet {
      end(error["message"] as? String ?? "Codex bağlantı hatası")
      return
    }
    switch obj["id"] as? Int {
    case 1:
      send(["method": "initialized"])
      let settings: Packet = [
        "cwd": folder, "approvalPolicy": mode.policy,
        "approvalsReviewer": "user",
        "sandbox": mode.sandbox, "ephemeral": true,
      ]
      send(["id": 2, "method": "thread/start", "params": settings])
    case 2:
      guard let thread = (obj["result"] as? Packet)?["thread"] as? Packet,
        let id = thread["id"] as? String
      else {
        end("Codex oturumu açılamadı.")
        return
      }
      var args: Packet = ["threadId": id, "input": [["type": "text", "text": prompt]]]
      if effort != .standard { args["effort"] = effort == .max ? "xhigh" : effort.rawValue }
      send(["id": 3, "method": "turn/start", "params": args])
    default: break
    }
  }
}

struct CommandReply {
  var text = ""
  var input = 0, output = 0
  init(_ data: Data, codex: Bool) {
    let events: [Packet]
    if codex {
      events = data.split(separator: 10).compactMap {
        (try? JSONSerialization.jsonObject(with: $0)) as? Packet
      }
    } else if let obj = (try? JSONSerialization.jsonObject(with: data)) as? Packet {
      events = [obj]
    } else {
      text = String(data: data, encoding: .utf8) ?? ""
      return
    }
    for event in events {
      if !codex { text = event["result"] as? String ?? "" }
      if let item = event["item"] as? Packet, item["type"] as? String == "agent_message",
        let message = item["text"] as? String
      {
        text = message
      }
      if let usage = event["usage"] as? Packet {
        input = promptTokens(usage)
        output = usage["output_tokens"] as? Int ?? 0
      }
    }
  }
}
/// Claude counts cached input apart from `input_tokens`.
func promptTokens(_ usage: Packet) -> Int {
  ["input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens"].reduce(0) {
    $0 + (usage[$1] as? Int ?? 0)
  }
}
