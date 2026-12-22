import { cell, project, route, type Place } from "./map";
import { SEATS_PER_FLOOR, type Agent } from "./model";

export const STEP = 0.05;

export interface Walker {
  agent: Agent;
  cell: number;
  target: number;
  steps: number[];
  leaving: boolean;
  flip: boolean;
  /** Sprite sheet column: 0 rest, 1-2 walk, 3 hand raised. */
  frame: number;
}

export function placeFor(a: Agent): Place {
  if (a.status === "idle") return "lounge";
  if (a.status === "tool") {
    if (["Bash", "Shell"].some((t) => a.tool.includes(t))) return "server";
    if (["Read", "Glob", "Grep", "Search"].some((t) => a.tool.includes(t))) return "books";
  }
  return "desk";
}

const restFrame = (w: Walker) => (w.agent.status === "waiting" && !w.leaving ? 3 : 0);

/** Character movement, independent of rendering. */
export class Sim {
  walkers = new Map<string, Walker>();
  private floor = 0;
  private beat = 0;

  sync(agents: Agent[], floor: number, reset: boolean, instant: boolean) {
    if (reset || floor !== this.floor) {
      this.walkers.clear();
      this.floor = floor;
    }
    const visible = new Map(
      agents.filter((a) => Math.floor(a.seat / SEATS_PER_FLOOR) === floor).map((a) => [a.id, a]),
    );
    const door = cell("door");
    for (const a of visible.values()) {
      if (!this.walkers.has(a.id))
        this.walkers.set(a.id, {
          agent: a, cell: door, target: door, steps: [], leaving: false, flip: false, frame: 0,
        });
    }
    for (const [id, w] of this.walkers) {
      const a = visible.get(id);
      w.leaving = !a;
      if (a) w.agent = a;
      const dest = a ? cell(placeFor(a), a.seat % SEATS_PER_FLOOR) : door;
      if (dest !== w.target) {
        w.target = dest;
        w.steps = instant ? [] : route(w.cell, dest);
        if (instant) w.cell = dest;
      }
      if (!w.steps.length) {
        w.frame = restFrame(w);
        w.flip = false;
      }
    }
  }

  get moving(): boolean {
    for (const w of this.walkers.values()) if (w.steps.length || w.leaving) return true;
    return false;
  }

  advance(count: number) {
    this.beat += count;
    for (const [id, w] of this.walkers) {
      if (w.steps.length) {
        const before = project(w.cell).x;
        w.cell = w.steps.splice(0, count).at(-1)!;
        const walking = w.steps.length > 0;
        w.flip = walking && project(w.cell).x < before;
        w.frame = walking && restFrame(w) !== 3 ? 1 + (Math.floor(this.beat / 2) % 2) : restFrame(w);
      }
      if (w.leaving && !w.steps.length) this.walkers.delete(id);
    }
  }
}
