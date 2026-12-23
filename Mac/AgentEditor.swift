import SwiftUI
import UniformTypeIdentifiers

enum Portrait {
  static let names = [
    "Kerem", "Ada", "Mert", "Defne", "Deniz", "Lina", "Emre", "Ece", "Can", "Selin", "Leo", "İpek",
    "Eren", "Duru", "Ozan", "Mina",
  ]
  static func tone(_ id: Int) -> Color {
    let colors = [0xb5dacc, 0xf0c39f, 0xb7d2e6, 0xe6baaa, 0xbad2bc, 0xf2d58d, 0xb6cbd8, 0xe5bbb6]
    return Color(colors[id % colors.count])
  }
}

struct Head: View {
  let index: Int
  var size: CGFloat = 36
  var body: some View {
    Image(decorative: Art.portrait(index), scale: 1).interpolation(.none).resizable()
      .scaledToFill().frame(width: size, height: size)
      .background(Portrait.tone(index), in: RoundedRectangle(cornerRadius: size * 0.32))
      .clipShape(RoundedRectangle(cornerRadius: size * 0.32))
      .overlay(RoundedRectangle(cornerRadius: size * 0.32).strokeBorder(.black.opacity(0.09)))
  }
}
struct PortraitPicker: View {
  @Binding var index: Int
  @State private var open = false
  var body: some View {
    Button {
      open.toggle()
    } label: {
      Head(index: index, size: 68)
        .overlay(alignment: .bottomTrailing) {
          Image(systemName: "pencil").font(.system(size: 12, weight: .semibold)).foregroundStyle(
            Color.ink
          )
          .padding(5).background(Color.panel, in: Circle()).overlay(Circle().stroke(Color.line))
          .offset(x: 3, y: 3)
        }
    }.buttonStyle(Press()).help("Karakteri değiştir").accessibilityLabel("Karakteri değiştir")
      .popover(isPresented: $open, arrowEdge: .trailing) {
        VStack(alignment: .leading, spacing: 12) {
          Text("Ofis karakteri").font(.headline)
          LazyVGrid(columns: Array(repeating: GridItem(.fixed(64)), count: 4), spacing: 10) {
            ForEach(Portrait.names.indices, id: \.self) { n in
              Button {
                index = n
                open = false
              } label: {
                Head(index: n, size: 56).padding(3)
                  .overlay(
                    RoundedRectangle(cornerRadius: 20).strokeBorder(
                      index == n ? Color.accent : Color.clear, lineWidth: 2))
              }.buttonStyle(Press()).accessibilityLabel(Portrait.names[n])
            }
          }
        }.padding(16)
      }
  }
}

struct EditorTitle: View {
  let title: String
  let caption: String
  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(title).font(.system(size: 21, weight: .semibold)).tracking(-0.5)
      Text(caption).foregroundStyle(Color.dim).font(.callout)
    }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 23).padding(
      .vertical, 17)
  }
}
struct FieldLabel<Content: View>: View {
  let title: String
  @ViewBuilder var content: () -> Content
  init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
    self.title = title
    self.content = content
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.dim)
      content()
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct EffortMenu: View {
  let person: Persona
  let update: (Effort) -> Void
  var body: some View {
    Menu {
      ForEach(Effort.levels(for: person.provider)) { e in
        Button {
          update(e)
        } label: {
          if person.level == e { Label(e.label, systemImage: "checkmark") } else { Text(e.label) }
        }
      }
    } label: {
      Label(person.level.label, systemImage: "gauge.with.dots.needle.50percent")
    }
    .fixedSize().help("Efor · " + person.level.label)
  }
}

