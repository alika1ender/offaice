import SwiftUI

struct OfficeTeam: Codable, Identifiable, Equatable {
  var id = UUID().uuidString
  var name = ""
  var leader = ""
  var members = [String]()
  var icon = "person.3.fill"
  var ordered: [String] {
    guard members.contains(leader) else { return members }
    return [leader] + members.filter { $0 != leader }
  }
}
struct RoomRecord: Codable, Identifiable {
  let id: String
  let title: String
  let folder: String?
}
struct TeamDirectory: Codable {
  var groups: [OfficeTeam] = []
  var assignments: [String: String] = [:]
  var recent: [String] = []
  var active: String?
  var skills: [Skill] = []
  var templates: [Persona]?
  var records: [String: RoomRecord] = [:]
}
struct TeamPreset: Identifiable {
  let id: String
  let icon: String
  let roles: [String]
  static let choices: [TeamPreset] = [
    .init(
      id: "Ürün stüdyosu", icon: "paintpalette.fill",
      roles: ["Orchestrator", "Design", "Frontend", "Backend", "QA"]),
    .init(
      id: "Apple atölyesi", icon: "laptopcomputer",
      roles: ["Orchestrator", "Design", "iOS / macOS", "Rust", "QA"]),
    .init(
      id: "Platform", icon: "server.rack",
      roles: ["Orchestrator", "Backend", "Database", "DevOps", "Security", "Code reviewer"]),
    .init(
      id: "Yazılım ekibi", icon: "chevron.left.forwardslash.chevron.right",
      roles: ["Orchestrator", "Frontend", "Backend", "QA", "Code reviewer"]),
  ]
}
extension URL {
  var projectPath: String { resolvingSymlinksInPath().standardizedFileURL.path }
}
extension Chats {
  var directory: TeamDirectory {
    get { archive.directory ?? TeamDirectory() }
    set { archive.directory = newValue }
  }
  var teams: [OfficeTeam] { directory.groups }
  var activeTeam: OfficeTeam? { teams.first { $0.id == directory.active } }
  var skillList: [Skill] { directory.skills + catalog }
  var templates: [Persona] { directory.templates ?? [] }

