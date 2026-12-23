import SwiftUI

private struct AgentLine: View {
  let agent: Agent
  var body: some View {
    HStack(spacing: 11) {
      Head(index: agent.appearance, size: 39)
        .overlay(alignment: .bottomTrailing) {
          Circle().fill(
            agent.status == "waiting"
              ? Color.accent : agent.status == "idle" ? Color.dim : Color.mintInk
          )
          .frame(width: 10, height: 10).overlay(Circle().stroke(Color.panel, lineWidth: 1.8))
          .offset(x: 2, y: 2)
        }
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 5) {
          Text(agent.title).font(.system(size: 14, weight: .semibold)).lineLimit(1).truncationMode(
            .middle)
          if agent.leader == true {
            Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(Color.accent).help(
              "Takım lideri")
          }
          if let c = agent.conflicts?.first {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10))
              .foregroundStyle(Color.danger).help("\(c.name) başka bir oturumda da düzenleniyor")
              .accessibilityLabel("Dosya çakışması")
          }
          if let text = agent.stuckText {
            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10, weight: .bold))
              .foregroundStyle(Color.danger).help(text).accessibilityLabel(text)
          }
        }
        HStack(spacing: 5) {
          if agent.status != "idle" {
            Image(
              systemName: agent.status == "waiting"
                ? "hand.raised.fill"
                : agent.status == "thinking"
                  ? "ellipsis.bubble"
                  : ["Bash", "Shell"].contains(agent.tool) ? "terminal" : "doc.text"
            ).font(.system(size: 11, weight: .medium))
          }
          Text(agent.status == "waiting" ? "İzin bekliyor" : agent.label).lineLimit(1)
        }.font(.system(size: 12, weight: .medium)).foregroundStyle(agent.tint)
      }
      Spacer(minLength: 0)
      if agent.start == 0 {
        Text(agent.provider ?? "Claude").font(.system(size: 11, weight: .medium)).foregroundStyle(
          Color.dim)
      } else {
        TimelineView(.periodic(from: .now, by: 30)) { context in
          let minutes = max(0, Int(context.date.timeIntervalSince1970) - agent.start) / 60
          VStack(alignment: .trailing, spacing: 5) {
            Text(minutes < 1 ? "<1 dk" : minutes < 60 ? "\(minutes) dk" : "\(minutes/60) sa")
              .foregroundStyle(Color.dim)
            if let quiet = agent.silence(context.date) {
              Text("\(quiet) dk sessiz").foregroundStyle(Color.danger)
            } else if let fill = agent.fill {
              Text("%\(Int(fill * 100))").foregroundStyle(fill >= 0.8 ? Color.danger : Color.dim)
                .help("Bağlam penceresinin dolu kısmı")
            }
          }.monospacedDigit().font(.caption)
        }.fixedSize()
      }
    }.padding(.horizontal, 10).frame(height: 58)
  }
}
private struct StaffMenu: View {
  @ObservedObject var office: Office
  @ObservedObject var chat: Chats = .shared
  var body: some View {
    if !office.demo {
      HStack(spacing: 6) {
        Menu {
          Button("Tüm ofis") {
            office.teamOnly = false
            office.choose(nil)
            office.floor = 0
            office.sync(reset: true)
          }
          ForEach(chat.teams) { t in
            Button {
              chat.useTeam(t)
            } label: {
              if office.teamOnly && office.team?.id == t.id {
                Label(t.name, systemImage: "checkmark")
              } else {
                Label(t.name, systemImage: t.icon)
              }
            }
          }
          Divider()
          Button("Takım kur…") { chat.newTeam() }
          Menu("Hazır takımlar") { PresetMenu(chat: chat) }
          if let t = chat.activeTeam {
            Button("Takımı düzenle…") {
              chat.show(Chats.group)
              chat.editingTeam = t
            }
          }
        } label: {
          HStack(spacing: 10) {
            Image(
              systemName: office.teamOnly ? (office.team?.icon ?? "person.3.fill") : "building.2"
            ).foregroundStyle(Color.mintInk).frame(width: 22)
            Text(office.teamOnly ? office.team?.name ?? "Tüm ofis" : "Tüm ofis").fontWeight(
              .semibold
            ).lineLimit(1)
            Spacer(minLength: 2)
          }
        }.menuStyle(.borderlessButton).padding(.horizontal, 9).frame(height: 34)
          .background(Color.canvas, in: RoundedRectangle(cornerRadius: 9)).disabled(
            !chat.busy.isEmpty)
        Tool("person.badge.plus", "Ajan oluştur · ⌘N") { chat.addAgent() }.disabled(
          !chat.busy.isEmpty)
      }.padding(.horizontal, 15).padding(.top, 13)
    }
  }
}

