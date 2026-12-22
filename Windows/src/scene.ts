import { Container, Graphics, ImageSource, Rectangle, Sprite, Texture, WebGLRenderer } from "pixi.js";
import { art, BUBBLE, DETAIL, FRAME, furnitureArt, LIGHTS, sheet } from "./art";
import { CHAIR, furniture, VIEW } from "./map";
import { activity, SEATS_PER_FLOOR, type Agent } from "./model";
import { Frame, onChair, onSofa, position, Sim, STEP, type Walker } from "./sim";

/** Small idle movements (breathing, typing) are redrawn this often, in seconds. */
const PULSE = 0.125;
const TYPING = [0, 0.4, 0, 0.4, 0, 0, 0.4, 0, 0, 0];
export const ZOOM = { min: 75, max: 400 };

const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");

const images = new Map<string, HTMLImageElement>();

async function loadImages() {
  await Promise.all(Object.entries(art).map(async ([name, src]) => {
    const image = new Image();
    image.src = src;
    await image.decode();
    images.set(name, image);
  }));
}

/** Light on the furniture and on the people in it when the dark theme is on. */
const NIGHT = { furniture: 0x7c84b8, people: 0xb9bee0 };

const isAgent = (name: string) => name.startsWith("agent");

function canvasOf(width: number, height: number) {
  const canvas = document.createElement("canvas");
  canvas.width = Math.max(1, Math.round(width));
  canvas.height = Math.max(1, Math.round(height));
  return { canvas, context: canvas.getContext("2d")! };
}

/**
 * Draws one image for exactly `density` screen pixels per scene unit, so that the GPU never has to
 * stretch it.
 */
function resample(name: string, density: number): Texture {
  const image = images.get(name)!;
  const { width, height } = image;
  let out: ReturnType<typeof canvasOf>;
  if (isAgent(name) || name === "bubbles") {
    const count = isAgent(name) ? width / height : BUBBLE.count;
    const side = Math.round((isAgent(name) ? FRAME : BUBBLE.height) * density);
    out = canvasOf(Math.round((side * width) / count / height) * count, side);
  } else if (name.startsWith("room")) {
    out = canvasOf(VIEW.width * density, VIEW.height * density);
  } else out = canvasOf((width / DETAIL.density) * density, (height / DETAIL.density) * density);
  out.context.imageSmoothingQuality = "high";
  out.context.drawImage(image, 0, 0, width, height, 0, 0, out.canvas.width, out.canvas.height);
  return new Texture({ source: new ImageSource({ resource: out.canvas, resolution: density, scaleMode: "linear" }) });
}

/** A soft round light. It has no detail, so one size is enough for every zoom level. */
function glow(): Texture {
  const { canvas, context } = canvasOf(128, 128);
  const fade = context.createRadialGradient(64, 64, 0, 64, 64, 64);
  fade.addColorStop(0, "rgba(255,255,255,1)");
  fade.addColorStop(0.4, "rgba(255,255,255,0.4)");
  fade.addColorStop(1, "rgba(255,255,255,0)");
  context.fillStyle = fade;
  context.fillRect(0, 0, 128, 128);
  return new Texture({ source: new ImageSource({ resource: canvas, scaleMode: "linear" }) });
}

/** Current textures; rebuilt when the zoom or window size changes. */
class Textures {
  density = 0;
  private made = new Map<string, Texture>();
  private old: Texture[] = [];

  get(name: string): Texture {
    let texture = this.made.get(name);
    if (!texture) this.made.set(name, (texture = resample(name, this.density)));
    return texture;
  }
  reset(density: number) {
    this.density = density;
    this.old.push(...this.made.values());
    this.made.clear();
  }
  /** Call once nothing on screen uses the previous textures any more. */
  release() {
    for (const texture of this.old) texture.destroy(true);
    this.old = [];
  }
}

/** Height of the legs in a frame. The body above moves a little; the feet stay put. */
const LEGS = 13;

/** Order of the bubbles on the sheet. */
const BUBBLES = ["read", "shell", "edit", "think", "wait", "sleep", "web", "team", "done"] as const;

function bubbleOf(w: Walker): (typeof BUBBLES)[number] | null {
  if (w.leaving) return "done";
  const now = activity(w.agent);
  if (now === "idle") return w.frame === Frame.asleep ? "sleep" : null;
  return now;
}

class Figure {
  root = new Container();
  private shadow = new Graphics();
  private body = new Container();
  private torso = new Sprite();
  private legs = new Sprite();
  private bubble = new Sprite({ roundPixels: true });
  private bubbles: Texture[] = [];
  private frames: { torso: Texture; legs: Texture }[] = [];
  private drawn = "";
  private ground: number;
  private name: string;

  constructor(agent: Agent) {
    this.name = sheet(agent.seat);
    this.ground = agent.parent ? 0 : 2;
    for (const part of [this.legs, this.torso]) {
      part.anchor.set(0.5, 0);
      part.roundPixels = true;
    }
    this.body.addChild(this.legs, this.torso);
    this.bubble.anchor.set(0.5, 1);
    this.root.addChild(this.shadow, this.body, this.bubble);
  }

