import {
  Bell, ChevronLeft, Ellipsis, FileText, Hand, List, Maximize2, Minus, Moon, PanelLeft,
  PictureInPicture2, Play, Plus, Scan, Settings, SquareTerminal, X,
} from "lucide-preact";
import type { ComponentChildren } from "preact";
import { useEffect, useMemo, useRef, useState } from "preact/hooks";
import { art, FRAME, sheet } from "./art";
import { elapsed, examples, label, now, SEATS_PER_FLOOR, title, type Agent } from "./model";
import { OfficeScene } from "./scene";

const number = new Intl.NumberFormat("tr-TR");
const clock = new Intl.DateTimeFormat("tr-TR", { hour: "2-digit", minute: "2-digit", second: "2-digit" });

function Tool(p: { tip: string; onClick: () => void; disabled?: boolean; children: ComponentChildren }) {
  return (
    <button class="tool" title={p.tip} aria-label={p.tip} onClick={p.onClick} disabled={p.disabled}>
      {p.children}
    </button>
  );
}

function Portrait({ agent }: { agent: Agent }) {
  const scale = 44 / FRAME.height;
  const width = FRAME.width * scale;
  return (
    <span class="portrait" style={{
      width: `${width}px`,
      backgroundImage: `url("${art[sheet(agent.seat)]}")`,
      backgroundSize: `${width * 4}px 44px`,
      backgroundPositionX: `${agent.status === "waiting" ? -width * 3 : 0}px`,
    }} />
  );
}

function AgentLine({ agent, time }: { agent: Agent; time: number }) {
  const Icon = agent.status === "waiting" ? Hand
    : agent.status === "idle" ? Moon
    : agent.status === "thinking" ? Ellipsis
    : agent.tool === "Bash" ? SquareTerminal : FileText;
  return (
    <span class={`line ${agent.status}`}>
      <Portrait agent={agent} />
      <span class="who">
        <b>{agent.parent && "↳ "}{title(agent)}</b>
        <span class="state">
          <Icon size={13} />
          {agent.status === "waiting" && agent.tool ? `${agent.tool} · Bekliyor` : label(agent)}
        </span>
      </span>
      <time>{elapsed(time - agent.start)}</time>
    </span>
  );
}

function Group(p: {
  name: string; agents: Agent[]; urgent?: boolean; time: number;
  choose: (id: string) => void; hover: (id: string | null) => void;
}) {
  if (!p.agents.length) return null;
  return (
    <section class={p.urgent ? "group urgent" : "group"}>
      <h2>{p.name} <span>{p.agents.length}</span></h2>
      {p.agents.map((a) => (
        <button key={a.id} class="row" title={a.cwd} onClick={() => p.choose(a.id)}
          onMouseEnter={() => p.hover(a.id)} onMouseLeave={() => p.hover(null)}>
          <AgentLine agent={a} time={p.time} />
        </button>
      ))}
    </section>
  );
}

function Detail({ agent, time }: { agent: Agent; time: number }) {
  const field = (name: string, value: string) => <div class="field"><dt>{name}</dt><dd>{value || "—"}</dd></div>;
  return (
    <div class="detail">
      <AgentLine agent={agent} time={time} />
      {agent.message && <p class="notice">{agent.message}</p>}
      <dl>
        {field("Son istek", agent.prompt)}
        <hr />
        {field("Son araç", agent.tool)}
        {field("Klasör", agent.cwd)}
        {field("Tahmini API maliyeti", agent.cost === null ? "Bilinmiyor" : `$${agent.cost.toFixed(4)}`)}
        {field("Oturum kimliği", agent.id)}
      </dl>
    </div>
  );
}

function Usage({ agents }: { agents: Agent[] }) {
  const input = agents.reduce((n, a) => n + a.input, 0);
  const output = agents.reduce((n, a) => n + a.output, 0);
  const total = input + output;
  const split = Math.round((48 * input) / Math.max(1, total));
  return (
    <div class="usage">
      <div class="total"><span>Token kullanımı</span><b>{number.format(total)}</b></div>
      <div class="bars" aria-hidden="true">
        {Array.from({ length: 48 }, (_, i) => <i key={i} class={!total ? "" : i < split ? "in" : "out"} />)}
      </div>
      <div class="legend">
        <span class="in">Giriş {number.format(input)}</span>
        <span class="out">Çıkış {number.format(output)}</span>
      </div>
    </div>
  );
}

function Switch(p: { icon: ComponentChildren; name: string; on: boolean; set: (on: boolean) => void }) {
  return (
    <label class="setting">{p.icon} {p.name}
      <input type="checkbox" role="switch" checked={p.on} onChange={(e) => p.set(e.currentTarget.checked)} />
    </label>
  );
}

function Sheet(p: { name: string; close: () => void; children: ComponentChildren }) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => ref.current!.showModal(), []);
  return (
    <dialog ref={ref} aria-label={p.name} onClose={p.close}
      onClick={(e) => e.target === ref.current && ref.current!.close()}>
      <div class="sheet">
        <header><h1>{p.name}</h1><Tool tip="Kapat" onClick={() => ref.current!.close()}><X size={17} /></Tool></header>
        {p.children}
      </div>
    </dialog>
  );
}