private struct ContextBar: View {
  let agent: Agent
  var body: some View {
    if let fill = agent.fill {
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Text("Bağlam").foregroundStyle(Color.dim)
          Spacer()
          Text(
            "\((agent.context ?? 0).formatted(.number.notation(.compactName))) / \((agent.window ?? 0).formatted(.number.notation(.compactName)))"
          ).monospacedDigit()
        }.font(.system(size: 12, weight: .medium))
        GeometryReader { geo in
          ZStack(alignment: .leading) {
            Capsule().fill(Color.track)
            Capsule().fill(fill >= 0.8 ? Color.danger : Color.mintInk)
              .frame(width: max(5, geo.size.width * fill))
          }
        }.frame(height: 5)
        if fill >= 0.8 {
          Text("Bağlam dolmak üzere. /compact veya yeni oturum düşün.").font(.system(size: 11))
            .foregroundStyle(Color.danger).fixedSize(horizontal: false, vertical: true)
        }
      }.accessibilityElement(children: .combine)
    }
  }
}
private struct SessionActions: View {
  let a: Agent
  @State private var issue: String?
  @State private var changes: String?
  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack(spacing: 8) {
        if (a.pid ?? 0) > 0 {
          Button("Penceresine git") { Terminal.reveal(a) { issue = $0 } }
            .buttonStyle(.borderedProminent).help("Oturumun çalıştığı uygulamayı öne getirir.")
        }
        Button("Sohbeti aç") { Chats.shared.show(a.id) }
      }
      if let issue {
        Text(issue).font(.system(size: 12)).foregroundStyle(Color.danger).fixedSize(
          horizontal: false, vertical: true)
      }
      if let changes {
        HStack {
          Text("Değişiklik").foregroundStyle(Color.dim)
          Spacer()
          Text(changes).monospacedDigit()
        }.font(.system(size: 12, weight: .medium))
      }
    }.task(id: "\(a.id) \(a.cwd) \(a.updated ?? 0)") {
      // Wait out bursts of activity before asking git again.
      try? await Task.sleep(for: .seconds(changes == nil ? 0 : 2))
      guard !Task.isCancelled else { return }
      Terminal.changes(a.cwd) { changes = $0 }
    }
  }
}
private struct AgentDetail: View {
  let a: Agent
  func note(_ text: String, _ icon: String) -> some View {
    Label(text, systemImage: icon).foregroundStyle(Color.danger).font(.system(size: 13))
      .fixedSize(horizontal: false, vertical: true).padding(12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color.dangerSoft, in: RoundedRectangle(cornerRadius: 10))
  }
  func field(_ name: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(name).foregroundStyle(Color.dim).font(.system(size: 12, weight: .medium))
      Text(value.isEmpty ? "—" : value).textSelection(.enabled).fixedSize(
        horizontal: false, vertical: true
      ).lineSpacing(3)
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      AgentLine(agent: a).padding(.horizontal, -12)
      if a.id == "demo-1" && a.status == "waiting" {
        Text("Demo · ./test.sh").font(.system(.body, design: .monospaced))
        HStack {
          ForEach(["Reddet", "İzin ver"], id: \.self) { choice in
            Button(choice) {
              let office = Office.shared
              guard office.demo, let i = office.samples.firstIndex(where: { $0.id == a.id }) else {
                return
              }
              office.samples[i].status = choice == "Reddet" ? "idle" : "thinking"
              office.samples[i].message =
                choice == "Reddet" ? "Demo · Reddedildi" : "Demo · Ajan devam ediyor"
              office.sync()
            }
          }
        }
      } else if !a.message.isEmpty {
        Text(a.message).foregroundStyle(Color.accentInk).fixedSize(horizontal: false, vertical: true)
          .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(
            Color.accentSoft, in: RoundedRectangle(cornerRadius: 10))
      }
      if let p = Chats.shared.profile(a.id) {
        HStack {
          Text("Efor").foregroundStyle(Color.dim)
          Spacer()
          EffortMenu(person: p) { Chats.shared.updateEffort($0, for: p) }.disabled(
            !Chats.shared.busy.isEmpty)
        }
        field("Görev", p.instructions)
        field("Skill’ler", Chats.shared.skills(for: p).map(\.title).joined(separator: " · "))
        Button("Ajanı düzenle") {
          Chats.shared.show(p.id)
          Chats.shared.editing = p
        }
        .disabled(!Chats.shared.busy.isEmpty)
        if let t = Office.shared.team, t.members.contains(p.id) {
          Button("Takım sohbetine git") { Chats.shared.show(Chats.group) }
        }
      } else {
        if let list = a.conflicts, !list.isEmpty {
          note(
            list.prefix(3).map {
              "\($0.name) · \(Office.shared.sessionName($0.with)) da düzenliyor"
            }.joined(separator: "\n"), "exclamationmark.triangle.fill")
        }
        if let text = a.stuckText { note(text, "arrow.triangle.2.circlepath") }
        if !Office.shared.demo { SessionActions(a: a) }
        ContextBar(agent: a)
        if let steps = a.steps {
          HStack {
            Text("Adımlar").foregroundStyle(Color.dim)
            ProgressView(value: Double(a.done ?? 0), total: Double(max(1, a.todo ?? 1)))
            Text(steps).monospacedDigit()
          }.font(.system(size: 12, weight: .medium))
        }
        field("Son istek", a.prompt)
        if let reply = a.reply, !reply.isEmpty { field("Son yanıt", reply) }
        Divider()
        if let branch = a.branch, !branch.isEmpty { field("Dal", branch) }
        if let model = a.model, !model.isEmpty {
          field("Model", model + (a.effort.map { $0.isEmpty ? "" : " · " + $0 } ?? ""))
        }
        field("Son araç", a.tool)
        field("Klasör", a.cwd)
        field(
          "Tahmini API maliyeti",
          a.cost.map {
            $0.formatted(
              .currency(code: "USD").precision(.fractionLength(4)).locale(
                Locale(identifier: "tr_TR")))
          } ?? "Bilinmiyor")
        field("Oturum kimliği", a.id)
      }
    }.padding(.horizontal, 22).padding(.bottom, 18)
  }
}