  load(textures: Textures) {
    for (const f of this.frames) { f.torso.destroy(); f.legs.destroy(); }
    for (const b of this.bubbles) b.destroy();
    const bubbles = textures.get("bubbles").source;
    const wide = bubbles.width / BUBBLE.count;
    this.bubbles = Array.from({ length: BUBBLE.count }, (_, i) =>
      new Texture({ source: bubbles, frame: new Rectangle(i * wide, 0, wide, bubbles.height) }));
    const { source } = textures.get(this.name);
    const { height: side } = source;
    const split = Math.round((FRAME - LEGS) * textures.density) / textures.density;
    this.frames = Object.values(Frame).map((i) => ({
      torso: new Texture({ source, frame: new Rectangle(i * side, 0, side, split) }),
      legs: new Texture({ source, frame: new Rectangle(i * side, split, side, side - split) }),
    }));
    this.torso.y = -side;
    this.legs.y = split - side;
  }

  light(night: boolean) {
    this.torso.tint = this.legs.tint = night ? NIGHT.people : 0xffffff;
  }

  draw(w: Walker, pulse: number, selected: boolean, hovered: boolean, dimmed: boolean) {
    const p = position(w);
    const seated = onChair(w) || onSofa(w);
    // Each seat starts at another moment, so the office does not move in unison.
    const beat = pulse + w.agent.seat * 7;
    const still = !w.steps.length && !reducedMotion.matches;
    const dip = !still ? 0 : w.frame === Frame.typing || w.frame === Frame.reach ? TYPING[beat % TYPING.length]
      : w.frame === Frame.asleep ? (beat % 32 < 16 ? 0.4 : 0)
      : beat % 18 < 8 ? 0.4 : 0;
    const side = this.legs.texture.source.height;
    this.torso.y = dip - side;
    this.body.y = this.ground;
    const bubble = bubbleOf(w);
    this.bubble.visible = bubble !== null;
    if (bubble) this.bubble.texture = this.bubbles[BUBBLES.indexOf(bubble)];
    this.bubble.y = this.ground - 31 + (seated ? 3 : 0)
      - (still && w.agent.status === "waiting" ? Math.abs(Math.sin((beat * Math.PI) / 8)) * 2 : 0);
    this.root.position.set(p.x, p.y);
    this.root.zIndex = p.depth;
    this.torso.texture = this.frames[w.frame].torso;
    this.legs.texture = this.frames[w.frame].legs;
    this.torso.scale.x = this.legs.scale.x = w.flip ? -1 : 1;
    this.body.alpha = dimmed ? 0.65 : 1;
    const key = `${seated} ${selected} ${hovered}`;
    if (key === this.drawn) return;
    this.drawn = key;
    this.shadow.clear().ellipse(0, -1, 10.5, 3).fill({ color: 0x000000, alpha: seated ? 0 : 0.35 });
    if (selected || hovered) this.shadow.stroke({ color: 0xffee89, width: hovered ? 2 : 1 });
  }
}

