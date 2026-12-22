import { Assets, Container, Graphics, Rectangle, Sprite, Texture, WebGLRenderer } from "pixi.js";
import { art, FRAME, sheet } from "./art";
import { furniture, project, VIEW } from "./map";
import type { Agent } from "./model";
import { Sim, STEP, type Walker } from "./sim";

const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");

class Figure {
  root = new Container();
  private shadow = new Graphics();
  private body: Sprite;
  private badge = new Graphics();
  private frames: Texture[];
  private drawn = "";

  constructor(agent: Agent) {
    const source = Texture.from(art[sheet(agent.seat)]).source;
    this.frames = [0, 1, 2, 3].map(
      (i) => new Texture({ source, frame: new Rectangle(i * FRAME.width, 0, FRAME.width, FRAME.height) }),
    );
    this.body = new Sprite(this.frames[0]);
    this.body.anchor.set(0.5, 1);
    this.body.y = agent.parent ? 0 : 2;
    this.badge.y = agent.parent ? 0 : -3;
    this.root.addChild(this.shadow, this.body, this.badge);
  }

  draw(w: Walker, selected: boolean, hovered: boolean, dimmed: boolean) {
    const p = project(w.cell);
    this.root.position.set(p.x, p.y);
    this.root.zIndex = p.depth;
    this.body.texture = this.frames[w.frame];
    this.body.scale.x = w.flip ? -1 : 1;
    this.body.alpha = dimmed ? 0.65 : 1;
    const status = w.leaving ? "idle" : w.agent.status;
    const key = `${status} ${selected} ${hovered}`;
    if (key === this.drawn) return;
    this.drawn = key;
    this.shadow.clear().ellipse(0, -1, 10.5, 3).fill({ color: 0x000000, alpha: 0.35 });
    if (selected || hovered) this.shadow.stroke({ color: 0xffee89, width: hovered ? 2 : 1 });
    this.badge.clear();
    const block = (x: number, y: number, width: number, height: number, color: number) =>
      this.badge.rect(x, -y - height, width, height).fill(color);
    const ink = 0x33253e;
    if (status === "waiting") {
      block(-7, 29, 15, 14, ink);
      block(-6, 30, 13, 12, 0xffdb70);
      block(-2, 27, 5, 3, 0xffdb70);
      block(-1, 35, 3, 5, ink);
      block(-1, 32, 3, 2, ink);
    } else if (status !== "idle") {
      block(-8, 28, 16, 7, ink);
      for (const x of [-5, -1, 3]) block(x, 30, 2, 2, 0x83efd0);
    }
  }
}

export class OfficeScene {
  readonly sim = new Sim();
  onClick?: (id: string) => void;
  private world = new Container({ sortableChildren: true });
  private figures = new Map<string, Figure>();
  private lens = { x: VIEW.width / 2, y: VIEW.height / 2 };
  private zoom = 1;
  private selected: string | null = null;
  private hovered: string | null = null;
  private dirty = true;
  private last = 0;
  private frame = 0;
  private cleanup = new AbortController();
  private observer: ResizeObserver;

  static async create(host: HTMLElement): Promise<OfficeScene> {
    const renderer = new WebGLRenderer();
    await Promise.all([
      renderer.init({
        width: host.clientWidth || 1,
        height: host.clientHeight || 1,
        backgroundAlpha: 0,
        antialias: true,
        autoDensity: true,
        resolution: devicePixelRatio,
      }),
      Assets.load(Object.values(art)),
    ]);
    return new OfficeScene(host, renderer);
  }

  private constructor(private host: HTMLElement, private renderer: WebGLRenderer) {
    host.append(renderer.canvas);
    for (const url of Object.values(art)) Texture.from(url).source.scaleMode = "nearest";
    for (let d = 1; d <= 7; d++) {
      const shadow = new Graphics()
        .poly([16 - d, 144, 192, 60, 368 + d, 144, 192, 233 + d])
        .fill({ color: 0x3c241b, alpha: 0.032 });
      shadow.zIndex = -2;
      this.world.addChild(shadow);
    }
    const floor = new Sprite(Texture.from(art.floor));
    floor.scale.set(0.5);
    floor.zIndex = -1;
    this.world.addChild(floor);
    furniture.forEach((item, order) => {
      const sprite = new Sprite(Texture.from(art[item.name]));
      const [depth, width] = item.properties!.map((p) => p.value);
      sprite.position.set(item.x, item.y);
      sprite.zIndex = depth;
      if (width) {
        sprite.anchor.set(0.5, 1);
        sprite.scale.set(width / (2 * sprite.texture.width));
        sprite.zIndex += 0.01 + order * 0.001;
      } else sprite.scale.set(0.5);
      this.world.addChild(sprite);
    });
    this.observer = new ResizeObserver(() => {
      renderer.resize(host.clientWidth || 1, host.clientHeight || 1, devicePixelRatio);
      this.dirty = true;
    });
    this.observer.observe(host);
    this.listen();
    this.frame = requestAnimationFrame(this.tick);
  }

