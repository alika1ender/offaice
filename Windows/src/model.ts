export type Status = "idle" | "thinking" | "tool" | "waiting";

/** Field names match the JSON the Rust core sends. */
export interface Agent {
  id: string;
  cwd: string;
  seat: number;
  status: Status;
  tool: string;
  prompt: string;
  message: string;
  start: number;
  input: number;
  output: number;
  cost: number | null;
  parent: string;
}

export const SEATS_PER_FLOOR = 6;
export const now = () => Math.floor(Date.now() / 1000);

export const title = (a: Agent) => a.cwd.split(/[\\/]/).filter(Boolean).at(-1) ?? "Claude Code";

export function label(a: Agent): string {
  if (a.status === "waiting") return "Seni bekliyor";
  if (a.status === "tool") return a.tool;
  return a.status === "idle" ? "Boşta" : "Düşünüyor";
}

/** What an agent is doing, for its speech bubble and list icon. */
export type Activity = "read" | "shell" | "edit" | "think" | "wait" | "idle" | "web" | "team";

export function activity(a: Agent): Activity {
  if (a.status === "waiting") return "wait";
  if (a.status === "idle") return "idle";
  if (a.status === "thinking") return "think";
  const is = (...names: string[]) => names.some((n) => a.tool.includes(n));
  if (is("Bash", "Shell")) return "shell";
  if (is("Web")) return "web";
  if (is("Edit", "Write")) return "edit";
  if (is("Read", "Glob", "Grep", "Search")) return "read";
  return is("Task", "Agent") ? "team" : "think";
}

export function elapsed(seconds: number): string {
  const minutes = Math.floor(Math.max(0, seconds) / 60);
  if (minutes < 1) return "<1 dk";
  return minutes < 60 ? `${minutes} dk` : `${Math.floor(minutes / 60)} sa`;
}

export function examples(): Agent[] {
  const t = now();
  const rows: [string, Status, string, number, number, string][] = [
    ["atlas-web", "tool", "Read", 640, 24800, "Bileşenleri incele."],
    ["pixel-office", "waiting", "Bash", 245, 13400, "Testleri çalıştır."],
    ["api-server", "tool", "Bash", 55, 7130, "Sunucuyu başlat."],
    ["docs", "idle", "Edit", 480, 6140, "Kurulumu belgele."],
    ["design-kit", "thinking", "", 122, 4320, "Renk paletini kontrol et."],
    ["mobile-app", "tool", "Edit", 910, 18200, "Giriş ekranını düzenle."],
    ["billing", "tool", "Grep", 330, 9750, "Eski fatura kodunu bul."],
    ["search-index", "thinking", "", 75, 5210, "Sıralamayı iyileştir."],
    ["infra", "tool", "Bash", 1260, 21400, "Günlükleri kontrol et."],
    ["analytics", "idle", "Edit", 2100, 7900, "Haftalık raporu hazırla."],
    ["game-engine", "waiting", "Write", 415, 16300, "Çarpışma testini yaz."],
    ["landing", "tool", "Edit", 190, 6020, "Başlığı kısalt."],
  ];
  return rows.map(([name, status, tool, ago, input, prompt], i) => ({
    id: `demo-${i}`,
    seat: i,
    cwd: `~/Projects/${name}`,
    status,
    tool,
    prompt,
    message: status !== "waiting" ? "" : i === 1 ? "Test komutu için terminalde izin gerekiyor."
      : "Dosya yazmak için terminalde izin gerekiyor.",
    start: t - ago,
    input,
    output: 1300 + i * 38,
    cost: 0.091 + i * 0.014,
    parent: i === 4 ? "demo-0" : "",
  }));
}