export class OfficeScene {
  readonly sim = new Sim();
  onClick?: (id: string) => void;
  onZoom?: (percent: number) => void;
  private textures = new Textures();
  private fixed: { name: string; sprite: Sprite }[] = [];
  private chairs: { x: number; y: number; chair: Sprite; back: Sprite }[] = [];
  private sharpenAt = 0;
  private night = false;
  private lights: Sprite[] = [];
  private glow = glow();
  private world = new Container({ sortableChildren: true });
  private figures = new Map<string, Figure>();
  private lens = { x: VIEW.width / 2, y: VIEW.height / 2 };
  private zoom = 1;
  private selected: string | null = null;
  private hovered: string | null = null;
  private dirty = true;
  private last = 0;
  private pulse = 0;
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
      loadImages(),
    ]);
    return new OfficeScene(host, renderer);
  }

  private constructor(private host: HTMLElement, private renderer: WebGLRenderer) {
    host.append(renderer.canvas);
    for (let d = 1; d <= 7; d++) {
      const shadow = new Graphics()
        .poly([16 - d, 144, 192, 60, 368 + d, 144, 192, 233 + d])
        .fill({ color: 0x3c241b, alpha: 0.032 });
      shadow.zIndex = -2;
      this.world.addChild(shadow);
    }
    const add = (name: string, x: number, y: number, depth: number) => {
      const sprite = new Sprite({ roundPixels: true, x, y, zIndex: depth });
      this.fixed.push({ name, sprite });
      return this.world.addChild(sprite);
    };
    add("room", 0, 0, -1);
    for (const item of furniture) {
      const depth = item.properties![0].value;
      const y = item.y - DETAIL.headroom;
      const sprite = add(furnitureArt(item.name), item.x, y, depth);
      for (const { x, y: down, radius, color } of LIGHTS[furnitureArt(item.name)] ?? []) {
        const light = new Sprite({ texture: this.glow, x: item.x + x, y: item.y + down, zIndex: depth + 0.01 });
        light.anchor.set(0.5);
        light.setSize(radius * 2);
        light.tint = color;
        light.alpha = 0.35;
        light.blendMode = "add";
        light.visible = false;
        this.lights.push(this.world.addChild(light));
      }
      if (item.name.startsWith("seat")) {
        const back = add("chair-back", item.x, y, depth);
        back.visible = false;
        this.chairs[Number(item.name.slice(4))] = { x: item.x, y, chair: sprite, back };
      }
    }
    this.observer = new ResizeObserver(() => {
      renderer.resize(host.clientWidth || 1, host.clientHeight || 1, devicePixelRatio);
      this.rescale();
    });
    this.observer.observe(host);
    this.listen();
    this.sharpen();
    this.frame = requestAnimationFrame(this.tick);
  }

  destroy() {
    for (const { sprite } of this.fixed) sprite.texture = Texture.EMPTY;
    cancelAnimationFrame(this.frame);
    this.observer.disconnect();
    this.cleanup.abort();
    this.world.destroy({ children: true });
    this.glow.destroy(true);
    this.renderer.destroy({ removeView: true });
  }

  sync(agents: Agent[], selected: string | null, floor: number, reset = false) {
    this.selected = selected;
    this.sim.sync(agents, floor, reset, reducedMotion.matches);
    this.dirty = true;
  }
  setNight(night: boolean) {
    this.night = night;
    for (const light of this.lights) light.visible = night;
    for (const item of this.fixed) {
      if (item.name.startsWith("room")) {
        item.name = night ? "room-night" : "room";
        if (this.textures.density) item.sprite.texture = this.textures.get(item.name);
      } else item.sprite.tint = night ? NIGHT.furniture : 0xffffff;
    }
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
    if (percent / 100 !== this.zoom) this.rescale();
    this.zoom = percent / 100;
    this.pan(this.lens.x, this.lens.y);
  }

  private get scale() {
    return Math.min(this.host.clientWidth / VIEW.width, this.host.clientHeight / VIEW.height) * this.zoom;
  }
  /** Art is stretched for a moment while the scale changes, then redrawn at its new size. */
  private rescale() {
    this.sharpenAt = performance.now() + 120;
    this.dirty = true;
  }
  private sharpen() {
    this.sharpenAt = 0;
    const density = Math.min(10, this.scale * devicePixelRatio) || 1;
    if (density !== this.textures.density) {
      this.textures.reset(density);
      for (const { name, sprite } of this.fixed) sprite.texture = this.textures.get(name);
      for (const figure of this.figures.values()) figure.load(this.textures);
      this.textures.release();
    }
    this.dirty = true;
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
    const pulse = Math.floor(time / 1000 / PULSE);
    if (pulse !== this.pulse && this.sim.walkers.size && !reducedMotion.matches) this.dirty = true;
    if (this.pulse && this.sim.relax((pulse - this.pulse) * PULSE)) this.dirty = true;
    this.pulse = pulse;
    if (this.sharpenAt && time >= this.sharpenAt) this.sharpen();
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
        figure.load(this.textures);
        this.world.addChild(figure.root);
      }
      figure.light(this.night);
      figure.draw(w, this.pulse, id === this.selected, id === this.hovered, active && id !== this.hovered);
    }
    const sitting = new Map<number, number>();
    for (const w of this.sim.walkers.values())
      if (onChair(w)) sitting.set(w.agent.seat % SEATS_PER_FLOOR, position(w).depth);
    this.chairs.forEach(({ x, y, chair, back }, seat) => {
      const depth = sitting.get(seat);
      back.visible = depth !== undefined;
      if (depth !== undefined) back.zIndex = depth + 0.01;
      for (const part of [chair, back]) {
        part.position.set(x + (back.visible ? CHAIR.x : 0), y + (back.visible ? CHAIR.y : 0));
      }
    });
    const s = this.scale;
    const snap = (v: number) => Math.round(v * devicePixelRatio) / devicePixelRatio;
    this.world.scale.set(s);
    this.world.position.set(
      snap(this.host.clientWidth / 2 - this.lens.x * s),
      snap(this.host.clientHeight / 2 - this.lens.y * s),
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
    canvas.addEventListener("wheel", (e) => {
      if (visualViewport!.scale > 1) return; // Let the browser undo its own zoom first.
      e.preventDefault();
      const delta = e.deltaY * (e.deltaMode === WheelEvent.DOM_DELTA_LINE ? 33 : 1);
      const percent = this.zoom * 100 * Math.exp(-delta * (e.ctrlKey ? 0.01 : 0.0015));
      const next = Math.min(ZOOM.max, Math.max(ZOOM.min, percent));
      // Keep the point under the cursor in place.
      const px = e.offsetX - this.host.clientWidth / 2;
      const py = e.offsetY - this.host.clientHeight / 2;
      const x = this.lens.x + px / this.scale;
      const y = this.lens.y + py / this.scale;
      this.zoomTo(next);
      this.pan(x - px / this.scale, y - py / this.scale);
      this.onZoom?.(next);
    }, { signal, passive: false });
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
      const p = position(w);
      const up = p.y - y;
      if (!w.leaving && Math.abs(x - p.x) <= 12 && up >= 0 && up <= 48 && p.depth > front) {
        found = id;
        front = p.depth;
      }
    }
    return found;
  }
}
