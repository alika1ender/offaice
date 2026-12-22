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
