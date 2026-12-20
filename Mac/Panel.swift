import SwiftUI

struct Panel: View {
  @ObservedObject var office: Office
  let sheet: Sheet
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Text(sheet == .settings ? "Ayarlar" : "Olay günlüğü").font(
          .system(size: 19, weight: .semibold))
        Spacer()
        Tool("xmark", "Kapat") { office.sheet = nil }.keyboardShortcut(.cancelAction)
      }.padding(.bottom, 16)
      Divider()
      if sheet == .settings {
        VStack(alignment: .leading, spacing: 20) {
          HStack {
            Label("Koyu görünüm", systemImage: "moon").fontWeight(.medium)
            Spacer()
            Toggle("Koyu görünüm", isOn: $office.dark).labelsHidden()
          }
          HStack {
            Label("Bekleme bildirimleri", systemImage: "bell").fontWeight(.medium)
            Spacer()
            Toggle(
              "Bekleme bildirimleri",
              isOn: Binding(get: { !office.muted }, set: { office.muted = !$0 })
            ).labelsHidden()
          }
          Divider()
          HStack {
            Text("Claude Code").font(.headline)
            Spacer()
            Circle().fill(office.installed ? Color.mintInk : Color.dim).frame(width: 7, height: 7)
            Text(office.installed ? "Hook’lar açık" : "Yerel kayıtlar").foregroundStyle(Color.dim)
          }
          Text(
            "Hook’lar izin isteklerini ve alt ajanları ofise iletir. Mevcut settings.json önce yedeklenir. Değişiklikler yeni oturumlarda geçerli olur."
          ).foregroundStyle(Color.dim).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
          Button(office.installed ? "Hook’ları kaldır" : "Hook’ları kur") {
            office_configure(!office.installed)
          }.controlSize(.large)
          if let error = office.error { Text(error).foregroundStyle(Color.amber) }
        }.toggleStyle(.switch).padding(.top, 22)
      } else {
        let list =
          office.demo
          ? office.samples.map { LogEntry(id: $0.id, label: $0.label, ts: $0.start) }.sorted {
            $0.ts > $1.ts
          } : office.logs
        if list.isEmpty {
          Text("Yeni Claude Code olayları burada görünecek.").foregroundStyle(Color.dim).frame(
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
                    office.agents.first { $0.id == entry.id }?.title ?? String(entry.id.prefix(12))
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
    }.padding(24).frame(width: 460).background(Color.panel).foregroundStyle(Color.ink).tint(
      Color.rust
    )
    .preferredColorScheme(office.dark ? .dark : .light)
  }
}