struct SkillEditor: View {
  @ObservedObject var chat: Chats
  @State var item: Skill
  @Binding var ids: [String]
  @Environment(\.dismiss) var dismiss
  @State private var confirm = false
  @State private var issue = ""
  var existing: Bool { chat.directory.skills.contains { $0.id == item.id } }
  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      Text(existing ? "Skill’i düzenle" : "Skill oluştur").font(.title2.bold())
      FieldLabel("Ad") { TextField("Örn. Tasarım sistemi", text: $item.title) }
      FieldLabel("Talimatlar") {
        TextEditor(text: $item.content).font(.body).frame(height: 180).padding(8)
          .background(.background, in: RoundedRectangle(cornerRadius: 8))
      }
      Text(
        issue.isEmpty
          ? "Kütüphaneye kaydedilir. Bu skill’i kullanan tüm ajanlar sonraki görevde güncel metni alır."
          : issue
      )
      .foregroundStyle(issue.isEmpty ? Color.dim : Color.danger).fixedSize(
        horizontal: false, vertical: true)
      HStack {
        Button("Dosyadan al…") {
          let panel = NSOpenPanel()
          panel.allowedContentTypes = [.plainText, UTType(filenameExtension: "md") ?? .text]
          if panel.runModal() == .OK, let url = panel.url {
            do {
              let file = Skill("file", url.lastPathComponent, "", path: url.path)
              item.content = try Skills.read(file)
              if item.title.isEmpty {
                item.title =
                  url.deletingPathExtension().lastPathComponent == "SKILL"
                  ? url.deletingLastPathComponent().lastPathComponent
                  : url.deletingPathExtension().lastPathComponent
              }
              issue = ""
            } catch { issue = error.localizedDescription }
          }
        }
        if existing {
          Button("Sil", role: .destructive) { confirm = true }.confirmationDialog(
            "Bu skill tüm ajanlardan ve şablonlardan kaldırılacak.", isPresented: $confirm
          ) {
            Button("Sil", role: .destructive) {
              chat.deleteSkill(item.id)
              ids.removeAll { $0 == item.id }
              dismiss()
            }
          }
        }
        Spacer()
        Button("İptal") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Kaydet") {
          item.title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
          chat.installSkill(item)
          if !ids.contains(item.id) { ids.append(item.id) }
          dismiss()
        }.keyboardShortcut(.defaultAction).disabled(
          item.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || item.content.utf8.count > 256 * 1024)
      }
    }.padding(21).frame(width: 510)
  }
}
struct SkillPreview: View {
  let item: Skill
  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      Text(item.title).font(.headline)
      if let path = item.path {
        Text((path as NSString).abbreviatingWithTildeInPath).font(.caption).foregroundStyle(
          Color.dim
        ).textSelection(.enabled)
      }
      ScrollView {
        Text(verbatim: (try? Skills.read(item)) ?? "Dosya okunamadı.").textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true).frame(
            maxWidth: .infinity, alignment: .leading)
      }.frame(maxHeight: item.path == nil ? 105 : 255)
    }.padding(18).frame(width: 360)
  }
}

struct SkillBrowser: View {
  @ObservedObject var chat: Chats
  @Binding var ids: [String]
  let preset: Specialty
  @State private var query = ""
  @State private var edit: Skill?
  @State private var preview: String?
  var options: [Skill] {
    var list = chat.skillList
    let missing = ids.filter { id in !list.contains { $0.id == id } }
    list += missing.map { Skill($0, "Bulunamadı · " + $0, "") }
    return list.filter {
      query.isEmpty || ($0.title + " " + $0.id).localizedCaseInsensitiveContains(query)
    }
    .sorted { lhs, rhs in
      func order(_ item: Skill) -> Int {
        if let i = preset.skills.firstIndex(of: item.id) { return i }
        return item.custom ? 10 : item.path != nil ? 20 : 30
      }
      let a = order(lhs)
      let b = order(rhs)
      return a == b ? lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending : a < b
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("Skill’ler").font(.headline)
        Text("\(ids.count) seçili").font(.caption).foregroundStyle(Color.dim)
        Spacer()
        Button("Önerilenler") { ids = preset.skills }.font(.callout).buttonStyle(.link)
        Tool("arrow.clockwise", "Yerel skill’leri yenile") { chat.catalog = Skills.discover() }
      }
      TextField("Skill ara", text: $query).textFieldStyle(.roundedBorder)
      ScrollView {
        LazyVStack(spacing: 1) {
          if options.isEmpty { Text("Eşleşen skill yok.").foregroundStyle(Color.dim).padding() }
          ForEach(options) { item in
            let on = ids.contains(item.id)
            HStack(spacing: 4) {
              Button {
                if on { ids.removeAll { $0 == item.id } } else { ids.append(item.id) }
              } label: {
                HStack(spacing: 9) {
                  Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(
                    on ? Color.mintInk : Color.dim.opacity(0.5))
                  Text(item.title).font(.system(size: 13, weight: on ? .medium : .regular))
                    .lineLimit(1)
                  Spacer(minLength: 3)
                  Text(item.origin).foregroundStyle(Color.dim).font(.caption)
                }.padding(.horizontal, 6).frame(height: 32)
              }.buttonStyle(Press()).accessibilityValue(on ? "Seçili" : "Seçili değil")
              if item.custom {
                Tool("pencil", "Skill’i düzenle") { edit = item }
              } else {
                Tool("info.circle", "Talimatları göster") { preview = item.id }
                  .popover(
                    isPresented: Binding(
                      get: { preview == item.id }, set: { if !$0 { preview = nil } })
                  ) { SkillPreview(item: item) }
              }
            }.foregroundStyle(Color.ink)
          }
        }
      }
      Divider()
      HStack {
        Button {
          edit = Skill("personal." + UUID().uuidString, "", "")
        } label: {
          Label("Skill oluştur", systemImage: "plus")
        }
        Spacer()
        Button("Seçimi kaldır") { ids = [] }.buttonStyle(.link).disabled(ids.isEmpty)
      }
      Text("Seçili talimatlar görevle birlikte ajanın sağlayıcısına iletilir.").font(.caption)
        .foregroundStyle(Color.dim).fixedSize(horizontal: false, vertical: true)
    }.sheet(item: $edit) { item in SkillEditor(chat: chat, item: item, ids: $ids) }
  }
}

