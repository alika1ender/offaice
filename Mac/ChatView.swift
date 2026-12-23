import SwiftUI

struct Participants: View {
  @ObservedObject var chat: Chats
  @ObservedObject var office: Office
  @State var ids: [String]
  @State var query = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      Text("Ekip üyeleri").font(.title2.bold())
      Text(
        "En az iki üye seç. Her üye kendi son mesajlarını ve ortak konuşmayı kullanır. Yanıtlar gruptaki diğer üyelere iletilir."
      ).fixedSize(horizontal: false, vertical: true)
      TextField("Ajan veya proje ara", text: $query)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 11) {
          let all =
            chat.archive.profiles.map(\.id) + office.real.map(\.id) + chat.history.map(\.id) + ids
          ForEach(
            Array(Set(all)).sorted().filter {
              query.isEmpty || chat.name($0).localizedCaseInsensitiveContains(query)
            }, id: \.self
          ) { id in
            Toggle(
              isOn: Binding(
                get: { ids.contains(id) },
                set: { on in if on { ids.append(id) } else { ids.removeAll { $0 == id } } })
            ) {
              Text(
                chat.name(id) + " · "
                  + (chat.profile(id)?.role ?? chat.log(id)?.subject ?? "Claude")
              ).lineLimit(1)
            }
          }
        }
      }.frame(height: 280)
      HStack {
        Text("\(ids.count) üye")
        Spacer()
        Button("İptal") { chat.picker = false }
        Button("Ekip sohbetini aç") {
          chat.selectRoster(ids)
          chat.picker = false
        }.keyboardShortcut(.defaultAction).disabled(
          ids.count < 2 || ids.filter { chat.profile($0)?.role == "Orchestrator" }.count > 1)
      }
    }.padding(22).frame(width: 470)
  }
}
struct ChatView: View {
  @ObservedObject var chat: Chats
  @ObservedObject var office: Office
  @State var query = ""
  @State var filter = ""
  func row(_ id: String, _ title: String, _ detail: String, _ symbol: String) -> some View {
    Button {
      chat.selected = id
      filter = ""
    } label: {
      HStack(spacing: 10) {
        if let person = chat.profile(id) {
          Head(index: person.appearance, size: 34)
        } else {
          Image(systemName: symbol).foregroundStyle(Color.dim).frame(width: 26)
        }
        VStack(alignment: .leading, spacing: 3) {
          Text(title).fontWeight(.medium).lineLimit(1)
          Text(detail).foregroundStyle(Color.dim).font(.caption).lineLimit(1)
        }
        Spacer(minLength: 0)
      }.padding(10).contentShape(Rectangle())
    }.buttonStyle(
      Press(
        fill: chat.selected == id && (id != Chats.group || chat.activeTeam == nil)
          ? Color.line : .clear))
  }
  func matches(_ value: String) -> Bool {
    query.isEmpty || value.localizedCaseInsensitiveContains(query)
  }
  var sidebar: some View {
    VStack(spacing: 10) {
      HStack {
        Text("Sohbetler").font(.system(size: 20, weight: .bold)).tracking(-0.4)
        Spacer()
        if chat.loading { ProgressView().controlSize(.small) }
        Tool("arrow.clockwise", "Yenile") {
          chat.refresh()
          chat.catalog = Skills.discover()
        }
        Menu {
          Button("Ajan oluştur") { chat.addAgent() }
          Button("Takım kur") { chat.newTeam() }
          Divider()
          PresetMenu(chat: chat)
        } label: {
          Image(systemName: "plus").font(.headline)
        }.menuStyle(.borderlessButton).fixedSize().disabled(!chat.busy.isEmpty)
      }
      HStack {
        Button {
          chat.addAgent()
        } label: {
          Label("Ajan oluştur", systemImage: "person.badge.plus")
        }
        Button {
          chat.newTeam()
        } label: {
          Label("Takım kur", systemImage: "person.3")
        }
      }.controlSize(.regular).disabled(!chat.busy.isEmpty)
      TextField("Ajan, takım veya mesaj ara", text: $query).textFieldStyle(.roundedBorder)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 3) {
          HStack {
            SectionLabel("TAKIMLAR")
            Spacer()
            Menu("Hazır takım") { PresetMenu(chat: chat) }.menuStyle(.borderlessButton).fixedSize()
              .font(.caption).disabled(!chat.busy.isEmpty)
          }.padding(.top, 8).padding(.horizontal, 7)
          ForEach(chat.teams.filter { matches($0.name) }) { team in
            let active = chat.activeTeam?.id == team.id && chat.isGroup
            HStack(spacing: 0) {
              Button {
                chat.useTeam(team)
              } label: {
                HStack(spacing: 10) {
                  TeamBadge(team: team, size: 34)
                  VStack(alignment: .leading, spacing: 3) {
                    Text(team.name).fontWeight(.semibold).lineLimit(1)
                    Text("\(team.members.count) ajan · " + chat.name(team.leader)).font(.caption)
                      .foregroundStyle(Color.dim).lineLimit(1)
                  }
                  Spacer(minLength: 2)
                }.padding(9)
              }.buttonStyle(Press())
              Tool("ellipsis", "Takımı düzenle") { chat.editingTeam = team }
            }.background(
              active ? Color.mintInk.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 9)
            )
            .disabled(!chat.busy.isEmpty)
          }
          if chat.activeTeam == nil {
            row(
              Chats.group, "Ekip sohbeti", "\(chat.archive.members.count) üye",
              "bubble.left.and.bubble.right")
          } else {
            Button {
              chat.picker = true
            } label: {
              Label("Serbest grup", systemImage: "bubble.left.and.bubble.right").padding(9)
            }
            .buttonStyle(Press()).foregroundStyle(Color.dim).disabled(!chat.busy.isEmpty)
          }
          SectionLabel("AJANLAR").padding(.top, 12).padding(.leading, 7)
          ForEach(
            chat.archive.profiles.filter {
              matches($0.name + " " + $0.roleLabel + " " + $0.provider)
                || chat.archive.rooms[$0.id]?.contains { matches($0.body) } == true
            }
          ) { p in
            row(p.id, p.name, p.provider + " · " + p.roleLabel, "person")
              .contextMenu {
                Button("Düzenle") { chat.editing = p }.disabled(!chat.busy.isEmpty)
                Button("Kopyasını oluştur") {
                  var copy = p
                  copy.id = UUID().uuidString
                  copy.name = chat.unique(p.name, chat.archive.profiles.map(\.name))
                  chat.editing = copy
                }.disabled(!chat.busy.isEmpty)
              }
          }
          if chat.archive.profiles.isEmpty {
            Button("İlk ajanını oluştur") { chat.addAgent() }.buttonStyle(.link).padding(7)
          }
          ForEach(office.real.filter { matches($0.title) }) { a in
            row(a.id, a.title, a.label, "circle.fill")
          }
          if !chat.pastRooms.isEmpty {
            SectionLabel("ARŞİV").padding(.top, 10).padding(.leading, 7)
            ForEach(
              chat.pastRooms.filter { r in
                matches(r.title) || matches(r.folder ?? "")
                  || chat.archive.rooms[r.id]?.contains { matches($0.body) } == true
              }
            ) { r in
              Button {
                chat.archiveView = r
              } label: {
                HStack(spacing: 10) {
                  Image(systemName: "archivebox").foregroundStyle(Color.dim).frame(width: 26)
                  VStack(alignment: .leading, spacing: 3) {
                    Text(r.title).lineLimit(1)
                    Text(r.folder.map { ($0 as NSString).lastPathComponent } ?? "Sohbet").font(
                      .caption
                    ).foregroundStyle(Color.dim).lineLimit(1)
                  }
                  Spacer()
                }.padding(9)
              }.buttonStyle(Press())
            }
          }
          SectionLabel("CLAUDE CODE · \(chat.history.count)").padding(.top, 12).padding(.leading, 7)
          ForEach(
            chat.history.filter { t in
              matches(t.cwd) || matches(t.id) || matches(t.title)
                || t.lines.contains { matches($0.body) }
                || chat.archive.rooms[t.id]?.contains { matches($0.body) } == true
            }
          ) { t in
            row(
              t.id, t.project, t.subject,
              t.id.contains("/") ? "arrow.turn.down.right" : "bubble.left")
          }
        }
      }
    }.padding(13).frame(width: 274).background(Color.canvas)
  }
  var heading: some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack(spacing: 10) {
        if chat.isGroup {
          let members = chat.archive.members.compactMap(chat.profile)
          if !members.isEmpty { StackFaces(people: members, size: 31, limit: 3) }
          VStack(alignment: .leading, spacing: 3) {
            Text(chat.name(chat.selected)).font(.title3.bold()).lineLimit(1)
            if let id = chat.leaderID {
              Text(chat.name(id) + " · Lider").font(.caption).foregroundStyle(Color.dim)
            }
          }
          Spacer()
          Menu("\(chat.rounds) tur") {
            ForEach(1...3, id: \.self) { n in
              Button {
                chat.rounds = n
              } label: {
                if n == chat.rounds {
                  Label("\(n) tur", systemImage: "checkmark")
                } else {
                  Text("\(n) tur")
                }
              }
            }
          }.fixedSize().disabled(!chat.busy.isEmpty)
          if let team = chat.activeTeam {
            Button("Takımı düzenle") { chat.editingTeam = team }.disabled(!chat.busy.isEmpty)
          } else {
            Button("Üyeler") { chat.picker = true }.disabled(!chat.busy.isEmpty)
            Button("Takım kur") { chat.newTeam() }.disabled(!chat.busy.isEmpty)
          }
        } else if let p = chat.profile(chat.selected) {
          Head(index: p.appearance, size: 42)
          VStack(alignment: .leading, spacing: 3) {
            Text(p.name).font(.title3.bold()).lineLimit(1)
            Text(p.provider + " · " + p.roleLabel + " · \(p.selectedSkills.count) skill").font(
              .callout
            ).foregroundStyle(Color.dim).lineLimit(1)
          }
          Spacer()
          EffortMenu(person: p) { chat.updateEffort($0, for: p) }.disabled(!chat.busy.isEmpty)
          if p.role == "Orchestrator" {
            Menu {
              Button("Alt ajan ekle") { chat.addAgent("Backend", parent: p.id) }
              Button("Ekibi aç") { chat.team(p.id) }
            } label: {
              Image(systemName: "person.2")
            }.fixedSize().disabled(!chat.busy.isEmpty)
          }
          Tool("pencil", "Ajanı düzenle") { chat.editing = p }.disabled(!chat.busy.isEmpty)
        } else {
          Text(chat.name(chat.selected)).font(.title3.bold()).lineLimit(1)
          Spacer()
        }
      }
      if chat.isGroup {
        Text(
          chat.archive.members.isEmpty
            ? "Bir takım seç veya yeni bir ekip kur."
            : chat.archive.members.map(chat.name).joined(separator: "  ·  ")
        )
        .foregroundStyle(Color.dim).lineLimit(2)
      } else if let t = chat.log(chat.selected) {
        Text(t.cwd).foregroundStyle(Color.dim).lineLimit(1).truncationMode(.middle).textSelection(
          .enabled)
      }
      TextField("Bu sohbette ara", text: $filter).textFieldStyle(.roundedBorder)
    }.padding(17)
  }
  @ViewBuilder var emptyThread: some View {
    if chat.isGroup && chat.archive.members.isEmpty {
      VStack(alignment: .leading, spacing: 14) {
        HStack(spacing: -6) {
          ForEach([0, 1, 2, 3, 7], id: \.self) { index in Head(index: index, size: 46) }
        }
        Text("Birlikte çalışacak ekibi seç").font(.title2.bold())
        Text(
          "Hazır bir takımla başlayabilir veya kendi ajanlarını oluşturup aynı projede buluşturabilirsin."
        ).foregroundStyle(Color.dim).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        HStack {
          Menu("Hazır takımlar") { PresetMenu(chat: chat) }.fixedSize()
          Button("Takım kur") { chat.newTeam() }
        }.controlSize(.large).disabled(!chat.busy.isEmpty)
      }.padding(.vertical, 19).frame(maxWidth: .infinity, alignment: .leading)
    } else if chat.isGroup {
      VStack(alignment: .leading, spacing: 12) {
        Text(chat.project == nil ? "Ekibin hazır" : "Proje görevi").font(.title3.bold())
        Text(
          chat.project == nil
            ? "Bir konu aç veya dosyalar üzerinde çalışmak için aşağıdan bir proje seç."
            : "Lider işi dağıtacak. Uzmanlar sırayla çalışacak ve lider sonucu inceleyecek."
        ).foregroundStyle(Color.dim).fixedSize(horizontal: false, vertical: true)
        ForEach(chat.archive.members.compactMap(chat.profile)) { p in
          HStack(spacing: 12) {
            Head(index: p.appearance, size: 35)
            VStack(alignment: .leading, spacing: 3) {
              HStack(spacing: 6) {
                Text(p.name).fontWeight(.medium)
                if chat.leaderID == p.id {
                  Image(systemName: "star.fill").foregroundStyle(Color.accent).font(.caption)
                }
                Text(p.roleLabel).foregroundStyle(Color.dim)
              }.lineLimit(1)
              Text(p.provider + " · " + chat.skills(for: p).map(\.title).joined(separator: ", "))
                .font(.callout).foregroundStyle(Color.dim).lineLimit(1)
            }
            Spacer()
            EffortMenu(person: p) { chat.updateEffort($0, for: p) }.disabled(!chat.busy.isEmpty)
            Tool("pencil", "Ajanı düzenle") { chat.editing = p }.disabled(!chat.busy.isEmpty)
          }
        }
      }.padding(.vertical, 8)
    } else if let p = chat.profile(chat.selected) {
      VStack(alignment: .leading, spacing: 12) {
        Text(p.instructions).font(.body).lineSpacing(3).textSelection(.enabled)
        if !p.selectedSkills.isEmpty {
          SectionLabel("SKİLL’LER")
          ForEach(chat.skills(for: p)) { item in
            Label(item.title, systemImage: "checkmark").foregroundStyle(Color.mintInk)
          }
        }
      }.frame(maxWidth: .infinity, alignment: .leading)
    } else {
      Text("Yeni konuşma").foregroundStyle(Color.dim)
    }
  }
  var thread: some View {
    let source = chat.log(chat.selected)?.lines ?? []
    let extra = chat.archive.rooms[chat.room] ?? []
    let lines = source + extra
    return ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 17) {
          if lines.isEmpty {
            emptyThread
          }
          ForEach(lines.indices, id: \.self) { i in
            let l = lines[i]
            if filter.isEmpty || l.body.localizedCaseInsensitiveContains(filter) {
              if i == source.count && i > 0 {
                Divider()
                SectionLabel("OFFAICE")
              }
              VStack(alignment: .leading, spacing: 6) {
                HStack {
                  if let person = chat.archive.profiles.first(where: {
                    $0.name == l.author || l.author.hasPrefix($0.name + " · ")
                  }) {
                    Head(index: person.appearance, size: 25)
                  }
                  Text(l.author).fontWeight(.semibold).foregroundStyle(
                    l.author == "Sen" ? Color.dim : Color.mintInk)
                  Text(String(l.time.prefix(19)).replacingOccurrences(of: "T", with: " ")).font(
                    .caption
                  ).foregroundStyle(Color.dim)
                }
                Text(l.body).font(.system(size: 14)).lineSpacing(3).fixedSize(
                  horizontal: false, vertical: true
                ).textSelection(.enabled)
              }.frame(maxWidth: .infinity, alignment: .leading)
            }
          }
          Color.clear.frame(height: 1).id("tail")
        }.padding(20)
      }.onAppear { proxy.scrollTo("tail", anchor: .bottom) }.onChange(of: lines.count) { _, _ in
        proxy.scrollTo("tail", anchor: .bottom)
      }
    }.id(chat.room)
  }
  var composer: some View {
    let key = chat.room
    let n = chat.archive.members.count
    let lead = chat.leaderID != nil
    return VStack(alignment: .leading, spacing: 8) {
      HStack {
        ProjectMenu(chat: chat).frame(maxWidth: 195, alignment: .leading)
        if chat.project != nil {
          ProjectTeamMenu(chat: chat).frame(maxWidth: 205, alignment: .leading)
          Spacer(minLength: 0)
          ModeMenu(chat: chat)
          Tool("xmark.circle", "Projeyi kapat") { chat.openProject(nil) }
        }
      }.disabled(!chat.busy.isEmpty)
      if chat.mode(for: chat.project) == .full {
        Label(
          "Full Access açık · Proje dışı dosyalara ve ağa onaysız erişim.",
          systemImage: "exclamationmark.triangle.fill"
        )
        .font(.caption.bold()).foregroundStyle(Color.danger)
      } else if chat.automatic(chat.project) {
        Label(
          "Gönderince doğrudan çalışır. Ek erişim için izin istenebilir.", systemImage: "bolt.fill"
        )
        .font(.caption).foregroundStyle(Color.mintInk)
      }
      if !chat.issue.isEmpty {
        Text(chat.issue).foregroundStyle(Color.danger).textSelection(.enabled)
      }
      if !chat.busy.isEmpty {
        HStack {
          ProgressView().controlSize(.small)
          Text(chat.busy).lineLimit(1)
          if let tool = office.currentTool {
            Text(Office.activity(tool)).foregroundStyle(Color.mintInk).lineLimit(1)
          }
          Spacer()
          if let target = chat.runningTarget, target != chat.selected {
            Button("Göreve git") { chat.selected = target }
          }
          if let id = chat.speaking, office.pendingOwners.contains(id) {
            Button("İzni incele") { _ = Approvals.shared.show(id) }
              .buttonStyle(.borderedProminent)
          }
          Button("Durdur") { chat.stop() }
        }
      }
      HStack(alignment: .bottom) {
        TextField(
          chat.project == nil ? "Mesaj yaz" : "Projede yapılacak işi anlat",
          text: Binding(get: { chat.drafts[key] ?? "" }, set: { chat.drafts[key] = $0 }),
          axis: .vertical
        ).lineLimit(1...7).textFieldStyle(.plain).padding(10)
        Button {
          chat.authorize()
        } label: {
          Image(systemName: "arrow.up.circle.fill").font(.system(size: 25)).foregroundStyle(
            Color.accent
          ).padding(7)
        }.buttonStyle(Press()).keyboardShortcut(.return, modifiers: .command).help("Gönder ⌘↩")
          .disabled(!chat.busy.isEmpty || chat.readOnly || (chat.drafts[key] ?? "").isEmpty)
      }.background(Color.canvas, in: RoundedRectangle(cornerRadius: 11))
      Text(
        chat.isGroup && n < 2
          ? "Sohbet için en az iki üye seç."
          : chat.isGroup
            ? "Gönderim başına \(lead ? 2+(n-1)*chat.rounds : n*chat.rounds) ajan çağrısı · ⌘↩"
            : (chat.profile(chat.selected)?.provider ?? "Claude")
              + (chat.project == nil ? " · Sohbet · ⌘↩" : " · Proje görevi · ⌘↩")
      ).font(.caption).foregroundStyle(Color.dim)
    }.padding(15)
  }
  var body: some View {
    HStack(spacing: 0) {
      sidebar
      Divider()
      VStack(spacing: 0) {
        heading
        Divider()
        thread
        Divider()
        composer
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .foregroundStyle(Color.ink).background(Color.panel).tint(Color.accent).preferredColorScheme(
      office.dark ? .dark : .light
    )
    .sheet(item: $chat.editing) { p in RoleEditor(chat: chat, agent: p) }
    .sheet(item: $chat.editingTeam) { t in TeamEditor(chat: chat, team: t, folder: chat.project) }
    .sheet(item: $chat.archiveView) { r in PastConversation(chat: chat, record: r) }
    .sheet(isPresented: $chat.picker) {
      Participants(chat: chat, office: office, ids: chat.archive.members)
    }
    .onChange(of: chat.room) { _, _ in filter = "" }
    .onChange(of: office.real.map(\.id)) { _, _ in chat.refresh() }
    .onReceive(Timer.publish(every: 8, on: .main, in: .common).autoconnect()) { _ in
      if chat.window?.isVisible == true && !office.real.isEmpty && !chat.isGroup
        && chat.profile(chat.selected) == nil
      {
        chat.refresh()
      }
    }
  }
}

struct ModeMenu: View {
  @ObservedObject var chat: Chats
  var compact = false
  var body: some View {
    if let url = chat.project {
      Menu {
        ForEach(ProjectMode.allCases, id: \.self) { mode in
          Button {
            chat.selectMode(mode, for: url)
          } label: {
            if chat.mode(for: url) == mode {
              Label(mode.rawValue, systemImage: "checkmark")
            } else {
              Text(mode.rawValue)
            }
          }
        }
      } label: {
        let mode = chat.mode(for: url)
        let icon =
          mode == .full ? "lock.open.fill" : mode == .automatic ? "bolt.fill" : "hand.raised"
        if compact && mode != .full {
          Image(systemName: icon).accessibilityLabel(mode.rawValue)
        } else {
          Label(mode.rawValue, systemImage: icon)
        }
      }.fixedSize()
        .disabled(!chat.busy.isEmpty)
        .tint(chat.mode(for: url) == .full ? Color.danger : Color.mintInk)
        .help(chat.mode(for: url).rawValue + " · Proje erişimini değiştir")
    }
  }
}
