import SwiftUI

struct UsageEntry: Decodable {
  let day, project, model: String
  let input, output, unpriced: Int
  let cost: Double
}
struct WorkEntry: Decodable, Identifiable {
  let id, day, cwd, branch, title, first, last: String
  let prompts: Int
  let files: [String]
  let cost: Double
  var project: String { (cwd as NSString).lastPathComponent }
}
struct UsageReport: Decodable {
  let today: String
  let entries: [UsageEntry]
  let work: [WorkEntry]
}
func reportResult(_ ptr: UnsafePointer<CChar>?, _ count: Int) {
  guard let ptr else { return }
  let result = try? JSONDecoder().decode(UsageReport.self, from: Data(bytes: ptr, count: count))
  DispatchQueue.main.async { Ledger.shared.receive(result) }
}

/// Spending and finished work, computed from the transcripts on this Mac.
final class Ledger: ObservableObject {
  static let shared = Ledger()
  @Published var report: UsageReport?
  @Published var loading = false
  @Published var budget = UserDefaults.standard.double(forKey: "budget") {
    didSet {
      UserDefaults.standard.set(budget, forKey: "budget")
      check()
    }
  }
  private var timer: Timer?
  /// The day and share of the budget that was last announced.
  private var warned = ("", 0)
  func start() {
    refresh()
    timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
      self?.refresh()
    }
  }
  func refresh() {
    guard !loading else { return }
    loading = true
    office_report(reportResult)
  }
  func receive(_ value: UsageReport?) {
    loading = false
    if let value { report = value }
    check()
  }
  var today: Double { cost(report?.today ?? "") }
  func cost(_ day: String) -> Double {
    (report?.entries ?? []).filter { $0.day == day }.reduce(0) { $0 + $1.cost }
  }
  func check() {
    guard budget > 0, let day = report?.today else { return }
    let level = today >= budget ? 100 : today >= budget * 0.8 ? 80 : 0
    guard level > (warned.0 == day ? warned.1 : 0) else { return }
    warned = (day, level)
    Alerts.shared.post(
      level == 100 ? "Günlük bütçe aşıldı" : "Günlük bütçenin %80’i doldu",
      "Bugün \(Self.money(today)) / \(Self.money(budget))")
  }
  static func money(_ v: Double) -> String { String(format: v >= 100 ? "$%.0f" : "$%.2f", v) }
  static func days(_ count: Int, until today: String) -> [String] {
    let f = DateFormatter()
    f.calendar = Calendar(identifier: .gregorian)
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    guard let end = f.date(from: today) else { return [] }
    return (0..<count).reversed().compactMap {
      f.calendar.date(byAdding: .day, value: -$0, to: end).map(f.string)
    }
  }
  static func label(_ day: String) -> String {
    let p = day.split(separator: "-")
    return p.count == 3 ? "\(Int(p[2]) ?? 0).\(p[1])" : day
  }
  /// A daily summary to paste into a stand-up message.
  static func markdown(_ report: UsageReport) -> String {
    let work = report.work.filter { $0.day == report.today }
    var out = "## Ajan günlüğü · \(report.today)\n"
    for (project, list) in Dictionary(grouping: work, by: \.project).sorted(by: { $0.key < $1.key })
    {
      out += "\n### \(project)\n"
      for w in list {
        let branch = w.branch.isEmpty || w.branch == "HEAD" ? "" : " `\(w.branch)`"
        out += "- \(w.title)\(branch) · \(w.first)–\(w.last) · \(w.files.count) dosya\n"
      }
    }
    return work.isEmpty ? out + "\nBugün oturum yok.\n" : out
  }
}

private struct DailyBars: View {
  let days: [String]
  let values: [Double]
  let budget: Double
  @State private var hover: Int?
  var body: some View {
    let top = max(values.max() ?? 0, budget, 0.01)
    let shown = hover ?? values.count - 1
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("Son \(days.count) gün").fontWeight(.medium)
        Spacer()
        if days.indices.contains(shown) {
          Text("\(Ledger.label(days[shown])) · \(Ledger.money(values[shown]))").monospacedDigit()
            .foregroundStyle(Color.dim)
        }
      }.font(.system(size: 12))
      GeometryReader { geo in
        HStack(alignment: .bottom, spacing: 2) {
          ForEach(days.indices, id: \.self) { i in
            ZStack(alignment: .bottom) {
              Color.clear
              UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4)
                .fill(Color.accent.opacity(hover == nil || hover == i ? 1 : 0.45))
                .frame(height: values[i] > 0 ? max(2, geo.size.height * values[i] / top) : 0)
            }.contentShape(Rectangle()).onHover { hover = $0 ? i : hover == i ? nil : hover }
              .accessibilityElement().accessibilityLabel(days[i])
              .accessibilityValue(Ledger.money(values[i]))
          }
        }
        if budget > 0 {
          Path { p in
            let y = geo.size.height * (1 - budget / top)
            p.move(to: CGPoint(x: 0, y: y))
            p.addLine(to: CGPoint(x: geo.size.width, y: y))
          }.stroke(Color.ink.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            .allowsHitTesting(false)
        }
      }.frame(height: 92).overlay(alignment: .bottom) { Color.line.frame(height: 1).offset(y: 1) }
      HStack {
        Text(days.first.map(Ledger.label) ?? "")
        Spacer()
        if budget > 0 { Text("Kesikli çizgi: günlük bütçe") }
        Spacer()
        Text("Bugün")
      }.font(.system(size: 11)).foregroundStyle(Color.dim)
    }
  }
}

