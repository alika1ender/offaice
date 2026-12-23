#if TESTING
  import SwiftUI
  import SpriteKit

  func studioTest(
    _ app: AppDelegate, _ capture: @escaping (String) -> Void, _ done: @escaping () -> Void
  ) {
    let c = Chats.shared
    let o = app.office
    let root = Skills.home
    protocolTest()
    precondition(root.path == ProcessInfo.processInfo.environment["OFFICE_TEST_ROOT"])
    let fm = FileManager.default
    let a = root.appendingPathComponent("Sunroom")
    let b = root.appendingPathComponent("Mobile/Sunroom")
    let source = root.appendingPathComponent(".agents/skills/apple-design")
    for dir in [a, b, source] {
      try! fm.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    try! "Fixture Apple skill.".write(
      to: source.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)
    c.catalog = Skills.discover()
    precondition(c.catalog.filter { $0.id == "apple-design" }.count == 1)
    precondition(c.catalog.first { $0.id == "apple-design" }?.path != nil)
    precondition(Set(Specialty.all.map(\.id)).count == 16)
    precondition((try? Skills.prompt(["unknown"], from: c.catalog)) == nil)
    let large = Skill("large", "Large", String(repeating: "z", count: 210 * 1024))
    precondition((try? Skills.prompt(["large", "large"], from: [large])) == nil)
    let transient = source.appendingPathComponent("missing.md")
    precondition((try? Skills.read(Skill("missing", "Missing", "", path: transient.path))) == nil)
    for spec in Specialty.all {
      let p = Persona.preset(spec.id)
      precondition(spec.id == "Custom" || !p.selectedSkills.isEmpty && !p.instructions.isEmpty)
      precondition(p.selectedSkills.allSatisfy { id in c.catalog.contains { $0.id == id } })
      precondition(Art.portrait(p.appearance).width == 43)
    }
    precondition(Effort.high.cli(codex: true).last == "model_reasoning_effort=\"high\"")
    precondition(Effort.xhigh.cli(codex: false) == ["--effort", "xhigh"])
    precondition(
      !Effort.levels(for: "Codex").contains(.max) && Effort.levels(for: "Claude").contains(.max))
    let old =
      #"{"profiles":[{"id":"lead","name":"A","role":"Orchestrator","parent":"","instructions":"one"},{"id":"worker","name":"B","role":"Frontend","parent":"lead","instructions":"two","engine":"Codex"}],"rooms":{"team:lead|worker":[{"author":"A","time":"2026","body":"old statement"}]},"members":["lead","worker"]}"#
    try! old.write(to: c.file, atomically: true, encoding: .utf8)
    let migrated = Chats()
    precondition(
      migrated.activeTeam?.members.count == 2
        && migrated.pastRooms.contains { $0.id == "team:lead|worker" })
    precondition(migrated.archive.rooms["team:lead|worker"]?.first?.body == "old statement")
    migrated.save()
    precondition(Chats().activeTeam?.id == migrated.activeTeam?.id)
    c.archive = Archive()
    c.project = nil
    c.drafts = [:]
    c.createPreset(TeamPreset.choices[0], engine: "Codex")
    let studio = c.activeTeam!
    let face = studio.members[1]
    let skill = Skill("personal." + UUID().uuidString, "Tipografi", "Fixture custom vocabulary.")
    c.installSkill(skill)
    var designer = c.profile(face)!
    precondition(designer.selectedSkills.contains("design-taste-frontend"))
    designer.skills?.append(skill.id)
    designer.engine = "Claude"
    c.upsert(designer)
    precondition(c.isGroup)
    c.selected = face
    precondition(c.saveTemplate(designer, as: "Özel tasarım"))
    precondition(!c.saveTemplate(designer, as: " Özel tasarım  "))
    let fresh = Chats()
    let template = fresh.templates.first!
    precondition(template.id != designer.id && template.parent.isEmpty)
    var other = Persona.preset("QA", name: "Example")
    other.parent = studio.leader
    let identity = other.id
    other.applyTemplate(template)
    precondition(other.id == identity && other.name == "Example" && other.parent == studio.leader)
    precondition(
      other.provider == "Claude" && other.role == "Design"
        && other.selectedSkills == designer.selectedSkills
        && other.appearance == designer.appearance && other.level == designer.level)
    c.updateEffort(.high, for: designer)
    precondition(Chats().profile(face)?.level == .high)
    var observed = false
    c.runner = { system, prompt in
      precondition(
        system.contains("Tasarım") && prompt.contains("Fixture custom vocabulary.")
          && prompt.contains("Fixture Apple skill."))
      observed = true
      return "Test complete."
    }
    c.drafts[c.room] = "Test the loaded guidance."
    c.send()
    precondition(observed)
    let directRoom = c.room
    c.openProject(a)
    precondition(c.room != directRoom)
    c.useTeam(studio)
    let aKey = c.room
    c.registerRoom(aKey)
    c.archive.rooms[aKey] = [ChatLine("Sen", "one")]
    c.drafts[aKey] = "Private draft A"
    c.setAutomatic(true, for: a)
    c.fullRoot = a.projectPath
    c.openProject(b)
    precondition(
      c.room != aKey && c.mode(for: b) == .manual && c.fullRoot == nil && c.drafts[c.room] == nil)
    c.createPreset(TeamPreset.choices[1], engine: "Claude")
    let apple = c.activeTeam!
    let bKey = c.room
    precondition(apple.id != studio.id)
    c.openProject(a)
    precondition(c.activeTeam?.id == studio.id && c.room == aKey && c.mode(for: a) == .automatic)
    precondition(
      c.archive.rooms[c.room]?.last?.body == "one" && c.drafts[c.room] == "Private draft A")
    c.openProject(b)
    precondition(c.activeTeam?.id == apple.id && c.room == bKey)
    precondition(Chats().directory.assignments[b.projectPath] == apple.id)
    c.unlinkProject()
    precondition(
      c.activeTeam == nil && c.directory.assignments[b.projectPath] == nil
        && c.project?.projectPath == b.projectPath)
    c.openProject(a)
    precondition(c.activeTeam?.id == studio.id)
    c.openProject(b)
    precondition(c.activeTeam == nil && c.directory.assignments[b.projectPath] == nil)
    c.useTeam(apple)
    precondition(c.activeTeam == apple)
    c.deleteTeam(apple.id)
    precondition(c.directory.assignments[b.projectPath] == nil && c.teams.count == 1)
    precondition(c.profile(apple.leader) != nil)
    c.deleteSkill(skill.id)
    precondition(!Chats().templates.first!.selectedSkills.contains(skill.id))
    c.removeTemplate(template.id)
    precondition(Chats().templates.isEmpty && Chats().profile(face)?.role == "Design")
    print("Template identity, reuse, cleanup and explicit project unlink OK")
    precondition(c.profile(face)?.selectedSkills.contains(skill.id) == false)
    let duplicate = OfficeTeam(name: studio.name, leader: studio.leader, members: studio.members)
    precondition(c.validateTeam(duplicate) != nil)
    let team = OfficeTeam(name: "Karma", leader: face, members: [studio.members[2], face])
    precondition(c.storeTeam(team, folder: b))
    precondition(c.archive.members.first == face && c.leaderID == face)
    c.remove(face)
    precondition(
      c.teams.count == 1 && c.activeTeam == nil && c.directory.assignments[b.projectPath] == nil)
    precondition(c.realArchiveCanReloadForTest())
    print("Migration, skills, effort, custom team leader, project isolation and deletion OK")
    c.archive = Archive()
    c.project = nil
    c.budgetFixture()
    c.createPreset(TeamPreset.choices[0], engine: "Codex")
    let t = c.activeTeam!
    for i in [1, 3] { c.archive.profiles[i].engine = "Claude" }
    c.archive.profiles[4].avatar = 7
    c.openProject(a, preferTeam: true)
    c.setAutomatic(true, for: a)
    c.syncRoster(reset: true)
    precondition(o.teamOnly && o.agents.count == 5)
    c.runner = nil
    c.drafts = [:]
    o.showNames = false
    c.show(Chats.group)
    let w = c.window!
    func later(_ action: @escaping () -> Void) {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.55, execute: action)
    }
    func take(_ name: String, _ window: NSWindow) {
      let v = window.contentView!
      v.layoutSubtreeIfNeeded()
      let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
      v.cacheDisplay(in: v.bounds, to: rep)
      try! rep.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: "build/" + name + ".png"))
      print("Captured", name, v.bounds.size)
    }
    func settle() {
      let clock = CACurrentMediaTime()
      for t in 0...90 { o.scene.update(clock + Double(t) * 0.05) }
    }
    settle()
    later {
      take("team-chat", w)
      capture("studio")
      c.editing = c.profile(t.members[1])
      later {
        guard let sheet = w.attachedSheet else { fatalError("Agent editor did not appear") }
        take("editor", sheet)
        c.editing = nil
        later {
          c.editingTeam = t
          later {
            guard let sheet = w.attachedSheet else { fatalError("Team editor did not appear") }
            take("team", sheet)
            c.editingTeam = nil
            c.speaking = t.members[1]
            o.toolChanged(t.members[1], "Edit")
            settle()
            later {
              capture("working")
              c.speaking = nil
              o.dark = true
              o.showNames = true
              settle()
              later {
                capture("evening")
                o.dark = false
                o.showNames = false
                app.window.setContentSize(NSSize(width: 800, height: 470))
                w.setContentSize(NSSize(width: 840, height: 540))
                later {
                  capture("narrow")
                  take("small-chat", w)
                  o.sheet = .settings
                  later {
                    guard let panel = app.window.attachedSheet else {
                      fatalError("Settings sheet missing")
                    }
                    take("accounts", panel)
                    o.sheet = nil
                    o.dark = false
                    officePreview(o)
                    print("Studio, character, team and compact UI OK")
                    done()
                  }
                }
              }
            }
          }
        }
      }
    }
  }
  extension Chats {
    fileprivate func realArchiveCanReloadForTest() -> Bool {
      let loaded = Chats()
      return !loaded.readOnly && loaded.teams == teams
        && loaded.archive.rooms.keys == archive.rooms.keys
    }
    fileprivate func budgetFixture() { Office.shared.usage.removeAll() }
  }
#endif
