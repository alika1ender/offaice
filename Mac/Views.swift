import SwiftUI

private struct AgentLine: View {
  let agent: Agent
  var body: some View {
    HStack(spacing: 10) {
      Image(decorative: Art.frame(agent, agent.pose), scale: 1).interpolation(.none).resizable()
        .scaledToFit()
        .frame(width: 44, height: 44)
      VStack(alignment: .leading, spacing: 5) {
        Text(agent.title).font(.system(size: 14, weight: .semibold)).lineLimit(1).truncationMode(
          .middle)
        HStack(spacing: 5) {
          Image(
            systemName: agent.status == "waiting"
              ? "hand.raised.fill"
              : agent.status == "idle"
                ? "moon.zzz"
                : agent.status == "thinking"
                  ? "ellipsis.bubble" : agent.tool == "Bash" ? "terminal" : "doc.text"
          ).font(.system(size: 11, weight: .medium))
          Text(
            agent.status == "waiting" && !agent.tool.isEmpty
              ? agent.tool + " · Bekliyor" : agent.label
          ).lineLimit(1)
        }.font(.system(size: 12, weight: .medium)).foregroundStyle(agent.tint)
      }
      Spacer(minLength: 0)
      TimelineView(.periodic(from: .now, by: 30)) { context in
        let minutes = max(0, Int(context.date.timeIntervalSince1970) - agent.start) / 60
        Text(minutes < 1 ? "<1 dk" : minutes < 60 ? "\(minutes) dk" : "\(minutes/60) sa").font(
          .system(size: 11)
        ).monospacedDigit().foregroundStyle(Color.dim)
      }.fixedSize()
    }.padding(.leading, 5).padding(.trailing, 12).frame(height: 61)
  }
}

private struct AgentDetail: View {
  let a: Agent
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
      if !a.message.isEmpty {
        Text(a.message).foregroundStyle(Color.amber).fixedSize(horizontal: false, vertical: true)
          .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(
            Color.notice, in: RoundedRectangle(cornerRadius: 10))
      }
      field("Son istek", a.prompt)
      Divider()
      field("Son araç", a.tool)
      field("Klasör", a.cwd)
      field("Tahmini API maliyeti", a.cost.map { String(format: "$%.4f", $0) } ?? "Bilinmiyor")
      field("Oturum kimliği", a.id)
    }.padding(.horizontal, 22).padding(.bottom, 18)
  }
}

private struct Sidebar: View {
  @ObservedObject var office: Office
  @Environment(\.accessibilityReduceMotion) var reduced
  func group(_ title: String, _ agents: [Agent], waiting: Bool) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 7) {
        SectionLabel(title)
        Text("\(agents.count)").font(.system(size: 11, weight: .semibold, design: .rounded))
          .foregroundStyle(waiting ? Color.amber : Color.dim).monospacedDigit()
      }.padding(.leading, 11).padding(.bottom, 6)
      ForEach(agents) { a in
        Button {
          office.choose(a.id)
        } label: {
          AgentLine(agent: a)
            .overlay(alignment: .leading) {
              if waiting { Capsule().fill(Color.rust).frame(width: 3, height: 26) }
            }
        }.buttonStyle(Press(fill: waiting ? Color.notice : .clear, radius: 10)).help(a.cwd)
          .onHover { hovering in office.scene.highlight(hovering ? a.id : nil) }
      }
    }.padding(.horizontal, 11)
  }
  var empty: some View {
    VStack(alignment: .leading, spacing: 13) {
      Image(systemName: "terminal").font(.system(size: 22, weight: .medium)).foregroundStyle(
        Color.dim)
      Text("Henüz oturum yok").font(.title3.bold())
      Text("Terminal’de bir Claude Code oturumu aç. Ajanın burada görünecek.").foregroundStyle(
        Color.dim
      ).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
      Button {
        office.toggleDemo()
      } label: {
        Label("Demoyu dene", systemImage: "play.fill").font(.system(size: 12, weight: .semibold))
          .foregroundStyle(Color.panel).padding(.horizontal, 14).frame(height: 32)
      }.buttonStyle(Press(fill: .ink))
    }.padding(.horizontal, 22).padding(.top, 16)
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 9) {
        Image(nsImage: Art.image("logo")).interpolation(.none).resizable().frame(
          width: 32, height: 32)
        Text("Pixel Office").font(.system(size: 19, weight: .bold, design: .rounded)).tracking(-0.6)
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
        ScrollView { AgentDetail(a: a) }.transition(.opacity)
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: 25) {
            if office.agents.isEmpty { empty }
            let waiting = office.agents.filter { $0.status == "waiting" }
            let others = office.agents.filter { $0.status != "waiting" }
            if !waiting.isEmpty { group("YANIT GEREKLİ", waiting, waiting: true) }
            if !others.isEmpty {
              group(waiting.isEmpty ? "AJANLAR" : "DİĞER AJANLAR", others, waiting: false)
            }
          }.padding(.vertical, 24).frame(maxWidth: .infinity, alignment: .leading)
        }.transition(.opacity)
      }
      if let error = office.error {
        Text(error).foregroundStyle(Color.amber).font(.callout).padding(12)
      }
      if !office.agents.isEmpty {
        Divider()
        Usage(agents: office.current.map { [$0] } ?? office.agents)
      }
      Divider()
      Button {
        office.sheet = .settings
      } label: {
        HStack(spacing: 9) {
          Circle().fill(office.installed ? Color.mintInk : Color.dim).frame(width: 7, height: 7)
          Text("Claude Code").font(.system(size: 13, weight: .medium))
          if !office.installed { Text("Hook’ları kur").foregroundStyle(Color.amber).font(.caption) }
          Spacer()
          Image(systemName: "gearshape").font(.system(size: 15))
        }.padding(.horizontal, 11).frame(height: 36)
      }.buttonStyle(Press()).help(office.installed ? "Hook’lar açık · Ayarlar" : "Hook ayarları")
        .padding(.horizontal, 11).padding(.vertical, 8)
    }.frame(width: 272).background(Color.panel)
      .animation(
        reduced ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.17), value: office.current != nil
      )
  }
}

private struct Workspace: View {
  @ObservedObject var office: Office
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
        Text(office.mini ? "Pixel Office" : "Ofis").font(
          .system(size: office.mini ? 15 : 21, weight: .semibold)
        ).tracking(-0.55)
      }
      if !office.mini {
        Text("\(office.agents.count) ajan").foregroundStyle(Color.dim).font(.system(size: 13))
          .fixedSize()
      }
      Spacer()
      if !office.mini { ModePicker(office: office) }
      if office.mini && office.demo { Text("Demo").foregroundStyle(Color.dim) }
      if office.waiting > 0 && (office.mini || !office.sidebar) {
        Button {
          office.choose(office.agents.first { $0.status == "waiting" }?.id)
        } label: {
          Label("\(office.waiting)", systemImage: "hand.raised.fill").padding(6).foregroundStyle(
            Color.amber)
        }.buttonStyle(Press(fill: Color.notice))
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
        office.sheet = .events
      } label: {
        Label("Olay günlüğü", systemImage: "list.bullet.rectangle").font(
          .system(size: 12, weight: .medium)
        ).padding(.horizontal, 12).frame(height: 34)
      }.buttonStyle(Press()).modifier(Paper())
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
      Room(scene: office.scene).frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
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
    }.background(Color.canvas).foregroundStyle(Color.ink).tint(Color.rust)
      .sheet(item: $office.sheet) { panel in Panel(office: office, sheet: panel) }
      .preferredColorScheme(office.dark ? .dark : .light)
  }
}
