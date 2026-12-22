import raw from "../../assets/office.tmj?raw";

interface MapObject {
  name: string;
  x: number;
  y: number;
  properties?: { name: string; value: number }[];
}
interface Layer {
  objects?: MapObject[];
  data?: number[];
}
const map: { width: number; layers: Layer[] } = JSON.parse(raw);

export const VIEW = { width: 384, height: 240 };
export const width = map.width;
export const furniture = map.layers[1].objects!;
export const blocks = map.layers[2].data!;
export const points = map.layers[3].objects!;

export type Place = "door" | "desk" | "books" | "server" | "lounge";

const cellOf = (p: MapObject) => Math.floor(p.x / 4) + Math.floor(p.y / 4) * width;
export const pointCells = points.map(cellOf);

export function cell(place: Place, seat = 0): number {
  const list = points.filter((p) => p.name === place);
  return cellOf(list[seat % list.length]);
}

const at = (x: number, y: number) => x + y * width;

/**
 * Sofa seats: the free cell in front of each, and where the seated character's feet go.
 * Seats 4 and 5 of a floor have no sofa place and stand at their lounge point.
 */
export const SOFA: { cell: number; x: number; y: number; depth: number }[] = [
  { cell: at(5, 42), x: 56, y: 143.5, depth: 47.4 },
  { cell: at(37, 42), x: 176, y: 203.5, depth: 74.6 },
  { cell: at(8, 42), x: 68, y: 149.5, depth: 47.6 },
  { cell: at(35, 42), x: 164, y: 197.5, depth: 74.4 },
];

/** How far a chair in use is pulled out from under the desk. */
export const CHAIR = { x: -4, y: 4 };
/** Where the feet of a character on that desk's chair go. */
export function chairSeat(seat: number): { x: number; y: number } {
  const chair = furniture.find((f) => f.name === `seat${seat}`)!;
  return { x: chair.x + CHAIR.x + 15, y: chair.y + CHAIR.y + 10 };
}

/** Cell to scene coordinates (y grows downwards). */
export function project(n: number): { x: number; y: number; depth: number } {
  const x = n % width;
  const y = Math.floor(n / width);
  return { x: 192 + (x - y) * 4, y: 51 + (x + y) * 2, depth: x + y + 0.5 };
}

/** A* over free cells. Returns the cells after `start`, or [] if unreachable. */
export function route(start: number, end: number): number[] {
  const open = new Set([start]);
  const cost = new Map([[start, 0]]);
  const parent = new Map<number, number>();
  const estimate = (n: number) =>
    cost.get(n)! +
    Math.abs((n % width) - (end % width)) +
    Math.abs(Math.floor(n / width) - Math.floor(end / width));
  while (open.size) {
    let n = -1;
    let best = Infinity;
    for (const c of open) {
      const e = estimate(c);
      if (e < best || (e === best && c < n)) [n, best] = [c, e];
    }
    if (n === end) {
      const steps: number[] = [];
      for (let p = n; p !== start; p = parent.get(p)!) steps.push(p);
      return steps.reverse();
    }
    open.delete(n);
    for (const k of [n - 1, n + 1, n - width, n + width]) {
      if (blocks[k] !== 0 || Math.abs((k % width) - (n % width)) > 1) continue;
      const g = cost.get(n)! + 1;
      if (g < (cost.get(k) ?? Infinity)) {
        cost.set(k, g);
        parent.set(k, n);
        open.add(k);
      }
    }
  }
  return [];
}
