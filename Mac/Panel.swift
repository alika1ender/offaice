import SwiftUI

private struct SettingsPane: View {
  @ObservedObject var office: Office
  @ObservedObject var alerts: Alerts = .shared
  @ObservedObject var ledger: Ledger = .shared
  @State private var tab = 0
  @State private var budget = ""
  @State private var tool = CommandTool.state
  func row(_ title: String, _ icon: String, _ on: Binding<Bool>) -> some View {
    HStack {
      Label(title, systemImage: icon).fontWeight(.medium)
      Spacer()
      Toggle(title, isOn: on).labelsHidden()
    }
  }
  func note(_ text: String) -> some View {
    Text(text).foregroundStyle(Color.dim).lineSpacing(3).font(.callout)
      .fixedSize(horizontal: false, vertical: true)
  }
  func hours(_ title: String, _ value: Binding<Int>) -> some View {
    Picker(title, selection: value) {
      ForEach(0..<24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) }
    }.labelsHidden().fixedSize().accessibilityLabel(title)
  }
  func saveBudget() {
    let value = Double(budget.replacingOccurrences(of: ",", with: ".")) ?? 0
    ledger.budget = value.isFinite ? max(0, value) : 0
    budget = ledger.budget > 0 ? String(format: "%g", ledger.budget) : ""
  }
  @ViewBuilder var general: some View {
    row("Koyu görünüm", "moon", $office.dark)
    HStack {
      Label("Günlük bütçe", systemImage: "dollarsign.circle").fontWeight(.medium)
      Spacer()
      TextField("Kapalı", text: $budget).multilineTextAlignment(.trailing).frame(width: 80)
        .textFieldStyle(.roundedBorder).onSubmit(saveBudget).accessibilityLabel(
          "Günlük bütçe, dolar")
      Text("USD").foregroundStyle(Color.dim)
    }
    note("Harcamanın API karşılığı bütçenin %80’ine ve tamamına ulaşınca haber verir.")
    Divider()
    AccountPane()
  }
  @ViewBuilder var notices: some View {
    row(
      "Yanıt gerektiğinde", "hand.raised",
      Binding(get: { !office.muted }, set: { office.muted = !$0 }))
    row("Uzun iş bittiğinde", "checkmark.circle", $alerts.finished)
    row("Dosya çakışması ve döngüde", "exclamationmark.triangle", $alerts.problems)
    HStack {
      Label("Ses", systemImage: "speaker.wave.2").fontWeight(.medium)
      Spacer()
      Picker("Ses", selection: $alerts.sound) {
        Text("Sessiz").tag("")
        ForEach(Alerts.sounds, id: \.self) { Text($0).tag($0) }
      }.labelsHidden().fixedSize().onChange(of: alerts.sound) { _, name in
        NSSound(named: name)?.play()
      }
    }
    row("Sessiz saatler", "moon.zzz", $alerts.quiet)
    if alerts.quiet {
      HStack {
        Spacer()
        hours("Başlangıç", $alerts.quietFrom)
        Text("–")
        hours("Bitiş", $alerts.quietTo)
      }
    }
    Divider()
    Text("Telefona gönder").font(.headline)
    HStack {
      TextField("https://ntfy.sh/konu", text: $alerts.hook).textFieldStyle(.roundedBorder)
        .accessibilityLabel("Webhook adresi")
      Button("Dene") { alerts.push("offaice", "Deneme bildirimi") }.disabled(
        alerts.hook.isEmpty)
    }
    if !alerts.hookState.isEmpty { Text(alerts.hookState).foregroundStyle(Color.dim) }
    note(
      "ntfy, Slack ve Discord adresleri çalışır. Proje adı ve bildirim metni bu adrese gönderilir. Boşken hiçbir şey gönderilmez."
    )
  }
  @ViewBuilder var connection: some View {
    HStack {
      Text("Claude Code hook’ları").font(.headline)
      Spacer()
      Circle().fill(office.installed ? Color.mintInk : Color.dim).frame(width: 7, height: 7)
      Text(office.installed ? "Açık" : office.outdated ? "Güncelleme var" : "Yerel kayıtlar")
        .foregroundStyle(Color.dim)
    }
    note(
      office.outdated
        ? "Yeni sürüm yalnızca komutları değil, tüm izin isteklerini, soruları ve planları ofise getirir."
        : "Hook’lar izin isteklerini, soruları ve planları ofise getirir. Mevcut settings.json önce yedeklenir. Değişiklikler yeni oturumlarda geçerli olur."
    )
    HStack {
      if !office.installed {
        Button(office.outdated ? "Hook’ları güncelle" : "Hook’ları kur") { office_configure(true) }
          .buttonStyle(.borderedProminent)
      }
      if office.installed || office.outdated {
        Button("Hook’ları kaldır") { office_configure(false) }
      }
    }.controlSize(.large)
    Divider()
    HStack {
      Text("pixel-office komutu").font(.headline)
      Spacer()
      Button(tool == .installed ? "Kaldır" : "Kur") {
        office.error = CommandTool.toggle()
        tool = CommandTool.state
      }.disabled(tool == .foreign)
    }
    note(
      tool == .foreign
        ? "~/.local/bin/pixel-office başka bir dosya. Üzerine yazılmadı."
        : "Betiklerden oturumları listeler, bir ajanın bitmesini bekler ve günün maliyetini gösterir. ~/.local/bin içine bağlantı ekler."
    )
    Divider()
    HStack {
      Text("Bekleyen isteğe git").fontWeight(.medium)
      Spacer()
      Text("⌃⌥⌘O").foregroundStyle(Color.dim)
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      Picker("Bölüm", selection: $tab) {
        Text("Genel").tag(0)
        Text("Bildirimler").tag(1)
        Text("Bağlantı").tag(2)
      }.pickerStyle(.segmented).labelsHidden()
      switch tab {
      case 0: general
      case 1: notices
      default: connection
      }
      if let error = office.error { Text(error).foregroundStyle(Color.danger) }
    }.toggleStyle(.switch).padding(.top, 18).onAppear {
      budget = ledger.budget > 0 ? String(format: "%g", ledger.budget) : ""
      if !office.installed && office.outdated { tab = 2 }
    }.onDisappear(perform: saveBudget)
  }
}

