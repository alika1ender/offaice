import { describe, expect, test } from "vitest";
import { blocks, cell, pointCells, route, width } from "../src/map";
import { elapsed, examples, title, type Agent } from "../src/model";
import { placeFor, Sim } from "../src/sim";

const settle = (sim: Sim) => {
  for (let i = 0; i < 300 && sim.moving; i++) sim.advance(1);
};

describe("map", () => {
  test("every point reaches every other through adjacent free cells", () => {
    for (const a of pointCells)
      for (const b of pointCells) {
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
    const agents = examples();
    sim.sync(agents, 0, false, false);
    expect([...sim.walkers.values()].every((w) => w.cell === cell("door"))).toBe(true);
    settle(sim);
    const places = ["books", "desk", "server", "lounge", "desk"] as const;
    agents.forEach((a, i) => expect(sim.walkers.get(a.id)!.cell).toBe(cell(places[i], i)));
    expect(sim.walkers.get("demo-1")!.frame).toBe(3);
    expect(sim.walkers.get("demo-0")!.frame).toBe(0);
  });

  test("a finished agent walks out and disappears", () => {
    const sim = new Sim();
    const agents = examples();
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

test("titles and durations", () => {
  const a = examples()[0];
  expect(title({ ...a, cwd: "C:\\projeler\\offaice" })).toBe("offaice");
  expect(title({ ...a, cwd: "" })).toBe("Claude Code");
  expect([20, 640, 7300].map(elapsed)).toEqual(["<1 dk", "10 dk", "2 sa"]);
});