private struct Sidebar: View {
  @ObservedObject var office: Office
  @ObservedObject var chat: Chats = .shared
  @Environment(\.accessibilityReduceMotion) var reduced
  func group(_ title: String, _ agents: [Agent], waiting: Bool) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 7) {
        SectionLabel(title)
        Text("\(agents.count)").font(.system(size: 11, weight: .semibold, design: .rounded))
          .foregroundStyle(waiting ? Color.accentInk : Color.dim).monospacedDigit()
      }.padding(.leading, 11).padding(.bottom, 6)
      ForEach(agents) { a in
        Button {
          office.activateAgent(a.id)
        } label: {
          AgentLine(agent: a)
            .overlay(alignment: .leading) {
              if waiting { Capsule().fill(Color.accent).frame(width: 3, height: 26) }
            }
        }.buttonStyle(Press(fill: waiting ? Color.accentSoft : .clear, radius: 10)).help(a.cwd)
          .contextMenu {
            if let p = chat.profile(a.id) {
              Button("Düzenle…") {
                chat.show(a.id)
                chat.editing = p
              }.disabled(!chat.busy.isEmpty)
              Menu("Efor") {
                ForEach(Effort.levels(for: p.provider)) { level in
                  Button(level.label) { chat.updateEffort(level, for: p) }
                }
              }.disabled(!chat.busy.isEmpty)
            }
            if !office.demo { Button("Sohbeti aç") { chat.show(a.id) } }
            if (a.pid ?? 0) > 0 { Button("Penceresine git") { office.reveal(a) } }
          }
          .onHover { hovering in office.scene.highlight(hovering ? a.id : nil) }
      }
    }.padding(.horizontal, 11)
  }
  var empty: some View {
    VStack(alignment: .leading, spacing: 13) {
      HStack(spacing: -5) { ForEach([0, 1, 2], id: \.self) { i in Head(index: i, size: 38) } }
      Text("İlk takımını kur").font(.title3.bold())
      Text("Hazır bir kadro seç veya kendi Claude ve Codex ajanlarını oluştur.").foregroundStyle(
        Color.dim
      ).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
      Button {
        chat.addAgent()
      } label: {
        Label("Ajan oluştur", systemImage: "person.badge.plus")
      }
      Menu("Hazır takım seç") { PresetMenu(chat: chat) }.fixedSize()
      Button("Demoyu dene") { office.toggleDemo() }.buttonStyle(.link)
    }.padding(.horizontal, 22).padding(.top, 16)
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 9) {
        Image(nsImage: Art.image("logo")).interpolation(.high).resizable().frame(
          width: 32, height: 32)
        Text("offaice").font(.system(size: 19, weight: .bold, design: .rounded)).tracking(-0.6)
        Spacer()
        Tool("sidebar.left", "Listeyi gizle") { office.sidebar = false }.foregroundStyle(Color.dim)
          .keyboardShortcut("s", modifiers: [.command, .control])
      }.padding(.leading, 18).padding(.trailing, 13).frame(height: 66)
      Divider()
      if let a = office.current {
        HStack {
          Button {
            office.choose(nil)
          } label: {
            Label("Ajanlara dön", systemImage: "chevron.left").font(
              .system(size: 13, weight: .medium)
            ).padding(8)
          }.buttonStyle(Press()).keyboardShortcut(.cancelAction)
          Spacer()
        }.padding(.horizontal, 12).frame(height: 52)
        if !office.demo && chat.profile(a.id) != nil {
          Button("Sohbeti aç") { chat.show(a.id) }
        }
        ScrollView { AgentDetail(a: a) }.transition(.opacity)
      } else {
        StaffMenu(office: office)
        ScrollView {
          VStack(alignment: .leading, spacing: 19) {
            if office.agents.isEmpty { empty }
            let waiting = office.agents.filter { $0.status == "waiting" }
            let rest = office.agents.filter { $0.status != "waiting" }
            let others = rest.filter { $0.status != "idle" } + rest.filter { $0.status == "idle" }
            if !waiting.isEmpty { group("YANIT GEREKLİ", waiting, waiting: true) }
            if !others.isEmpty {
              group(waiting.isEmpty ? "AJANLAR" : "DİĞER AJANLAR", others, waiting: false)
            }
            let hidden = office.hiddenSessions
            if hidden > 0 {
              Button {
                office.teamOnly = false
                office.sync(reset: true)
              } label: {
                HStack {
                  Text("\(hidden) Claude Code oturumu daha").lineLimit(1)
                  Spacer()
                  Text("Göster").foregroundStyle(Color.accentInk)
                }.font(.system(size: 12, weight: .medium)).padding(.horizontal, 12)
                  .frame(height: 36)
              }.buttonStyle(Press(fill: Color.canvas, radius: 10)).padding(.horizontal, 11)
                .help("Takım görünümü diğer oturumları gizler.")
            }
          }.padding(.vertical, 18).frame(maxWidth: .infinity, alignment: .leading)
        }.transition(.opacity)
      }
      if let error = office.error {
        Text(error).foregroundStyle(Color.danger).font(.callout).padding(12)
      }
      if !office.demo && !chat.busy.isEmpty {
        Button {
          chat.show(chat.runningTarget)
        } label: {
          HStack {
            ProgressView().controlSize(.small)
            Text(chat.busy).lineLimit(1)
            Spacer()
            Image(systemName: "chevron.right")
          }.font(.callout).padding(12)
        }.buttonStyle(Press(fill: Color.mintInk.opacity(0.1))).padding(10)
      }
      if !office.agents.isEmpty && office.agents.contains(where: { $0.input + $0.output > 0 }) {
        Divider()
        Usage(agents: office.current.map { [$0] } ?? office.agents)
      }
      Divider()
      if !office.demo && office.current == nil {
        HStack {
          Button {
            chat.newTeam()
          } label: {
            Label("Takım kur", systemImage: "person.3").font(.system(size: 12, weight: .medium))
              .padding(.horizontal, 8).frame(height: 32)
          }.buttonStyle(Press()).disabled(!chat.busy.isEmpty)
          Spacer()
          Tool("gearshape", "Ofis ayarları") { office.sheet = .settings }
        }.padding(.horizontal, 13).frame(height: 47)
      } else {
        Button {
          office.sheet = .settings
        } label: {
          HStack(spacing: 9) {
            Circle().fill(office.installed ? Color.mintInk : Color.dim).frame(width: 7, height: 7)
            Text("Claude Code").font(.system(size: 13, weight: .medium)).lineLimit(1).fixedSize()
            if !office.installed {
              Text(office.outdated ? "Hook’ları güncelle" : "Hook’ları kur").foregroundStyle(Color.accentInk).font(.caption).lineLimit(1).fixedSize()
            }
            Spacer()
            Image(systemName: "gearshape").font(.system(size: 15))
          }.padding(.horizontal, 11).frame(height: 36)
        }.buttonStyle(Press()).help(office.installed ? "Hook’lar açık · Ayarlar" : "Hook ayarları")
          .padding(.horizontal, 11).padding(.vertical, 8)
      }
    }.frame(width: 280).background(Color.panel)
      .animation(
        reduced ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.17), value: office.current != nil
      )
  }
}