/// Links the bundled command into the user's PATH.
enum CommandTool {
  enum State { case missing, installed, foreign }
  static var link: URL {
    FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      ".local/bin/pixel-office")
  }
  static var source: String? { Bundle.main.path(forResource: "pixel-office", ofType: nil) }
  static var state: State {
    let files = FileManager.default
    if let target = try? files.destinationOfSymbolicLink(atPath: link.path) {
      return target.hasSuffix(".app/Contents/Resources/pixel-office")
        ? (target == source ? .installed : .missing) : .foreign
    }
    return files.fileExists(atPath: link.path) ? .foreign : .missing
  }
  static func toggle() -> String? {
    guard state != .foreign, let source else { return "Komut kurulamadı." }
    let files = FileManager.default
    do {
      let remove = state == .installed
      if (try? files.destinationOfSymbolicLink(atPath: link.path)) != nil {
        try files.removeItem(at: link)
      }
      if !remove {
        try files.createDirectory(
          at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try files.createSymbolicLink(atPath: link.path, withDestinationPath: source)
      }
      return nil
    } catch { return error.localizedDescription }
  }
}

struct Panel: View {
  @ObservedObject var office: Office
  let sheet: Sheet
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Text(sheet == .settings ? "Ayarlar" : sheet == .report ? "Kullanım" : "Olay günlüğü").font(
          .system(size: 19, weight: .semibold))
        Spacer()
        Tool("xmark", "Kapat") { office.sheet = nil }.keyboardShortcut(.cancelAction)
      }.padding(.bottom, 16)
      Divider()
      if sheet == .settings {
        SettingsPane(office: office)
      } else if sheet == .report {
        ReportView(office: office)
      } else {
        let list =
          office.demo
          ? office.samples.map { LogEntry(id: $0.id, label: $0.label, ts: $0.start) }.sorted {
            $0.ts > $1.ts
          } : office.logs
        if list.isEmpty {
          Text("Ajanların son işlemleri burada görünecek.").foregroundStyle(Color.dim).frame(
            maxWidth: .infinity, minHeight: 130)
        } else {
          ScrollView {
            LazyVStack(spacing: 0) {
              ForEach(list.indices, id: \.self) { i in
                let entry = list[i]
                HStack(spacing: 14) {
                  Text(
                    Date(timeIntervalSince1970: TimeInterval(entry.ts)),
                    format: .dateTime.hour().minute().second()
                  ).monospacedDigit().foregroundStyle(Color.dim)
                  Text(
                    office.profiles.first { $0.id == entry.id }?.name
                      ?? office.real.first { $0.id == entry.id }?.title
                      ?? office.agents.first { $0.id == entry.id }?.title
                      ?? String(entry.id.prefix(12))
                  ).lineLimit(1)
                  Spacer()
                  Text(entry.label).foregroundStyle(Color.mintInk).lineLimit(1)
                }.frame(height: 41).help(entry.id)
                Divider()
              }
            }
          }.frame(height: 310)
        }
      }
    }.padding(24).frame(width: sheet == .report ? 680 : 480).background(Color.panel).foregroundStyle(Color.ink).tint(
      Color.accent
    )
    .preferredColorScheme(office.dark ? .dark : .light)
  }
}