struct TemplateMenu: View {
  @ObservedObject var chat: Chats
  @Binding var agent: Persona
  @State private var naming = false
  @State private var name = ""
  @State private var removing: Persona?
  var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
  var duplicate: Bool {
    chat.templates.contains { $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }
  }
  var body: some View {
    Menu {
      Button("Ayarları şablon olarak kaydet…") {
        name = chat.unique(agent.roleLabel, chat.templates.map(\.name))
        naming = true
      }.disabled(
        agent.instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
          || !agent.selectedSkills.allSatisfy { id in chat.skillList.contains { $0.id == id } })
      if !chat.templates.isEmpty {
        Divider()
        ForEach(chat.templates) { t in
          Button {
            agent.applyTemplate(t)
          } label: {
            Label(t.name + " · " + t.provider, systemImage: t.specialty.icon)
          }.disabled(
            t.role != "Orchestrator" && chat.archive.profiles.contains { $0.parent == agent.id })
        }
        Divider()
        Menu("Şablon sil") {
          ForEach(chat.templates) { t in
            Button(t.name) { removing = t }
          }
        }
      }
    } label: {
      Label("Şablonlarım", systemImage: "square.on.square")
    }.fixedSize().disabled(chat.readOnly || !chat.busy.isEmpty)
      .alert("Ajan şablonu oluştur", isPresented: $naming) {
        TextField("Şablon adı", text: $name)
        Button("İptal", role: .cancel) {}
        Button("Kaydet") { chat.saveTemplate(agent, as: trimmed) }.disabled(
          trimmed.isEmpty || duplicate)
      } message: {
        Text(
          duplicate
            ? "Bu ad kullanılıyor. Başka bir ad seç."
            : "Karakter, motor, rol, efor, talimatlar ve seçili skill’ler saklanır. Ajan adı ve yöneticisi değişmez."
        )
      }
      .confirmationDialog(
        "“\(removing?.name ?? "")” şablonu silinsin mi? Mevcut ajanların ayarları korunur.",
        isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
        presenting: removing
      ) { value in
        Button("Şablonu sil", role: .destructive) { chat.removeTemplate(value.id) }
      }
  }
}

