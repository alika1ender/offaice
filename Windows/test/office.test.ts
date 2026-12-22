import { describe, expect, test } from "vitest";
import { art, furnitureArt } from "../src/art";
import { blocks, cell, furniture, pointCells, route, SOFA, width } from "../src/map";
import { activity, elapsed, examples, title, type Agent } from "../src/model";
import { destination, DOZE, Frame, placeFor, position, Sim } from "../src/sim";

const settle = (sim: Sim) => {
  for (let i = 0; i < 300 && sim.moving; i++) sim.advance(1);
};

describe("map", () => {
  test("every point reaches every other through adjacent free cells", () => {
    const stops = [...pointCells, ...SOFA.map((s) => s.cell)];
    for (const a of stops)
      for (const b of stops) {
        if (a === b) continue;
        const path = route(a, b);
        expect(path.at(-1)).toBe(b);
        let previous = a;
        for (const n of path) {
          expect(blocks[n]).toBe(0);
          const dx = Math.abs((n % width) - (previous % width));
          const dy = Math.abs(Math.floor(n / width) - Math.floor(previous / width));
          expect(dx + dy).toBe(1);
          previous = n;
        }
      }
  });
});

describe("sim", () => {
  test("agents walk from the door to the place that matches their work", () => {
    const sim = new Sim();
    const agents = examples().slice(0, 5);
    sim.sync(agents, 0, false, false);
    expect([...sim.walkers.values()].every((w) => w.cell === cell("door"))).toBe(true);
    settle(sim);
    expect(agents.map(placeFor)).toEqual(["books", "desk", "server", "lounge", "desk"]);
    for (const a of agents) expect(sim.walkers.get(a.id)!.cell).toBe(destination(a));
    expect(agents.map((a) => sim.walkers.get(a.id)!.frame)).toEqual([
      Frame.reach, Frame.seatedHand, Frame.reach, Frame.sofa, Frame.typing,
    ]);
    // Bookshelves are on the left wall, servers on the right one.
    expect(["demo-0", "demo-2"].map((id) => sim.walkers.get(id)!.flip)).toEqual([true, false]);
  });

  test("walking alternates both steps, and getting up leaves the seat", () => {
    const sim = new Sim();
    const agent: Agent = { ...examples()[3], status: "idle" };
    sim.sync([agent], 0, false, false);
    const seen = new Set<number>();
    while (sim.moving) {
      seen.add(sim.walkers.get(agent.id)!.frame);
      sim.advance(1);
    }
    for (const f of [Frame.rest, Frame.stepA, Frame.stepB]) expect(seen).toContain(f);
    const w = sim.walkers.get(agent.id)!;
    expect(position(w)).toMatchObject({ x: SOFA[3].x, y: SOFA[3].y });
    sim.sync([{ ...agent, status: "thinking" }], 0, false, false);
    expect([Frame.rest, Frame.back]).toContain(w.frame);
    settle(sim);
    expect(w.frame).toBe(Frame.typing);
  });

  test("walkers turn their back when going up and do not flicker between views", () => {
    const sim = new Sim();
    const agents = examples().slice(0, 6);
    const turns = new Map(agents.map((a) => [a.id, 0]));
    sim.sync(agents, 0, false, false);
    let before = new Map<string, string>();
    const seen = new Set<number>();
    while (sim.moving) {
      sim.advance(1);
      for (const w of sim.walkers.values()) seen.add(w.frame);
      const views = new Map([...sim.walkers].filter(([, w]) => w.steps.length).map(([id, w]) => [id, `${w.away} ${w.flip}`]));
      for (const [id, view] of views) if (before.has(id) && before.get(id) !== view) turns.set(id, turns.get(id)! + 1);
      before = views;
    }
    for (const f of [Frame.back, Frame.backA, Frame.backB]) expect(seen).toContain(f);
    expect(Math.max(...turns.values())).toBeLessThanOrEqual(6);
    const w = sim.walkers.get("demo-2")!;
    sim.sync(agents.slice(0, 2), 0, false, false);
    sim.advance(1);
    expect(w.away).toBe(false);
  });

  test("an idle agent falls asleep on the sofa and wakes up for work", () => {
    const sim = new Sim();
    const agent = examples()[3];
    sim.sync([agent], 0, false, true);
    expect(sim.relax(DOZE - 1)).toBe(false);
    expect(sim.relax(1)).toBe(true);
    const w = sim.walkers.get(agent.id)!;
    sim.sync([{ ...agent }], 0, false, true);
    expect(w.frame).toBe(Frame.asleep);
    sim.sync([{ ...agent, status: "thinking" }], 0, false, true);
    expect(w).toMatchObject({ frame: Frame.typing, rested: 0 });
  });

  test("agents without a sofa place stand in the lounge", () => {
    const sim = new Sim();
    sim.sync([{ ...examples()[3], seat: 5 }], 0, false, true);
    expect(sim.walkers.get("demo-3")).toMatchObject({ cell: cell("lounge", 5), frame: Frame.rest });
  });

  test("a finished agent walks out and disappears", () => {
    const sim = new Sim();
    const agents = examples().slice(0, 5);
    sim.sync(agents, 0, false, false);
    settle(sim);
    sim.sync(agents.slice(1), 0, false, false);
    expect(sim.walkers.get("demo-0")!.leaving).toBe(true);
    settle(sim);
    expect(sim.walkers.has("demo-0")).toBe(false);
    expect(sim.walkers.size).toBe(4);
  });

  test("a floor shows only its own six seats", () => {
    const sim = new Sim();
    const agents = Array.from({ length: 8 }, (_, seat): Agent => ({ ...examples()[0], id: `${seat}`, seat }));
    sim.sync(agents, 1, false, false);
    expect([...sim.walkers.keys()]).toEqual(["6", "7"]);
  });

  test("reduced motion skips the walk", () => {
    const sim = new Sim();
    sim.sync(examples(), 0, false, true);
    expect(sim.moving).toBe(false);
    expect(sim.walkers.get("demo-2")!.cell).toBe(cell("server", 2));
  });

  test("tools choose a place", () => {
    const at = (tool: string) => placeFor({ ...examples()[0], tool });
    expect(["Grep", "WebSearch", "Bash", "Edit"].map(at)).toEqual(["books", "books", "server", "desk"]);
  });
});

test("the demo fills two floors with one agent per seat", () => {
  const agents = examples();
  expect(agents.map((a) => a.seat)).toEqual(Array.from({ length: 12 }, (_, i) => i));
  expect(agents.every((a) => (a.status === "waiting") === (a.message !== ""))).toBe(true);
});

test("every piece of furniture has detailed art", () => {
  for (const { name } of furniture) expect(art[furnitureArt(name)], name).toBeTruthy();
});

test("activity follows the status first, then the tool", () => {
  const a = examples()[0];
  const tools = ["Read", "Grep", "Bash", "Edit", "Write", "NotebookEdit", "WebSearch", "WebFetch", "Task", "Other"];
  expect(tools.map((tool) => activity({ ...a, tool }))).toEqual([
    "read", "read", "shell", "edit", "edit", "edit", "web", "web", "team", "think",
  ]);
  expect((["waiting", "idle", "thinking"] as const).map((status) => activity({ ...a, status }))).toEqual(["wait", "idle", "think"]);
});

test("titles and durations", () => {
  const a = examples()[0];
  expect(title({ ...a, cwd: "C:\\projeler\\offaice" })).toBe("offaice");
  expect(title({ ...a, cwd: "" })).toBe("Claude Code");
  expect([20, 640, 7300].map(elapsed)).toEqual(["<1 dk", "10 dk", "2 sa"]);
});