  destroy() {
    cancelAnimationFrame(this.frame);
    this.observer.disconnect();
    this.cleanup.abort();
    this.world.destroy({ children: true });
    this.renderer.destroy({ removeView: true });
  }

  sync(agents: Agent[], selected: string | null, floor: number, reset = false) {
    this.selected = selected;
    this.sim.sync(agents, floor, reset, reducedMotion.matches);
    this.dirty = true;
  }
  highlight(id: string | null) {
    this.hovered = id;
    this.dirty = true;
  }
  center() {
    this.pan(VIEW.width / 2, VIEW.height / 2);
  }
  zoomTo(percent: number) {
    this.zoom = percent / 100;
    this.pan(this.lens.x, this.lens.y);
  }

  private get scale() {
    return Math.min(this.host.clientWidth / VIEW.width, this.host.clientHeight / VIEW.height) * this.zoom;
  }
  private pan(x: number, y: number) {
    const room = Math.max(0, 1 - 1 / this.zoom);
    const clamp = (v: number, half: number) => half + Math.min(half * room, Math.max(-half * room, v - half));
    this.lens = { x: clamp(x, VIEW.width / 2), y: clamp(y, VIEW.height / 2) };
    this.dirty = true;
  }

  private tick = (time: number) => {
    this.frame = requestAnimationFrame(this.tick);
    if (this.sim.moving) {
      const t = time / 1000;
      if (t - this.last > 0.5) this.last = t - STEP;
      const count = Math.min(10, Math.floor((t - this.last + 0.001) / STEP));
      if (count > 0) {
        this.last += count * STEP;
        this.sim.advance(count);
        this.dirty = true;
      }
    }
    if (this.dirty) this.render();
  };

  private render() {
    this.dirty = false;
    for (const [id, figure] of this.figures) {
      if (this.sim.walkers.has(id)) continue;
      figure.root.destroy({ children: true });
      this.figures.delete(id);
    }
    const active = this.hovered !== null && this.sim.walkers.has(this.hovered);
    for (const [id, w] of this.sim.walkers) {
      let figure = this.figures.get(id);
      if (!figure) {
        this.figures.set(id, (figure = new Figure(w.agent)));
        this.world.addChild(figure.root);
      }
      figure.draw(w, id === this.selected, id === this.hovered, active && id !== this.hovered);
    }
    const s = this.scale;
    this.world.scale.set(s);
    this.world.position.set(
      this.host.clientWidth / 2 - this.lens.x * s,
      this.host.clientHeight / 2 - this.lens.y * s,
    );
    this.renderer.render(this.world);
  }

  private listen() {
    const { canvas } = this.renderer;
    const { signal } = this.cleanup;
    let press: { x: number; y: number; lens: { x: number; y: number }; dragged: boolean } | null = null;
    canvas.addEventListener("pointerdown", (e) => {
      if (e.button !== 0) return;
      canvas.setPointerCapture(e.pointerId);
      press = { x: e.clientX, y: e.clientY, lens: this.lens, dragged: false };
    }, { signal });
    canvas.addEventListener("pointermove", (e) => {
      if (!press || this.zoom <= 1) return;
      const dx = e.clientX - press.x;
      const dy = e.clientY - press.y;
      if (Math.abs(dx) + Math.abs(dy) > 3) press.dragged = true;
      if (press.dragged) this.pan(press.lens.x - dx / this.scale, press.lens.y - dy / this.scale);
    }, { signal });
    canvas.addEventListener("pointercancel", () => (press = null), { signal });
    canvas.addEventListener("pointerup", (e) => {
      const click = press && !press.dragged;
      press = null;
      if (!click) return;
      const id = this.hit(e.offsetX, e.offsetY);
      if (id) this.onClick?.(id);
    }, { signal });
  }

  private hit(px: number, py: number): string | null {
    const x = (px - this.world.x) / this.scale;
    const y = (py - this.world.y) / this.scale;
    let found: string | null = null;
    let front = -Infinity;
    for (const [id, w] of this.sim.walkers) {
      const p = project(w.cell);
      const up = p.y - y;
      if (!w.leaving && Math.abs(x - p.x) <= 12 && up >= 0 && up <= 47 && p.depth > front) {
        found = id;
        front = p.depth;
      }
    }
    return found;
  }
}