private struct Workspace: View {
  @ObservedObject var office: Office
  @ObservedObject var chat: Chats = .shared
  var title: some View {
    HStack(spacing: 10) {
      if !office.sidebar && !office.mini {
        Tool("sidebar.left", "Listeyi göster") { office.sidebar = true }.keyboardShortcut(
          "s", modifiers: [.command, .control])
      }
      if office.pages > 1 {
        Menu("\(office.floor+1). kat") {
          ForEach(0..<office.pages, id: \.self) { n in
            Button("\(n+1). kat") {
              office.floor = n
              office.choose(nil)
              office.zoom = 100
            }
          }
        }.fixedSize()
      } else {
        Text(office.mini ? "offaice" : "Ofis").font(
          .system(size: office.mini ? 15 : 21, weight: .semibold)
        ).tracking(-0.55)
      }
      if !office.mini {
        Text("\(office.agents.count) ajan").foregroundStyle(Color.dim).font(.system(size: 13))
          .fixedSize()
      }
      if !office.mini && !office.demo {
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 8) {
            Divider().frame(height: 16)
            ProjectMenu(chat: chat).frame(maxWidth: 172)
            if chat.project != nil { ModeMenu(chat: chat) }
          }
          HStack(spacing: 0) {
            ProjectMenu(chat: chat).frame(maxWidth: 120)
            if chat.project != nil { ModeMenu(chat: chat, compact: true) }
          }
          HStack(spacing: 2) {
            ProjectMenu(chat: chat, compact: true).fixedSize()
            if chat.project != nil { ModeMenu(chat: chat, compact: true) }
          }
        }
      }
      Spacer(minLength: 3)
      if !office.mini { ModePicker(office: office).fixedSize() }
      if office.mini && office.demo { Text("Demo").foregroundStyle(Color.dim) }
      if office.mini && !office.demo && chat.mode(for: chat.project) == .full {
        ModeMenu(chat: chat)
      }
      if office.waiting > 0 && (office.mini || !office.sidebar) {
        Button {
          office.choose(office.agents.first { $0.status == "waiting" }?.id)
        } label: {
          Label("\(office.waiting)", systemImage: "hand.raised.fill").padding(6).foregroundStyle(
            Color.accentInk)
        }.buttonStyle(Press(fill: Color.accentSoft))
          .accessibilityLabel("\(office.waiting) ajan yanıt bekliyor")
          .accessibilityHint("Bekleyen ilk ajanın ayrıntılarını açar.")
      }
      Tool(
        office.mini ? "arrow.up.left.and.arrow.down.right" : "pip.enter",
        office.mini ? "Genişlet" : "Mini mod"
      ) { office.toggleWindow?() }.keyboardShortcut("m", modifiers: [.command, .shift])
    }.padding(.horizontal, office.mini ? 13 : 23).frame(height: office.mini ? 44 : 66)
  }
  var controls: some View {
    HStack {
      Button {
        chat.show(office.teamOnly && !office.demo ? Chats.group : nil)
      } label: {
        Label("Sohbetler", systemImage: "bubble.left.and.bubble.right").font(
          .system(size: 12, weight: .semibold)
        ).padding(.horizontal, 12).frame(height: 34)
      }.buttonStyle(Press()).modifier(Paper()).help("Sohbetler ⌘J")
      Button {
        office.sheet = .events
      } label: {
        Image(systemName: "list.bullet.rectangle").frame(width: 34, height: 34)
      }.buttonStyle(Press()).modifier(Paper()).help("Olay günlüğü").accessibilityLabel(
        "Olay günlüğü")
      Tool("chart.bar", "Kullanım raporu ⌘R") { office.sheet = .report }.modifier(Paper())
      Tool(office.showNames ? "tag.fill" : "tag", "Ajan adları") { office.showNames.toggle() }
        .modifier(Paper())
      Tool(office.dark ? "sun.max" : "moon", "Gündüz ve gece") { office.dark.toggle() }.modifier(
        Paper())
      Spacer()
      if office.zoom > 100 {
        ViewThatFits {
          Text("Gezinmek için sürükle").font(.caption).foregroundStyle(Color.dim).fixedSize()
          EmptyView()
        }
        Spacer()
      }
      HStack(spacing: 0) {
        Tool("minus", "Uzaklaştır") { office.zoom -= 25 }.disabled(office.zoom <= 75)
          .keyboardShortcut("-")
        Button {
          office.zoom = 100
        } label: {
          Text("%\(office.zoom)").monospacedDigit().frame(width: 54, height: 30).font(
            .system(size: 12, weight: .medium))
        }.buttonStyle(Press()).help("Görünümü sıfırla")
        Tool("plus", "Yakınlaştır") { office.zoom += 25 }.disabled(office.zoom >= 200)
          .keyboardShortcut("=")
        Divider().frame(height: 16).padding(.horizontal, 4)
        Tool("viewfinder", "Ofisi ortala") { office.scene.zoomTo(office.zoom) }
      }.padding(2).modifier(Paper())
    }.padding(.horizontal, 22).frame(height: 68)
  }
  var body: some View {
    VStack(spacing: 0) {
      title
      Room(scene: office.scene).aspectRatio(384.0 / 240, contentMode: .fit).frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
      if !office.mini { controls }
    }.background(GridPaper())
  }
}

struct OfficeView: View {
  @ObservedObject var office: Office
  var body: some View {
    HStack(spacing: 0) {
      if !office.mini && office.sidebar {
        Sidebar(office: office)
        Color.line.frame(width: 1)
      }
      Workspace(office: office)
    }.background(Color.canvas).foregroundStyle(Color.ink).tint(Color.accent)
      .sheet(item: $office.sheet) { panel in Panel(office: office, sheet: panel) }
      .preferredColorScheme(office.dark ? .dark : .light)
  }
}
