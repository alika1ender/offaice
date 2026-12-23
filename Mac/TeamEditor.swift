import SwiftUI

struct StackFaces: View {
  let people: [Persona]
  var size: CGFloat = 27
  var limit = 4
  var body: some View {
    HStack(spacing: -size * 0.23) {
      ForEach(people.prefix(limit)) { p in
        Head(index: p.appearance, size: size)
          .overlay(
            RoundedRectangle(cornerRadius: size * 0.32).strokeBorder(Color.panel, lineWidth: 1.5)
          )
          .help(p.name)
      }
      if people.count > limit {
        Text("+\(people.count-limit)").font(.system(size: 10, weight: .bold))
          .frame(width: size, height: size).background(
            Color.line, in: RoundedRectangle(cornerRadius: size * 0.32))
      }
    }
  }
}
struct TeamBadge: View {
  let team: OfficeTeam
  var size: CGFloat = 36
  var body: some View {
    Image(systemName: team.icon).font(.system(size: size * 0.43, weight: .semibold))
      .foregroundStyle(Color.mintInk).frame(width: size, height: size)
      .background(Color.mintInk.opacity(0.105), in: RoundedRectangle(cornerRadius: 9))
  }
}

struct PresetMenu: View {
  @ObservedObject var chat: Chats
  var body: some View {
    ForEach(TeamPreset.choices) { preset in
      Menu {
        ForEach(["Codex", "Claude"], id: \.self) { engine in
          Button(engine + " · \(preset.roles.count) ajan") {
            chat.createPreset(preset, engine: engine)
          }
        }
      } label: {
        Label(preset.id, systemImage: preset.icon)
      }
    }
  }
}

struct ProjectTeamMenu: View {
  @ObservedObject var chat: Chats
  var linked: OfficeTeam? {
    guard let path = chat.project?.projectPath else { return nil }
    return chat.teams.first { $0.id == chat.directory.assignments[path] }
  }
  var body: some View {
    Menu {
      ForEach(chat.teams) { t in
        Button {
          chat.useTeam(t)
        } label: {
          Label(t.name, systemImage: t.id == linked?.id ? "checkmark" : t.icon)
        }
      }
      if !chat.teams.isEmpty { Divider() }
      Button("Takım kur…") { chat.newTeam() }
      Menu("Hazır takım") { PresetMenu(chat: chat) }
      if linked != nil {
        Divider()
        Button("Projenin takım bağlantısını kaldır") { chat.unlinkProject() }
      }
    } label: {
      Label(linked?.name ?? "Takım seç", systemImage: linked?.icon ?? "person.3")
        .lineLimit(1).truncationMode(.tail)
    }
    .help("Bu projeye takım ata ve takım sohbetini aç").disabled(!chat.busy.isEmpty)
  }
}

struct ProjectMenu: View {
  @ObservedObject var chat: Chats
  var compact = false
  var body: some View {
    Menu {
      Button("Yalnızca sohbet") { chat.openProject(nil) }
      Divider()
      if FileManager.default.fileExists(
        atPath: Chats.officeSource.appendingPathComponent("build.sh").path)
      {
        Button("offaice · kaynak kodu") { chat.openProject(Chats.officeSource) }
      }
      ForEach(chat.directory.recent.filter { $0 != Chats.officeSource.projectPath }, id: \.self) {
        path in
        let name = (path as NSString).abbreviatingWithTildeInPath
        let linked = chat.teams.first { $0.id == chat.directory.assignments[path] }?.name
        Button(name + (linked.map { " · " + $0 } ?? "")) {
          chat.openProject(URL(fileURLWithPath: path))
        }
      }
      Divider()
      Button("Klasör seç…") { chat.chooseFolder() }
      if let current = chat.project {
        Button("Finder’da göster") { NSWorkspace.shared.open(current) }
        if chat.directory.assignments[current.projectPath] != nil {
          Button("Takım bağlantısını kaldır") { chat.unlinkProject() }
        }
        Button("Son projelerden kaldır") { chat.forgetProject(current.projectPath) }
      }
    } label: {
      if compact {
        Image(systemName: chat.project == nil ? "folder" : "folder.fill").accessibilityLabel(
          chat.project?.lastPathComponent ?? "Proje seç")
      } else {
        Label(
          chat.project?.lastPathComponent ?? "Proje seç",
          systemImage: chat.project == nil ? "folder" : "folder.fill"
        ).lineLimit(1).truncationMode(.middle)
      }
    }.help(chat.project?.path ?? "Bu sohbet için proje seç").disabled(!chat.busy.isEmpty)
  }
}