export function App() {
  const [demo, setDemo] = useState(true);
  const [samples, setSamples] = useState(examples);
  const [selected, setSelected] = useState<string | null>(null);
  const [floor, setFloor] = useState(0);
  const [sidebar, setSidebar] = useState(true);
  const [mini, setMini] = useState(false);
  const [zoom, setZoom] = useState(100);
  const [sheetName, setSheet] = useState<"settings" | "events" | null>(null);
  const [dark, setDark] = useState(() => localStorage.getItem("dark") === "true");
  const [notify, setNotify] = useState(() => localStorage.getItem("mute") !== "true");
  const [time, setTime] = useState(now);
  const [scene, setScene] = useState<OfficeScene | null>(null);
  const [error, setError] = useState("");
  const room = useRef<HTMLDivElement>(null);
  const shownDemo = useRef(demo);

  // Live sessions arrive here once the core is connected.
  const agents = useMemo<Agent[]>(() => (demo ? samples : []), [demo, samples]);
  const current = agents.find((a) => a.id === selected);
  const waiting = agents.filter((a) => a.status === "waiting");
  const others = agents.filter((a) => a.status !== "waiting");
  const pages = Math.floor(Math.max(0, ...agents.map((a) => a.seat)) / SEATS_PER_FLOOR) + 1;

  function choose(id: string | null) {
    setSelected(id);
    scene?.highlight(null);
    const agent = agents.find((a) => a.id === id);
    if (agent) {
      if (mini) toggleMini();
      setSidebar(true);
      setFloor(Math.floor(agent.seat / SEATS_PER_FLOOR));
    }
  }
  function toggleMini() {
    setMini(!mini);
    setZoom(100);
  }
  function switchMode(next: boolean) {
    if (next === demo) return;
    setDemo(next);
    setSamples(examples());
    setSelected(null);
    setFloor(0);
    setZoom(100);
  }

  useEffect(() => {
    let gone = false;
    let made: OfficeScene | undefined;
    OfficeScene.create(room.current!).then(
      (s) => { if (gone) s.destroy(); else setScene((made = s)); },
      (e) => setError(`Ofis çizilemedi: ${e instanceof Error ? e.message : e}`),
    );
    return () => { gone = true; made?.destroy(); };
  }, []);
  useEffect(() => { if (scene) scene.onClick = choose; });
  useEffect(() => {
    scene?.sync(agents, selected, floor, shownDemo.current !== demo);
    shownDemo.current = demo;
  }, [scene, agents, selected, floor, demo]);
  useEffect(() => scene?.zoomTo(zoom), [scene, zoom]);
  useEffect(() => {
    document.documentElement.classList.toggle("dark", dark);
    localStorage.setItem("dark", String(dark));
  }, [dark]);
  useEffect(() => localStorage.setItem("mute", String(!notify)), [notify]);
  useEffect(() => {
    const timer = setInterval(() => setTime(now()), 30_000);
    return () => clearInterval(timer);
  }, []);
  useEffect(() => {
    if (!demo) return;
    const next: Record<string, string> = { Read: "Edit", Edit: "Bash", Bash: "Read" };
    const timer = setInterval(() => {
      if (!document.hidden)
        setSamples((list) => list.map((a, i) => (i ? a : { ...a, tool: next[a.tool] })));
    }, 10_000);
    return () => clearInterval(timer);
  }, [demo]);
  useEffect(() => {
    function key(e: KeyboardEvent) {
      if (sheetName) return;
      if (e.key === "Escape") return choose(null);
      if (!e.ctrlKey || e.altKey) return;
      if (e.shiftKey && e.key.toLowerCase() === "m") toggleMini();
      else if (mini) return;
      else if (e.key === "b") setSidebar((v) => !v);
      else if (e.key === ",") setSheet("settings");
      else if (e.key === "-") setZoom((z) => Math.max(75, z - 25));
      else if (e.key === "=" || e.key === "+") setZoom((z) => Math.min(200, z + 25));
      else if (e.key === "0") setZoom(100);
      else return;
      e.preventDefault();
    }
    addEventListener("keydown", key);
    return () => removeEventListener("keydown", key);
  });

  const hover = (id: string | null) => scene?.highlight(id);
  return (
    <div class={mini ? "app mini" : "app"}>
      {sidebar && !mini && (
        <aside>
          <header class="brand">
            <img src={art.logo} alt="" width={32} height={32} />
            <strong>Pixel Office</strong>
            <Tool tip="Listeyi gizle (Ctrl+B)" onClick={() => setSidebar(false)}><PanelLeft size={18} /></Tool>
          </header>
          {current ? (
            <>
              <button class="back" onClick={() => choose(null)}><ChevronLeft size={16} /> Ajanlara dön</button>
              <div class="scroll"><Detail agent={current} time={time} /></div>
            </>
          ) : (
            <div class="scroll list">
              {!agents.length && (
                <div class="empty">
                  <SquareTerminal size={24} />
                  <h2>Henüz oturum yok</h2>
                  <p>Gerçek Claude Code oturumları bu sürümde henüz bağlı değil.</p>
                  <button class="primary" onClick={() => switchMode(true)}><Play size={12} /> Demoyu dene</button>
                </div>
              )}
              <Group name="YANIT GEREKLİ" agents={waiting} urgent time={time} choose={choose} hover={hover} />
              <Group name={waiting.length ? "DİĞER AJANLAR" : "AJANLAR"} agents={others} time={time}
                choose={choose} hover={hover} />
            </div>
          )}
          {agents.length > 0 && <Usage agents={current ? [current] : agents} />}
          <footer>
            <button onClick={() => setSheet("settings")}>
              <i class="dot" /> Claude Code <em>Yakında</em> <Settings size={17} />
            </button>
          </footer>
        </aside>
      )}
      <main>
        <header class="bar">
          {!sidebar && !mini && (
            <Tool tip="Listeyi göster (Ctrl+B)" onClick={() => setSidebar(true)}><PanelLeft size={18} /></Tool>
          )}
          {pages > 1 ? (
            <select aria-label="Kat" value={floor} onChange={(e) => {
              setFloor(Number(e.currentTarget.value));
              setSelected(null);
              setZoom(100);
            }}>
              {Array.from({ length: pages }, (_, n) => <option key={n} value={n}>{n + 1}. kat</option>)}
            </select>
          ) : <h1>{mini ? "Pixel Office" : "Ofis"}</h1>}
          <span class="count">{!mini && `${agents.length} ajan`}</span>
          {mini ? demo && <span class="hint">Demo</span> : <div class="modes">
            <button aria-pressed={!demo} onClick={() => switchMode(false)}><i class="dot on" /> Canlı</button>
            <button aria-pressed={demo} onClick={() => switchMode(true)}><Play size={11} fill="currentColor" /> Demo</button>
          </div>}
          {(mini || !sidebar) && waiting.length > 0 && (
            <button class="alert" title="Yanıt bekleyen ajan" onClick={() => choose(waiting[0].id)}>
              <Hand size={15} /> {waiting.length}
            </button>
          )}
          <Tool tip={mini ? "Genişlet (Ctrl+Shift+M)" : "Mini mod (Ctrl+Shift+M)"} onClick={toggleMini}>
            {mini ? <Maximize2 size={16} /> : <PictureInPicture2 size={18} />}
          </Tool>
        </header>
        <div class={zoom > 100 ? "room zoomed" : "room"} ref={room}>
          {error && <p class="notice">{error}</p>}
        </div>
        {!mini && <div class="controls">
          <button class="paper log" onClick={() => setSheet("events")}><List size={16} /> Olay günlüğü</button>
          {zoom > 100 && <span class="hint">Gezinmek için sürükle</span>}
          <div class="paper zoom">
            <Tool tip="Uzaklaştır" disabled={zoom <= 75} onClick={() => setZoom(zoom - 25)}><Minus size={17} /></Tool>
            <button class="percent" title="Görünümü sıfırla" onClick={() => setZoom(100)}>%{zoom}</button>
            <Tool tip="Yakınlaştır" disabled={zoom >= 200} onClick={() => setZoom(zoom + 25)}><Plus size={17} /></Tool>
            <hr />
            <Tool tip="Ofisi ortala" onClick={() => scene?.center()}><Scan size={17} /></Tool>
          </div>
        </div>}
      </main>
      {sheetName === "settings" && (
        <Sheet name="Ayarlar" close={() => setSheet(null)}>
          <Switch icon={<Moon size={16} />} name="Koyu görünüm" on={dark} set={setDark} />
          <Switch icon={<Bell size={16} />} name="Bekleme bildirimleri" on={notify} set={setNotify} />
          <hr />
          <div class="setting connection">Claude Code <span><i class="dot" /> Bağlı değil</span></div>
          <p class="note">
            Hook’lar izin isteklerini ve alt ajanları ofise iletir. Hook kurulumu ve bildirimler, canlı
            bağlantı eklendiğinde çalışacak.
          </p>
          <button class="hooks" disabled>Hook’ları kur</button>
        </Sheet>
      )}
      {sheetName === "events" && (
        <Sheet name="Olay günlüğü" close={() => setSheet(null)}>
          {!agents.length && <p class="note">Yeni Claude Code olayları burada görünecek.</p>}
          <ul class="events">
            {[...agents].sort((a, b) => b.start - a.start).map((a) => (
              <li key={a.id}>
                <time>{clock.format(a.start * 1000)}</time>
                <span>{a.parent && "↳ "}{title(a)}</span>
                <em>{label(a)}</em>
              </li>
            ))}
          </ul>
        </Sheet>
      )}
    </div>
  );
}