  @discardableResult func saveTemplate(_ source: Persona, as title: String) -> Bool {
    let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !readOnly, busy.isEmpty, !name.isEmpty,
      !source.instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      source.selectedSkills.allSatisfy({ id in skillList.contains { $0.id == id } }),
      !templates.contains(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame })
    else { return false }
    var snapshot = source
    snapshot.id = UUID().uuidString
    snapshot.parent = ""
    snapshot.name = name
    directory.templates = templates + [snapshot]
    save()
    return true
  }
  func removeTemplate(_ id: String) {
    guard !readOnly, busy.isEmpty else { return }
    directory.templates?.removeAll { $0.id == id }
    save()
  }
  var leaderID: String? {
    activeTeam?.leader ?? archive.members.first { profile($0)?.role == "Orchestrator" }
  }
  func skills(for p: Persona) -> [Skill] {
    p.selectedSkills.compactMap { id in skillList.first { $0.id == id } }
  }
  func installSkill(_ item: Skill) {
    guard item.custom, !readOnly, busy.isEmpty else { return }
    if let i = directory.skills.firstIndex(where: { $0.id == item.id }) {
      directory.skills[i] = item
    } else {
      directory.skills.append(item)
    }
    save()
  }
  func deleteSkill(_ id: String) {
    guard !readOnly, busy.isEmpty else { return }
    guard directory.skills.contains(where: { $0.id == id }) else { return }
    directory.skills.removeAll { $0.id == id }
    directory.templates = templates.map { value in
      var copy = value
      copy.skills?.removeAll { $0 == id }
      return copy
    }
    for i in archive.profiles.indices { archive.profiles[i].skills?.removeAll { $0 == id } }
    save()
  }
  func validateTeam(_ team: OfficeTeam) -> String? {
    let name = team.name.trimmingCharacters(in: .whitespacesAndNewlines)
    if name.isEmpty { return "Bir takım adı yaz." }
    if teams.contains(where: {
      $0.id != team.id && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
    }) {
      return "Bu ad başka bir takımda kullanılıyor."
    }
    guard team.members.count >= 2, Set(team.members).count == team.members.count else {
      return "En az iki farklı ajan seç."
    }
    guard team.members.allSatisfy({ profile($0) != nil }) else {
      return "Takımdaki bir ajan artık mevcut değil."
    }
    if !team.members.contains(team.leader) { return "Görevleri dağıtacak bir lider seç." }
    return nil
  }
  func registerRoom(_ key: String) {
    let title =
      isGroup
      ? activeTeam?.name ?? archive.members.map(name).joined(separator: ", ") : name(selected)
    directory.records[key] = RoomRecord(id: key, title: title, folder: project?.projectPath)
  }
  var pastRooms: [RoomRecord] {
    archive.rooms.keys.filter { key in
      key != room && archive.rooms[key]?.isEmpty == false
        && (key.hasPrefix("project:") || key.hasPrefix("team:") || key.hasPrefix("group:")
          || (profile(key) == nil && log(key) == nil))
    }.map { key in
      if let r = directory.records[key] { return r }
      let title =
        key.hasPrefix("team:")
        ? key.dropFirst(5).split(separator: "|").map { name(String($0)) }.joined(separator: ", ")
        : name(key)
      return RoomRecord(id: key, title: title, folder: nil)
    }.sorted { (archive.rooms[$0.id]?.last?.time ?? "") > (archive.rooms[$1.id]?.last?.time ?? "") }
  }
  func syncRoster(reset: Bool = false) {
    let o = Office.shared
    o.profiles = archive.profiles
    if o.team?.id != activeTeam?.id { o.teamOnly = activeTeam != nil }
    o.team = activeTeam
    o.projectName = project?.lastPathComponent
    if reset {
      o.selected = nil
      o.floor = 0
    }
    o.sync(reset: reset)
  }
  func restoreDirectory() {
    if archive.directory == nil {
      // Existing rooms keep their original keys. Create a reusable roster without rewriting history.
      archive.directory = TeamDirectory()
      let ids = archive.members.filter { profile($0) != nil }
      if ids.count >= 2, ids.count == archive.members.count, Set(ids).count == ids.count,
        let lead = ids.first(where: { profile($0)?.role == "Orchestrator" })
      {
        let group = OfficeTeam(name: "İlk takım", leader: lead, members: ids)
        directory.groups.append(group)
        directory.active = group.id
      }
    }
    if let t = activeTeam { archive.members = t.ordered }
  }
  func openProject(_ url: URL?, preferTeam: Bool = false) {
    guard busy.isEmpty else { return }
    let old = project?.projectPath
    if let url {
      guard (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
        issue = "Proje klasörü bulunamadı. Klasörü yeniden seç."
        return
      }
      let path = url.projectPath
      project = URL(fileURLWithPath: path, isDirectory: true)
      let known = directory.recent.contains(path)
      directory.recent.removeAll { $0 == path }
      directory.recent.insert(path, at: 0)
      if let id = directory.assignments[path], let t = teams.first(where: { $0.id == id }) {
        directory.active = t.id
        archive.members = t.ordered
        Office.shared.teamOnly = true
      } else if !known, let t = activeTeam, isGroup || preferTeam {
        directory.assignments[path] = t.id
      } else if old != path && activeTeam != nil {
        directory.active = nil
        archive.members = []
      }
    } else {
      project = nil
    }
    if preferTeam { selected = Self.group }
    issue = ""
    if old != project?.projectPath { fullRoot = nil }
    syncRoster(reset: true)
    save()
  }
  func unlinkProject() {
    guard busy.isEmpty, !readOnly, let path = project?.projectPath else { return }
    directory.assignments[path] = nil
    directory.active = nil
    archive.members = []
    syncRoster(reset: true)
    save()
  }
  func forgetProject(_ path: String) {
    guard busy.isEmpty else { return }
    directory.recent.removeAll { $0 == path }
    directory.assignments[path] = nil
    archive.automaticProjects?.remove(path)
    if project?.projectPath == path { openProject(nil) } else { save() }
  }
  func selectRoster(_ ids: [String], team: OfficeTeam? = nil) {
    guard busy.isEmpty else { return }
    archive.members = ids
    directory.active = team?.id
    if let team {
      Office.shared.teamOnly = true
      if let path = project?.projectPath { directory.assignments[path] = team.id }
    }
    selected = Self.group
    issue = ""
    if Office.shared.demo { Office.shared.toggleDemo() }
    syncRoster(reset: true)
    save()
  }
  func useTeam(_ team: OfficeTeam) {
    if let problem = validateTeam(team) {
      issue = problem
      return
    }
    selectRoster(team.ordered, team: team)
  }
  @discardableResult func storeTeam(_ team: OfficeTeam, folder: URL? = nil) -> Bool {
    guard busy.isEmpty, !readOnly else { return false }
    if let problem = validateTeam(team) {
      issue = problem
      return false
    }
    var t = team
    t.name = t.name.trimmingCharacters(in: .whitespacesAndNewlines)
    t.members = t.ordered
    if let folder {
      guard (try? folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
        issue = "Proje klasörü bulunamadı."
        return false
      }
      let path = folder.projectPath
      project = URL(fileURLWithPath: path, isDirectory: true)
      directory.recent.removeAll { $0 == path }
      directory.recent.insert(path, at: 0)
    }
    if let i = teams.firstIndex(where: { $0.id == t.id }) {
      directory.groups[i] = t
    } else {
      directory.groups.append(t)
    }
    useTeam(t)
    return true
  }
  func deleteTeam(_ id: String) {
    guard busy.isEmpty, !readOnly else { return }
    if directory.active == id {
      directory.active = nil
      archive.members = []
      selected = Self.group
    }
    directory.groups.removeAll { $0.id == id }
    directory.assignments = directory.assignments.filter { $0.value != id }
    syncRoster(reset: true)
    save()
  }
  func draftTeam() -> OfficeTeam {
    let ids = archive.members.filter { profile($0) != nil }
    return OfficeTeam(
      leader: ids.first { profile($0)?.role == "Orchestrator" } ?? ids.first ?? "", members: ids)
  }
  func unique(_ title: String, _ names: [String]) -> String {
    var result = title
    var n = 1
    while names.contains(where: { $0.localizedCaseInsensitiveCompare(result) == .orderedSame }) {
      n += 1
      result = "\(title) \(n)"
    }
    return result
  }
  func createPreset(_ preset: TeamPreset, engine: String) {
    guard !readOnly, busy.isEmpty else { return }
    let title = unique(preset.id, teams.map(\.name))
    var team = OfficeTeam(name: title, icon: preset.icon)
    for role in preset.roles {
      let spec = Specialty.find(role)
      let base = Portrait.names[spec.avatar]
      var p = Persona.preset(role, engine: engine, name: unique(base, archive.profiles.map(\.name)))
      p.parent = team.leader
      if role == "Orchestrator" { team.leader = p.id }
      team.members.append(p.id)
      archive.profiles.append(p)
    }
    storeTeam(team)
  }
  func addAgent(_ role: String = "Design", parent: String = "") {
    guard busy.isEmpty else { return }
    show()
    var agent = Persona.preset(role, engine: profile(parent)?.provider ?? "Codex")
    agent.parent = parent
    editing = agent
  }
  func newTeam() {
    guard busy.isEmpty else { return }
    show()
    editingTeam = activeTeam == nil ? draftTeam() : OfficeTeam()
  }
  func updateEffort(_ level: Effort, for agent: Persona) {
    guard busy.isEmpty, !readOnly,
      let i = archive.profiles.firstIndex(where: { $0.id == agent.id }),
      Effort.levels(for: agent.provider).contains(level)
    else { return }
    archive.profiles[i].effort = level
    syncRoster()
    save()
  }
}