struct TeamEditor: View {
  @ObservedObject var chat: Chats
  @State var team: OfficeTeam
  @State var folder: URL?
  @State private var query = ""
  @State private var adding: Persona?
  @State private var confirm = false
  @State private var savingError = ""
  var existing: Bool { chat.teams.contains { $0.id == team.id } }
  var available: [Persona] {
    chat.archive.profiles.filter { p in
      query.isEmpty
        || (p.name + " " + p.roleLabel + " " + p.provider).localizedCaseInsensitiveContains(query)
    }
  }
  func toggle(_ id: String) {
    if let index = team.members.firstIndex(of: id) {
      team.members.remove(at: index)
      if team.leader == id { team.leader = team.members.first ?? "" }
    } else {
      team.members.append(id)
      if team.leader.isEmpty
        || (chat.profile(id)?.role == "Orchestrator"
          && chat.profile(team.leader)?.role != "Orchestrator")
      {
        team.leader = id
      }
    }
  }
  func move(_ id: String, _ offset: Int) {
    var ids = team.ordered
    guard let i = ids.firstIndex(of: id), i + offset > 0, ids.indices.contains(i + offset) else {
      return
    }
    ids.swapAt(i, i + offset)
    team.members = ids
  }
  var directory: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("Ajanlar").font(.headline)
        Spacer()
        Button {
          adding = Persona.preset(team.members.isEmpty ? "Orchestrator" : "Design")
        } label: {
          Label("Ajan oluştur", systemImage: "plus")
        }
      }
      TextField("Ad, rol veya motor ara", text: $query).textFieldStyle(.roundedBorder)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 4) {
          if available.isEmpty {
            Text(
              chat.archive.profiles.isEmpty
                ? "Önce bir lider ve bir uzman oluştur. Sonra takıma istediğin kadar ajan ekleyebilirsin."
                : "Eşleşen ajan yok."
            )
            .foregroundStyle(Color.dim).lineSpacing(3).padding(.vertical, 14)
          }
          ForEach(available) { p in
            let on = team.members.contains(p.id)
            Button {
              toggle(p.id)
            } label: {
              HStack(spacing: 10) {
                Head(index: p.appearance, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                  Text(p.name).fontWeight(.medium).lineLimit(1)
                  Text(p.roleLabel + " · " + p.provider).foregroundStyle(Color.dim).font(.caption)
                    .lineLimit(1)
                }
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "plus.circle").foregroundStyle(
                  on ? Color.mintInk : Color.dim)
              }.padding(8)
            }.buttonStyle(Press(fill: on ? Color.mintInk.opacity(0.07) : .clear))
          }
        }
      }
    }.padding(20).background(Color.canvas)
  }
  var roster: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(spacing: 12) {
        Menu {
          ForEach(
            [
              "person.3.fill", "laptopcomputer", "paintpalette.fill", "server.rack",
              "chevron.left.forwardslash.chevron.right", "shippingbox.fill", "leaf.fill",
              "bolt.fill",
            ], id: \.self
          ) { icon in
            Button {
              team.icon = icon
            } label: {
              Image(systemName: icon)
            }
          }
        } label: {
          TeamBadge(team: team, size: 44)
        }.menuStyle(.borderlessButton).fixedSize().help("Takım simgesini değiştir")
        FieldLabel("Takım adı") {
          TextField("Örn. Studio 01", text: $team.name).textFieldStyle(.roundedBorder).controlSize(
            .large)
        }
      }
      FieldLabel("Proje") {
        Menu {
          Button("Projesiz") { folder = nil }
          Button("offaice") { folder = Chats.officeSource }
          ForEach(chat.directory.recent.filter { $0 != Chats.officeSource.projectPath }, id: \.self)
          { path in
            Button((path as NSString).abbreviatingWithTildeInPath) {
              folder = URL(fileURLWithPath: path)
            }
          }
          Divider()
          Button("Klasör seç…") {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            if panel.runModal() == .OK { folder = panel.url }
          }
        } label: {
          Label(folder?.lastPathComponent ?? "Projesiz", systemImage: "folder")
        }.help(folder?.path ?? "Yalnızca sohbet")
      }
      Text("Görev sırası · \(team.members.count)").font(.headline)
      Text(
        "Lider işleri dağıtır ve sonucu inceler. Yıldızla lideri, oklarla çalışma sırasını değiştir."
      ).foregroundStyle(Color.dim).font(.callout).fixedSize(horizontal: false, vertical: true)
      ScrollView {
        LazyVStack(spacing: 3) {
          ForEach(team.ordered, id: \.self) { id in
            if let person = chat.profile(id) {
              let lead = team.leader == id
              HStack(spacing: 6) {
                Head(index: person.appearance, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                  Text(person.name).fontWeight(.medium).lineLimit(1)
                  Text(lead ? "Takım lideri" : person.roleLabel).foregroundStyle(
                    lead ? Color.mintInk : Color.dim
                  ).font(.caption).lineLimit(1)
                }
                Spacer(minLength: 1)
                if !lead {
                  Tool("chevron.up", "Yukarı taşı") { move(id, -1) }.disabled(
                    team.ordered.firstIndex(of: id) == 1)
                  Tool("chevron.down", "Aşağı taşı") { move(id, 1) }.disabled(
                    id == team.ordered.last)
                }
                Tool(lead ? "star.fill" : "star", "Lider seç") { team.leader = id }.foregroundStyle(
                  lead ? Color.accent : Color.dim)
                Tool("xmark", "Takımdan çıkar") { toggle(id) }.foregroundStyle(Color.dim)
              }.padding(.vertical, 4)
            }
          }
        }
      }
    }.padding(21)
  }
  var body: some View {
    VStack(spacing: 0) {
      EditorTitle(
        title: existing ? "Takımı düzenle" : "Takım kur",
        caption:
          "Farklı motorlardan ajanları bir araya getir. Aynı takımı birden fazla projede kullanabilirsin."
      )
      Divider()
      HStack(spacing: 0) {
        directory.frame(width: 330)
        Divider()
        roster
      }.frame(height: min(490, max(340, (NSScreen.main?.visibleFrame.height ?? 780) - 225)))
      Divider()
      HStack {
        if existing {
          Button("Takımı sil", role: .destructive) { confirm = true }
            .confirmationDialog(
              "Takım tüm projelerden kaldırılacak. Ajanlar ve konuşmalar saklanacak.",
              isPresented: $confirm
            ) {
              Button("Sil", role: .destructive) {
                chat.deleteTeam(team.id)
                chat.editingTeam = nil
              }
            }
        }
        Text(savingError.isEmpty ? chat.validateTeam(team) ?? "" : savingError).font(.caption)
          .foregroundStyle(Color.dim)
        Spacer()
        Button("İptal") { chat.editingTeam = nil }.keyboardShortcut(.cancelAction)
        Button(existing ? "Kaydet" : "Takımı oluştur") {
          if folder == nil { chat.openProject(nil) }
          if chat.storeTeam(team, folder: folder) {
            chat.editingTeam = nil
          } else {
            savingError = chat.issue
          }
        }.keyboardShortcut(.defaultAction).disabled(chat.validateTeam(team) != nil || chat.readOnly)
      }.padding(.horizontal, 20).frame(height: 60)
    }.frame(width: 755).foregroundStyle(Color.ink).background(Color.panel).tint(Color.accent)
      .sheet(item: $adding) { draft in
        RoleEditor(
          chat: chat, agent: draft,
          onComplete: { saved in
            if let p = saved, !team.members.contains(p.id) { toggle(p.id) }
            adding = nil
          })
      }
  }
}

struct PastConversation: View {
  @ObservedObject var chat: Chats
  var record: RoomRecord
  @State private var query = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(record.title).font(.title2.bold()).lineLimit(1)
        Spacer()
        Button("Bitti") { chat.archiveView = nil }.keyboardShortcut(.cancelAction)
      }
      Text(record.folder ?? "Sohbet arşivi").foregroundStyle(Color.dim).textSelection(.enabled)
      TextField("Konuşmada ara", text: $query).textFieldStyle(.roundedBorder)
      Divider()
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 18) {
          ForEach(Array((chat.archive.rooms[record.id] ?? []).enumerated()), id: \.offset) {
            _, item in
            if query.isEmpty || item.body.localizedCaseInsensitiveContains(query) {
              VStack(alignment: .leading, spacing: 6) {
                Text(item.author + "   ·   " + item.time.prefix(10)).font(.callout.bold())
                  .foregroundStyle(Color.mintInk)
                Text(item.body).textSelection(.enabled).frame(
                  maxWidth: .infinity, alignment: .leading)
              }
            }
          }
        }
      }
    }.padding(20).frame(width: 650, height: 490)
  }
}
