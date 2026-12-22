import { cell, chairSeat, project, route, SOFA, type Place } from "./map";
import { SEATS_PER_FLOOR, type Agent } from "./model";

export const STEP = 0.05;

/** Columns of a character sheet. */
export const Frame = { rest: 0, stepA: 1, stepB: 2, hand: 3, typing: 4, sofa: 5,
  back: 6, backA: 7, backB: 8, reach: 9, seatedHand: 10, asleep: 11 } as const;
const WALK = [Frame.stepA, Frame.rest, Frame.stepB, Frame.rest];
const WALK_AWAY = [Frame.backA, Frame.back, Frame.backB, Frame.back];
/** Seconds on the sofa before an idle agent falls asleep. */
export const DOZE = 60;
/** How many cells ahead a walker looks to choose its direction, so that short zigzags do not turn it. */
const AHEAD = 4;
const BEATS_PER_FRAME = 3;

export interface Walker {
  agent: Agent;
  cell: number;
  target: number;
  steps: number[];
  leaving: boolean;
  flip: boolean;
  /** Seen from behind. */
  away: boolean;
  /** Seconds spent on the sofa. */
  rested: number;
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

const sofaSeat = (a: Agent) => (placeFor(a) === "lounge" ? SOFA[a.seat % SEATS_PER_FLOOR] : undefined);

/** Where an agent walks to: the front of its sofa seat, or a point on the map. */
export const destination = (a: Agent) => sofaSeat(a)?.cell ?? cell(placeFor(a), a.seat % SEATS_PER_FLOOR);

function restFrame(w: Walker): number {
  if (w.leaving) return Frame.rest;
  if (w.agent.status === "waiting") return Frame.seatedHand;
  if (sofaSeat(w.agent)) return w.rested < DOZE ? Frame.sofa : Frame.asleep;
  const place = placeFor(w.agent);
  return place === "desk" ? Frame.typing : place === "lounge" ? Frame.rest : Frame.reach;
}

export const onChair = (w: Walker) => w.frame === Frame.typing || w.frame === Frame.seatedHand;
export const onSofa = (w: Walker) => w.frame === Frame.sofa || w.frame === Frame.asleep;

/** Scene position of the feet. Seated characters are moved from the floor onto their chair or sofa. */
export function position(w: Walker): { x: number; y: number; depth: number } {
  const p = project(w.cell);
  if (onSofa(w)) return sofaSeat(w.agent) ?? p;
  if (onChair(w)) return { ...p, ...chairSeat(w.agent.seat % SEATS_PER_FLOOR) };
  return p;
}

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
          agent: a, cell: door, target: door, steps: [], leaving: false, flip: false, away: true, rested: 0,
          frame: Frame.back,
        });
    }
    for (const [id, w] of this.walkers) {
      const a = visible.get(id);
      w.leaving = !a;
      if (a) w.agent = a;
      const dest = a ? destination(a) : door;
      if (dest !== w.target) {
        w.target = dest;
        w.steps = instant ? [] : route(w.cell, dest);
        if (instant) w.cell = dest;
        w.rested = 0;
        if (w.steps.length) {
          this.turn(w);
          w.frame = w.away ? Frame.back : Frame.rest;
        }
      }
      if (!w.steps.length) this.settle(w);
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
        this.turn(w);
        w.cell = w.steps.splice(0, count).at(-1)!;
        w.frame = (w.away ? WALK_AWAY : WALK)[Math.floor(this.beat / BEATS_PER_FRAME) % WALK.length];
        if (!w.steps.length) this.settle(w);
      }
      if (w.leaving && !w.steps.length) this.walkers.delete(id);
    }
  }

  /** Lets sofa time pass. Returns whether someone fell asleep. */
  relax(seconds: number): boolean {
    let changed = false;
    for (const w of this.walkers.values()) {
      if (w.frame !== Frame.sofa) continue;
      w.rested += seconds;
      w.frame = restFrame(w);
      changed ||= w.frame === Frame.asleep;
    }
    return changed;
  }

  private turn(w: Walker) {
    const from = project(w.cell);
    const to = project(w.steps[Math.min(AHEAD, w.steps.length) - 1]);
    if (Math.abs(to.x - from.x) > 4) w.flip = to.x < from.x;
    if (Math.abs(to.y - from.y) > 2) w.away = to.y < from.y;
  }

  private settle(w: Walker) {
    w.frame = restFrame(w);
    // The sheet faces right. The sofas face bottom-left, and the bookshelves are on the left wall.
    w.flip = onSofa(w) || (w.frame === Frame.reach && placeFor(w.agent) === "books");
  }
}
