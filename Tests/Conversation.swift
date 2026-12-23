#if TESTING
  import SwiftUI
  func chatTest(_ done: @escaping () -> Void) {
    let c = Chats.shared
    c.archive = Archive()
    var lead = Persona()
    lead.name = "Ada"
    lead.role = "Orchestrator"
    lead.instructions = "Coordinate"
    var dev = Persona()
    dev.name = "Deniz"
    dev.parent = lead.id
    dev.instructions = "Implement"
    var qa = Persona()
    qa.name = "Ece"
    qa.role = "QA"
    qa.instructions = "Test"
    qa.parent = lead.id
    for p in [lead, dev, qa] { c.upsert(p) }
    c.team(lead.id)
    var turns = 0
    c.runner = { system, input in
      if turns > 0 { precondition(input.contains("answer-\(turns)")) }
      turns += 1
      return "answer-\(turns)"
    }
    c.drafts[c.room] = "Review a proposed change"
    c.send()
    precondition(
      turns == 4 && c.archive.rooms[c.room]?.map(\.author) == ["Sen", "Ada", "Deniz", "Ece", "Ada"])
    precondition(Chats().archive.rooms[c.room]?.count == 5)
    c.show(lead.id)
    c.drafts[c.room] = "Direct"
    turns = 0
    c.send()
    precondition(turns == 1 && c.archive.rooms[c.room]?.count == 2)
    c.selected = Chats.group
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
      precondition(c.history.contains { $0.id == "test" })
      let container = c.window!.contentView!
      let bitmap = container.bitmapImageRepForCachingDisplay(in: container.bounds)!
      container.cacheDisplay(in: container.bounds, to: bitmap)
      try! bitmap.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: "build/chat.png"))
      print("Group, direct, archive, role delegation and history OK")
      guard ProcessInfo.processInfo.environment["OFFICE_TEAM_LIVE"] == "1"
      else {
        done()
        return
      }
      c.runner = nil
      let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      try! FileManager.default.createDirectory(at: temp, withIntermediateDirectories: false)
      let path = temp.path
      try! "# Pixel Office test fixture\n".write(
        to: temp.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
      let skill = Skill(
        "personal." + UUID().uuidString, "Office test marker",
        "When asked to write the test marker, append the exact line 'Office smoke OK' to README.md once. Do not include quotes."
      )
      c.installSkill(skill)
      for i in c.archive.profiles.indices {
        c.archive.profiles[i].engine = "Codex"
        c.archive.profiles[i].effort = i == 1 ? .medium : .low
      }
      c.archive.profiles[1].skills = [skill.id]
      c.setAutomatic(true, for: temp)
      let preset = OfficeTeam(
        name: "Small studio", leader: lead.id, members: [lead.id, dev.id, qa.id])
      precondition(c.storeTeam(preset, folder: temp))
      let teamRoom = c.room
      Approvals.shared.test = { id, _, _ in Approvals.shared.resolve(id, false) }
      let deadline = Date().addingTimeInterval(200)
      c.drafts[c.room] =
        "In this disposable project, assign Deniz to write the test marker from the assigned skill into README.md and assign Ece to run tail -n 1 README.md and report the exact output. Leader must read README.md afterward to verify. No other changes or tools needed. Each reply at most 25 words."
      c.send()
      func check() {
        if Date() > deadline {
          c.stop()
          fatalError("Timed out")
        }
        if !c.busy.isEmpty {
          DispatchQueue.main.asyncAfter(deadline: .now() + 1) { check() }
          return
        }
        print("Live", c.issue, c.archive.rooms[teamRoom]!.suffix(5).map { $0.body })
        precondition(
          c.issue.isEmpty && c.archive.rooms[teamRoom]!.last!.author.contains("İnceleme"))
        precondition(
          (try! String(contentsOfFile: path + "/README.md")).split(separator: "\n").last
            == "Office smoke OK")
        precondition(
          c.archive.rooms[teamRoom]!.contains {
            $0.author.contains("Ece") && $0.body.contains("Office smoke OK")
          })
        precondition([dev.id, lead.id, qa.id].allSatisfy { (Office.shared.usage[$0]?.0 ?? 0) > 0 })
        Approvals.shared.test = nil
        c.openProject(nil)
        print(
          "Codex named team with custom skill, different effort, QA tool, token usage and review OK"
        )
        done()
      }
      check()
    }
  }
#endif