struct RoleEditor: View {
  @ObservedObject var chat: Chats
  @State var agent: Persona
  var onComplete: ((Persona?) -> Void)? = nil
  func close(_ value: Persona? = nil) {
    if let onComplete { onComplete(value) } else { chat.editing = nil }
  }
  @State private var confirm = false
  @State private var saved: [String: Persona] = [:]
  var existing: Bool { chat.profile(agent.id) != nil }
  var ids: Binding<[String]> { Binding(get: { agent.selectedSkills }, set: { agent.skills = $0 }) }
  var conflict: Bool {
    chat.archive.profiles.contains {
      $0.id != agent.id
        && $0.name.localizedCaseInsensitiveCompare(
          agent.name.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame
    }
  }
  var valid: Bool {
    !agent.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !conflict
      && !agent.instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && !chat.readOnly
      && agent.selectedSkills.allSatisfy { id in chat.skillList.contains { $0.id == id } }
  }
  func choose(_ role: String) {
    saved[agent.role] = agent
    if let draft = saved[role] {
      agent.role = role
      agent.instructions = draft.instructions
      agent.skills = draft.skills
      agent.avatar = draft.avatar
      agent.effort = draft.effort
    } else {
      agent.use(Specialty.find(role))
    }
    if agent.role == "Orchestrator" { agent.parent = "" }
    if !Effort.levels(for: agent.provider).contains(agent.level) { agent.effort = .xhigh }
  }
  var identity: some View {
    HStack(spacing: 16) {
      PortraitPicker(index: Binding(get: { agent.appearance }, set: { agent.avatar = $0 }))
      FieldLabel("Ajan adı") {
        TextField("Örn. " + Portrait.names[agent.appearance], text: $agent.name)
          .textFieldStyle(.roundedBorder).controlSize(.large)
      }
    }
  }
  var form: some View {
    VStack(alignment: .leading, spacing: 15) {
      identity
      FieldLabel("Motor") {
        Picker(
          "Motor",
          selection: Binding(
            get: { agent.provider },
            set: { new in
              agent.engine = new
              if !Effort.levels(for: new).contains(agent.level) { agent.effort = .xhigh }
            })
        ) {
          Text("Codex").tag("Codex")
          Text("Claude Code").tag("Claude")
        }.labelsHidden().pickerStyle(.segmented)
      }
      HStack(spacing: 12) {
        FieldLabel("Rol") {
          Picker("Rol", selection: Binding(get: { agent.role }, set: choose)) {
            ForEach(Specialty.all) { item in Label(item.label, systemImage: item.icon).tag(item.id)
            }
          }.labelsHidden().frame(maxWidth: .infinity)
            .disabled(chat.archive.profiles.contains { $0.parent == agent.id })
        }
        FieldLabel("Efor") {
          Picker("Efor", selection: Binding(get: { agent.level }, set: { agent.effort = $0 })) {
            ForEach(Effort.levels(for: agent.provider)) { e in Text(e.label).tag(e) }
          }.labelsHidden().frame(maxWidth: .infinity)
        }
      }
      if agent.role == "Custom" {
        FieldLabel("Özel rol adı") {
          TextField(
            "Örn. Oyun tasarımcısı",
            text: Binding(get: { agent.customRole ?? "" }, set: { agent.customRole = $0 }))
        }
      }
      if agent.role != "Orchestrator" {
        FieldLabel("Bağlı olduğu ajan") {
          Picker("Yönetici", selection: $agent.parent) {
            Text("Bağımsız").tag("")
            ForEach(chat.archive.profiles.filter { $0.role == "Orchestrator" && $0.id != agent.id })
            { p in Text(p.name).tag(p.id) }
          }.labelsHidden()
        }
      }
      FieldLabel("Görev ve talimatlar") {
        TextEditor(text: $agent.instructions).font(.system(size: 13)).lineSpacing(3)
          .scrollContentBackground(.hidden).frame(minHeight: 93).padding(8)
          .background(Color.canvas, in: RoundedRectangle(cornerRadius: 9))
          .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.line))
      }
      Button("Rolün varsayılanlarını yükle") { agent.use(agent.specialty) }.buttonStyle(.link).font(
        .caption)
    }.textFieldStyle(.roundedBorder)
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack {
        EditorTitle(
          title: existing ? "Ajanı düzenle" : "Ajan oluştur",
          caption: "Bir rol seç. Karakteri, eforu ve skill’leri kendine göre değiştir.")
        TemplateMenu(chat: chat, agent: $agent).padding(.trailing, 22)
      }
      Divider()
      HStack(spacing: 0) {
        ScrollView { form.padding(22) }.frame(width: 393)
        Divider()
        SkillBrowser(chat: chat, ids: ids, preset: agent.specialty).padding(.horizontal, 20)
          .padding(.vertical, 16)
          .background(Color.canvas.opacity(0.6))
      }.frame(height: min(490, max(330, (NSScreen.main?.visibleFrame.height ?? 760) - 222)))
      Divider()
      HStack(spacing: 10) {
        if existing {
          Button("Ajanı kaldır", role: .destructive) { confirm = true }
            .confirmationDialog(
              "Ajanı takımlardan da kaldırmak istiyor musun? İki kişiden az kalan takımlar kaldırılır. Mesajlar saklanır.",
              isPresented: $confirm
            ) {
              Button("Kaldır", role: .destructive) {
                chat.remove(agent.id)
                close()
              }
            }
        }
        if conflict { Text("Bu ad kullanılıyor.").foregroundStyle(Color.danger) }
        if agent.instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
          Text("Talimat ekle.").foregroundStyle(Color.danger)
        }
        Spacer()
        Button("İptal") { close() }.keyboardShortcut(.cancelAction)
        Button(existing ? "Kaydet" : "Ajanı oluştur") {
          agent.name = agent.name.trimmingCharacters(in: .whitespacesAndNewlines)
          chat.upsert(agent, fromTeamEditor: onComplete != nil)
          close(agent)
        }.keyboardShortcut(.defaultAction).disabled(!valid)
      }.padding(.horizontal, 22).frame(height: 60)
    }.frame(width: 765).background(Color.panel).foregroundStyle(Color.ink).tint(Color.accent)
  }
}