struct ReportView: View {
  @ObservedObject var office: Office
  @ObservedObject var ledger: Ledger = .shared
  @State private var copied = false
  @State private var issue: String?
  func tile(_ name: String, _ value: String, _ note: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(name).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.dim)
      Text(value).font(.system(size: 23, weight: .semibold, design: .rounded))
      Text(note).font(.system(size: 11)).foregroundStyle(Color.dim).lineLimit(1)
    }.padding(13).frame(maxWidth: .infinity, alignment: .leading)
      .background(Color.canvas, in: RoundedRectangle(cornerRadius: 10))
  }
  func table(_ title: String, _ rows: [(String, Double)]) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      SectionLabel(title)
      ForEach(rows.prefix(6), id: \.0) { row in
        HStack {
          Text(row.0).lineLimit(1).truncationMode(.middle)
          Spacer()
          Text(Ledger.money(row.1)).monospacedDigit().foregroundStyle(Color.dim)
        }.font(.system(size: 13))
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
  func grouped(_ entries: [UsageEntry], _ key: (UsageEntry) -> String) -> [(String, Double)] {
    Dictionary(grouping: entries, by: key).map { ($0, $1.reduce(0) { $0 + $1.cost }) }
      .filter { $0.1 >= 0.005 }.sorted { $0.1 > $1.1 }
  }
  func line(_ w: WorkEntry) -> some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text(w.title.isEmpty ? w.project : w.title).fontWeight(.medium).lineLimit(1)
        Text(
          "\(w.project) · \(w.first)–\(w.last) · \(w.files.count) dosya · \(Ledger.money(w.cost))"
        ).font(.system(size: 11)).foregroundStyle(Color.dim).lineLimit(1)
      }
      Spacer(minLength: 0)
      if let live = office.real.first(where: { $0.id == w.id }) {
        Button("Aç") {
          office.sheet = nil
          if office.demo { office.toggleDemo() }
          office.teamOnly = false
          office.choose(live.id)
        }
      } else {
        Button("Sürdür") { issue = Terminal.resume(w.id, w.cwd) }.help(
          "Oturumu terminalde claude --resume ile açar.")
      }
    }.padding(.vertical, 7)
  }
  var body: some View {
    if let r = ledger.report {
      let days = Ledger.days(30, until: r.today)
      let values = days.map(ledger.cost)
      let week = Set(days.suffix(7))
      let recent = r.entries.filter { week.contains($0.day) }
      let work = r.work.filter { $0.day == r.today }
      ScrollView {
        VStack(alignment: .leading, spacing: 22) {
          HStack(spacing: 10) {
            tile(
              "Bugün", Ledger.money(ledger.today),
              ledger.budget > 0
                ? "Bütçe " + Ledger.money(ledger.budget) : "\(work.count) oturum")
            tile("Son 7 gün", Ledger.money(values.suffix(7).reduce(0, +)), "Bugün dahil")
            tile("Son 30 gün", Ledger.money(values.reduce(0, +)), "Bugün dahil")
          }
          DailyBars(days: days, values: values, budget: ledger.budget)
          HStack(alignment: .top, spacing: 28) {
            table("7 GÜN · PROJE", grouped(recent) { ($0.project as NSString).lastPathComponent })
            table(
              "7 GÜN · MODEL",
              grouped(recent) { $0.model.replacingOccurrences(of: "claude-", with: "") })
          }
          VStack(alignment: .leading, spacing: 4) {
            HStack {
              SectionLabel("BUGÜNKÜ OTURUMLAR")
              Spacer()
              Button(copied ? "Kopyalandı" : "Özeti kopyala") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(Ledger.markdown(r), forType: .string)
                copied = true
              }.help("Gün özetini Markdown olarak panoya kopyalar.")
            }
            if work.isEmpty {
              Text("Bugün oturum yok.").foregroundStyle(Color.dim).padding(.vertical, 10)
            }
            ForEach(work) { w in
              line(w)
              Divider()
            }
            if let issue { Text(issue).foregroundStyle(Color.danger).font(.callout) }
          }
          Text(
            "Tutarlar standart API fiyatlarının karşılığıdır. Abonelik kullanıyorsan faturanı göstermez."
              + (r.entries.contains { $0.unpriced > 0 }
                ? " Fiyatı bilinmeyen modeller toplama dahil değildir." : "")
          ).font(.system(size: 11)).foregroundStyle(Color.dim)
            .fixedSize(horizontal: false, vertical: true)
        }.padding(.top, 18).padding(.trailing, 12)
      }.frame(height: 520).onAppear { ledger.refresh() }
    } else {
      ProgressView("Kayıtlar okunuyor…").frame(maxWidth: .infinity, minHeight: 200)
        .onAppear { ledger.refresh() }
    }
  }
}
