// offaice • Sunroom. Generates individual native sprites and a matching Tiled map.
const { PNG } = require("pngjs"),
  fs = require("node:fs"),
  path = require("node:path");
const night = process.argv.includes("--night");
const out = path.join(__dirname, "../assets"),
  W = 768,
  H = 480,
  N = 44;
let seed = 173,
  random = () =>
    (seed = (Math.imul(1664525, seed) + 1013904223) >>> 0) / 4294967296;
const choice = (a) => a[Math.floor(random() * a.length)];
let make = () => new Uint32Array(W * H),
  base = make(),
  art = base;
const round = Math.round,
  pt = (x, y, z = 0) => [round(384 + (x - y) * 8), round(98 + (x + y) * 4 - z)];
const ink = 0x33313d,
  brown = 0x623f38,
  bone = 0xfff4d3,
  jade = 0x73e8cd,
  sky = 0x9dd9fa;
const wood = [0xffd293, 0xbb7950, 0xe4995e],
  oak = [0xe1a167, 0x884934, 0xa86546],
  paper = [0xfff9e2, 0xbeb5a7, 0xe6ded0],
  iron = [0x76818c, 0x384250, 0x4b5661],
  deep = [0x414557, 0x25263a, 0x363449],
  teal = [0x6ac2ae, 0x2d726e, 0x45998b],
  tomato = [0xff9672, 0xaa3b36, 0xe45c43],
  yellow = [0xffdf77, 0xc77930, 0xf8ae3c];
function pixel(x, y, c) {
  x = round(x);
  y = round(y);
  if (x >= 0 && x < W && y >= 0 && y < H) art[x + y * W] = c;
}
function line([a, b], [x, y], c) {
  let n = Math.max(Math.abs(a - x), Math.abs(b - y), 1);
  for (let i = 0; i <= n; i++)
    pixel(a + ((x - a) * i) / n, b + ((y - b) * i) / n, c);
}
function poly(p, c, edge) {
  let Y = p.map((q) => q[1]);
  for (let y = Math.min(...Y); y <= Math.max(...Y); y++) {
    let hits = [];
    for (let i = 0; i < p.length; i++) {
      let [a, b] = p[i],
        [x, h] = p[(i + 1) % p.length];
      if ((b <= y && h > y) || (b > y && h <= y))
        hits.push(a + ((x - a) * (y - b)) / (h - b));
    }
    hits.sort((a, b) => a - b);
    for (let i = 0; i + 1 < hits.length; i += 2)
      for (let x = round(hits[i]); x <= round(hits[i + 1]); x++) pixel(x, y, c);
  }
  for (let i = 0; i < p.length; i++)
    line(p[i], p[(i + 1) % p.length], edge ?? c);
}
function dot(x, y, w, h, c, k) {
  for (let i = -h; i <= h; i++) {
    let r = round(w * Math.sqrt(1 - (i / h) ** 2));
    for (let j = -r; j <= r; j++)
      pixel(x + j, y + i, k && (Math.abs(j) == r || Math.abs(i) == h) ? k : c);
  }
}
function rect(x, y, w, h, c) {
  for (let i = 0; i < h; i++)
    for (let j = 0; j < w; j++) pixel(x + j, y + i, c);
}
function top(x, y, z, w, h, c, e) {
  poly(
    [pt(x, y, z), pt(x + w, y, z), pt(x + w, y + h, z), pt(x, y + h, z)],
    c,
    e,
  );
}
function front(x, y, z, w, h, c, e) {
  poly(
    [pt(x, y, z), pt(x + w, y, z), pt(x + w, y, z + h), pt(x, y, z + h)],
    c,
    e,
  );
}
function side(x, y, z, w, h, c, e) {
  poly(
    [pt(x, y, z), pt(x, y + w, z), pt(x, y + w, z + h), pt(x, y, z + h)],
    c,
    e,
  );
}
function box(x, y, z, w, h, t, p, e = ink) {
  side(x + w, y, z, h, t, p[1], e);
  front(x, y + h, z, w, t, p[2], e);
  top(x, y, z + t, w, h, p[0], e);
}
function png(name, a, x = 0, y = 0, w = W, h = H) {
  if (night && name != "floor") return;
  if (night) name = "floor-night";
  let img = new PNG({ width: w, height: h });
  for (let j = 0; j < h; j++)
    for (let i = 0; i < w; i++) {
      const c = a[(j + y) * W + i + x];
      img.data.writeUInt32BE(c ? c * 256 + 255 : 0, 4 * (i + j * w));
    }
  fs.writeFileSync(path.join(out, name + ".png"), PNG.sync.write(img));
}
const grid = Array(N * N).fill(0),
  objects = [],
  points = [];
function block(x, y, w, h) {
  for (let i = x; i < x + w; i++)
    for (let j = y; j < y + h; j++) grid[i + j * N] = 1;
}
function point(name, x, y, extra) {
  points.push({
    id: points.length + 1,
    name,
    x: x * 4 + 2,
    y: y * 4 + 2,
    point: true,
    ...(extra && {
      properties: Object.entries(extra).map(([name, value]) => ({
        name,
        type: "int",
        value: round(value),
      })),
    }),
  });
}
// Lounge points sit on the walkable cell in front of a seat. The properties hold
// where the feet land (image pixels), the facing (1 right, -1 left) and seat lift.
function place(cell, x, y, face, lift = 0) {
  const [sx, sy] = pt(x, y);
  point("lounge", ...cell, { sx, sy, face, lift });
}
let plane = -0.8;
function piece(name, depth, render) {
  plane = depth;
  art = make();
  render();
  let left = W,
    right = 0,
    up = H,
    down = 0;
  for (let k = 0; k < art.length; k++)
    if (art[k]) {
      let i = k % W,
        j = Math.floor(k / W);
      left = Math.min(left, i);
      right = Math.max(right, i);
      up = Math.min(up, j);
      down = Math.max(down, j);
    }
  const saved = art;
  art = base;
  plane = -0.8;
  if (right < left) return;
  left -= left % 2;
  up -= up % 2;
  png(name, saved, left, up, right - left + 1, down - up + 1);
  objects.push({
    id: objects.length + 1,
    name,
    x: left / 2,
    y: up / 2,
    point: true,
    properties: [{ name: "depth", type: "int", value: round(depth) }],
  });
  art = base;
}
function shade(x, y, w, h) {
  top(x - 0.25, y - 0.125, 0, w + 0.875, h + 0.75, 0xbc916a);
  top(x, y, 0, w + 0.375, h + 0.25, 0x956951);
}
// Wide ash planks on a graphite foundation.
box(0, 0, -16, 44, 44, 16, [0xb88659, 0x3c3c48, 0x565463]);
box(0, 0, -8, 44, 44, 6, oak);
for (let y = 0; y < 44; y += 2)
  for (let x = -((y * 5) % 12); x < 44; x += 12) {
    let a = Math.max(0, x),
      w = Math.min(x + 12, 44) - a;
    if (!w) continue;
    top(
      a,
      y,
      0,
      w,
      2,
      choice([0xeabb86, 0xe8b57f, 0xf2c392, 0xeabd8e, 0xeeb681]),
      0xc58c5f,
    );
    line(pt(a + 0.25, y + 0.25), pt(a + w - 0.25, y + 0.25), 0xf6d09c);
    if (w > 2)
      for (let j = 0; j < 4; j++) {
        let k = choice([0.5, 0.75, 1.25, 1.5]),
          t = a + random() * (w - 2);
        line(pt(t, y + k), pt(t + 1.625, y + k), choice([0xdba773, 0xf5cb98]));
      }
  }
function blend(hex, light, k) {
  let v = 0;
  for (let j = 0; j <= 16; j += 8)
    v |=
      Math.round(((hex >> j) & 255) * (1 - k) + ((light >> j) & 255) * k) << j;
  return v;
}
// Window frames cast staggered light across the planks.
for (let x = 32; x < 737; x++)
  for (let y = 97; y < 450; y++) {
    const i = x + W * y;
    const a = (x - 384) / 16 + (y - 98) / 8,
      b = (384 - x) / 16 + (y - 98) / 8;
    if (a <= 0 || b <= 0 || a >= 44 || b >= 44) continue;
    const slit = (u, d) => d > 2 && d < 15 && u > 1 && u < 43 && u % 5 > 0.55;
    const sunny = slit(b + a * 0.35, a) || slit(a + b * 0.35, b);
    if (sunny) art[i] = blend(art[i], 0xfff5cb, 0.31);
    if (Math.min(a, b) < 1.5) art[i] = blend(art[i], 0x764947, 0.22);
  }
// Offset brick, glazed panels, and city view.
for (let s of [0, 1]) {
  let wall = (u, z, w, h, c, e) =>
    s ? front(u, 0, z, w, h, c, e) : side(0, u, z, w, h, c, e);
  let at = (u, z) => (s ? pt(u, 0, z) : pt(0, u, z));
  let ledge = (u, z, w, h, d, p) =>
    s ? box(u, 0, z, w, d, h, p) : box(0, u, z, d, w, h, p);
  wall(0, 0, 44, 89, s ? 0xc9bfa9 : 0xb9aa92, ink);
  for (let row = 0; row < 9; row++)
    for (let u = row % 2 ? -2 : 0; u < 44; u += 4) {
      let a = Math.max(0, u) + 0.125,
        b = Math.min(44, u + 4) - 0.125;
      wall(
        a,
        18 + row * 8,
        b - a,
        6,
        s
          ? choice([0xffefd1, 0xfcebc9, 0xf6dfbd])
          : choice([0xe9d1b4, 0xe4c9a9, 0xedd7b8]),
      );
    }
  wall(0, 0, 44, 20, s ? 0x67978d : 0x557f78, ink);
  for (let u = 1; u < 44; u += 2) wall(u, 1, 0.125, 17, 0x3e665e);
  ledge(0, 17, 44, 3, 0.5, wood);
  ledge(0, 0, 44, 4, 0.4, oak);
  for (let [a, w] of s
    ? [
        [2, 15],
        [18, 10],
        [33, 9],
      ]
    : [
        [2, 10],
        [15, 15],
        [32, 10],
      ]) {
    wall(a, 24, w, 58, 0x485368, ink);
    let u = a + 0.625,
      b = a + w - 0.625;
    const panorama = night
      ? [
          0xf4ab7c, 0xde8680, 0xb37288, 0x80577c, 0x554777, 0x433d70, 0x343965,
          0x29335e, 0x232b4d, 0x192344,
        ]
      : [
          0xfcb69d, 0xffc6a1, 0xffd69d, 0xffdfb5, 0xffe8cd, 0xbbe8ea, 0x9edbe9,
          0x83cfe7, 0x6cbdda, 0x579ac4,
        ];
    for (let k = 0; k < 50; k++)
      wall(u, 28 + k, b - u, 1, panorama[Math.floor(k / 5)]);
    for (let j = 0; j < 4; j++) {
      let t = u + random() * (b - u - 3),
        z = 58 + random() * 14;
      if (!night) wall(t, z, 3, 2, 0xfff8e5);
      else pixel(...at(t, z), 0xffdda1);
      if (!night) wall(t + 0.75, z + 2, 1.5, 2, 0xfff8e5);
      else pixel(...at(t + 2, z + 1), 0xc8d9ff);
    }
    for (let j = 0; j < 2; j++)
      for (let t = u; t < b - 0.125; t += 1.5) {
        let z = round(random() * 18) + 6 + (1 - j) * 9,
          v = Math.min(1.5, b - t);
        wall(
          t,
          28,
          v,
          z,
          choice(
            night
              ? j
                ? [0x2b3147, 0x323555, 0x434364]
                : [0x54547b, 0x645374, 0x685d89]
              : j
                ? [0x64789b, 0x8298b0, 0x697d9b]
                : [0xa9b6cf, 0xb6c6d3, 0xa0bad2],
          ),
        );
        if (v > 1)
          for (let h = 30; h < 27 + z; h += 4)
            for (let q of [0.25, 0.875])
              wall(
                t + q,
                h,
                0.25,
                1,
                choice(
                  night
                    ? [0x625577, 0xffcb73, 0xffefa8, 0xef9878, 0x3e4363]
                    : [0xf9edc6, 0xc5e5f2, 0x93adc5],
                ),
              );
      }
    if (s && a == 18) {
      const [u, v] = at(a + 7, 71);
      dot(u, v, 5, 5, night ? 0xfde9a2 : 0xfffaea);
      if (night) dot(u + 2, v - 2, 4, 4, 0x29335e);
    }
    for (let t = a + 5; t < a + w - 1; t += 5)
      wall(t, 26, 0.5, 54, 0x536779, ink);
    wall(a + 0.25, 67, w - 0.5, 2, 0x536779, ink);
    ledge(a - 0.25, 22, w + 0.5, 3, 1, paper);
  }
  ledge(0, 87, 44, 3, 0.6, iron);
  for (let u of s ? [0.7, 30.5, 43] : [0.75, 13.5, 31, 43]) {
    let [x, y] = at(u, 68);
    rect(x - 2, y - 10, 5, 23, ink);
    rect(x - 3, y - 7, 7, 16, 0x935431);
    rect(x - 2, y - 6, 5, 14, 0xffca59);
    rect(x - 1, y - 5, 3, 12, 0xfff6ae);
  }
}
for (let [x, y] of [
  [0, 0],
  [43.5, 0],
  [0, 43.5],
])
  box(x, y, 0, 0.625, 0.625, 90, iron);
// Wall clock
{
  let [x, y] = pt(30.6, 0, 62);
  dot(x, y, 14, 16, 0x354250, ink);
  dot(x, y, 11, 13, bone, brown);
  for (let i = 0; i < 12; i++) {
    let a = (i * Math.PI) / 6;
    pixel(x + 8 * Math.sin(a), y + 10 * Math.cos(a), ink);
  }
  line([x, y], [x - 6, y - 5], ink);
  line([x, y], [x + 4, y - 7], ink);
  dot(x, y, 1, 1, 0xd34e39);
}
function pot(a, b, z, k = 1) {
  let [x, y] = pt(a, b, z);
  function oval(h, w, d, c, e) {
    dot(x, y - round(h * k), round(w * k), round(d * k), c, e);
  }
  function leaf(dx, dy, h, c) {
    let q = (a, b) => [round(x + a * k), round(y - (h + b) * k)];
    poly(
      [
        q(0, 0),
        q(dx * 0.4 - 3, dy * 0.5),
        q(dx * 0.6 - 2, dy * 0.8),
        q(dx, dy),
        q(dx * 0.7 + 3, dy * 0.6),
        q(dx * 0.4 + 2, dy * 0.2),
      ],
      c,
      0x24503e,
    );
    line(q(0, 0), q(dx * 0.7, dy * 0.72), 0x438a50);
  }
  oval(3, 8, 3, ink);
  let q = (a, b) => [round(x + a * k), round(y - b * k)];
  poly(
    [q(-8, 3), q(-10, 13), q(10, 13), q(8, 3), q(4, 1), q(-4, 1)],
    0xd8cfc0,
    ink,
  );
  line(q(-6, 4), q(-7, 13), 0xfff9e8);
  line(q(-5, 4), q(-6, 13), 0xfff9e8);
  oval(13, 11, 5, bone, ink);
  oval(13, 9, 3, 0x553b35);
  for (let [u, v, c] of [
    [-4, 25, 0x4c994d],
    [5, 22, 0x60ad60],
    [-14, 19, 0x378452],
    [14, 14, 0x32714d],
    [-17, 8, 0x65a849],
    [3, 17, 0x76b34d],
    [15, 5, 0x4c9652],
    [-8, 8, 0x87c750],
    [6, 6, 0x61a348],
  ])
    leaf(u, v, 14, c);
}
function mug(a, b, z, p) {
  const [x, y] = pt(a, b, z);
  dot(x + 4, y - 5, 3, 3, p, ink);
  dot(x, y - 2, 4, 2, p, ink);
  rect(x - 4, y - 9, 9, 7, ink);
  rect(x - 3, y - 9, 7, 7, p);
  rect(x - 3, y - 7, 1, 4, bone);
  dot(x, y - 9, 4, 2, p, ink);
  dot(x, y - 9, 3, 1, brown);
}
function monitor(x, y, z, w, p) {
  box(x - 1, y - 0.125, z, 2, 1, 1, iron);
  box(x - 0.375, y, z, 0.75, 0.375, 8, deep);
  box(x - w / 2, y - 0.25, z + 6, w, 0.625, 23, iron);
  let l = x - w / 2 + 0.25;
  front(l, y + 0.375, z + 8, w - 0.5, 19, 0x1d293b, ink);
  front(l + 0.125, y + 0.375, z + 24, w - 0.75, 2, 0x36485a);
  for (let i = 0; i < 3; i++)
    pixel(
      ...pt(l + 0.25 + i * 0.25, y + 0.375, z + 25),
      [0xff9273, 0xffdc7e, jade][i],
    );
  if (p % 3 == 1) {
    for (let j = 0; j < 6; j++)
      front(
        l + 0.25 + (j * (w - 0.875)) / 6,
        y + 0.375,
        z + 10,
        0.35,
        choice([6, 10, 4, 12]),
        [jade, sky, 0xffbb76][j % 3],
      );
  } else {
    for (let j = 0; j < 5; j++)
      front(
        l + 0.35 + (j % 2) * 0.45,
        y + 0.375,
        z + 10 + j * 3,
        (w - 2) * (0.4 + random() * 0.6),
        0.5,
        [0xe09aaf, jade, 0x80aaff, 0xf9d989, jade][j],
      );
  }
  pixel(...pt(x + w / 2 - 0.5, y + 0.375, z + 7), jade);
}
function lamp(x, y, z) {
  let [u, v] = pt(x, y, z);
  dot(u, v, 6, 3, 0x37504c, ink);
  for (let i = 0; i < 3; i++) {
    line([u + i, v - 2], [u + 4 + i, v - 16], ink);
    line([u + 4 + i, v - 16], [u - 6 + i, v - 24], ink);
  }
  dot(u + 5, v - 16, 2, 2, yellow[0], ink);
  poly(
    [
      [u - 7, v - 26],
      [u - 2, v - 22],
      [u - 3, v - 15],
      [u - 17, v - 22],
    ],
    0xf6a83a,
    ink,
  );
  line([u - 15, v - 21], [u - 5, v - 16], 0xffeda7);
}
function rug(x, y, w, h, a, b) {
  top(x, y, 0, w, h, a, 0x805b4b);
  top(x + 0.25, y + 0.25, 0, w - 0.5, h - 0.5, b);
  top(x + 0.5, y + 0.5, 0, w - 1, h - 1, a);
  for (let t = 0.75; t < w - 0.25; t += 0.75)
    for (let s of [0.125, h - 0.125]) top(x + t, y + s, 0, 0.25, 0.05, b);
}
let seat = 0;
for (let y of [13, 27])
  for (let x of [9, 22, 35]) {
    let i = seat++;
    rug(x - 5, y - 3, 10, 9, i % 2 ? 0x819c99 : 0x8594a1, 0xe4e1bc);
    top(x - 4.25, y - 1.5, 0, 9, 4.75, 0x596472);
    piece("desk" + i, x + y + 2, () => {
      for (let t of [x - 4, x + 3.25])
        for (let q of [y - 1.875, y + 1.375])
          box(t, q, 0, 0.625, 0.625, 17, iron);
      box(x - 4, y - 1.875, 3, 8, 0.5, 8, oak);
      box(x + 1.25, y - 1.75, 1, 2.625, 3.75, 16, paper);
      for (let j of [2, 9]) {
        front(x + 1.375, y + 2, j, 2.375, 6, 0xd7d4c3, 0x766356);
        front(x + 2.125, y + 2, j + 3, 0.875, 1, 0x74645a);
      }
      box(x - 4.5, y - 2.25, 17, 9, 4.75, 4, wood);
      line(pt(x - 4.25, y + 2.375, 21), pt(x + 4.25, y + 2.375, 21), 0xffeeb4);
      top(x - 2.625, y - 0.125, 21, 5.25, 2.25, 0x5b6870, ink);
      if (i === 1 || i === 3 || i === 5) {
        monitor(x - 2, y - 1.25, 21, 3.75, i);
        monitor(x + 2, y - 1.25, 21, 3.75, i + 1);
      } else monitor(x - 0.25, y - 1.25, 21, 5.25, i);
      box(x - 2, y + 0.375, 21, 3.25, 1.25, 1, paper);
      for (let t = 0; t < 8; t++)
        for (let h = 0; h < 3; h++)
          pixel(
            ...pt(x - 1.75 + t * 0.375, y + 0.625 + h * 0.375, 22),
            0x75808a,
          );
      top(x + 1.7, y + 0.625, 21, 0.5, 0.75, bone, ink);
      if (i === 0 || i === 4) lamp(x + 3.5, y - 1.125, 21);
      if (i % 2)
        for (let j = 0; j < 2; j++)
          box(x - 4, y + 0.125, 21 + j * 2, 1.625, 1.75, 2, [teal, tomato][j]);
      else pot(x - 3.5, y - 0.1, 21, 0.52);
      mug(x + 3.375, y + 1, 21, [bone, 0xff7958, 0x69cfbd][i % 3]);
    });
    block(x - 4, y - 2, 9, 5);
    point("desk", x, y + 4);
    // Tucked task stool, just to the side of the sitting position.
    let a = x - 1,
      b = y + 3;
    piece("seat" + i, a + b, () => {
      let [u, v] = pt(a, b, 2);
      for (let dx of [-11, 11])
        for (let dy of [-4, 4]) {
          line([u, v - 2], [u + dx, v + dy], ink);
          dot(u + dx, v + dy, 2, 2, ink);
        }
      box(a - 0.25, b - 0.25, 1, 0.5, 0.5, 8, iron);
      box(a - 1.125, b - 1, 8, 2.25, 2, 4, teal);
      box(a - 1.125, b + 0.875, 10, 2.25, 0.5, 11, teal);
      front(a - 0.875, b + 1.375, 14, 1.75, 4, 0x397e78);
    });
    block(a - 1, b, 2, 1);
  }
// Library wall
for (let [i, y] of [7, 20, 33].entries()) {
  shade(0, y - 4, 3, 8);
  piece("library" + i, y + 1, () => {
    box(0, y - 4, 0, 3, 8, 41, oak);
    for (let z of [3, 16, 29]) {
      side(3, y - 3.75, z, 7.5, 11, 0x533a39, ink);
      for (let j = 0; j < 13; j++) {
        let t = y - 3.5 + j * 0.5,
          h = choice([7, 8, 10, 9]),
          c = choice([
            0x6a99b0, 0xffc070, 0x54ac93, 0xe37857, 0xffefb7, 0xefaa5d,
            0x9287a8,
          ]);
        side(3, t, z + 0.5, 0.25, h, c);
        pixel(...pt(3, t, z + h - 2), bone);
      }
      side(3, y - 3.75, z - 1, 7.5, 1, 0xffca79);
    }
    box(0, y - 4, 40, 3, 8, 2, wood);
    if (i == 1) {
      pot(1.75, y + 2, 42, 0.65);
      box(0.5, y - 3, 42, 2, 2, 7, paper);
    }
    if (i == 2)
      for (let j = 0; j < 3; j++)
        box(0.75, y + 1, 42 + j * 2, 1.75, 2, 2, [tomato, paper, teal][j]);
  });
  block(0, y - 4, 3, 8);
}
for (let [i, x] of [8, 21].entries()) {
  shade(x - 3, 0.5, 6, 3.5);
  piece("rack" + i, x + 3, () => {
    for (let t of [x - 3, x]) {
      box(t, 0.5, 0, 3, 3.5, 38, iron);
      front(t + 0.25, 4, 2, 2.5, 34, 0x252538, ink);
      for (let j = 0; j < 5; j++) {
        front(t + 0.375, 4, 4 + j * 6, 2.25, 4, 0x444957, ink);
        front(t + 0.625, 4, 6 + j * 6, 0.875, 0.5, 0x9da5af);
        for (let q of [1.875, 2.25])
          front(
            t + q,
            4,
            5 + j * 6,
            0.125,
            1,
            random() > 0.2 ? jade : 0xffb55e,
          );
      }
      top(t + 0.5, 1, 38, 2, 2, 0x4b515f, ink);
      for (let q = 1.25; q < 3; q += 0.5)
        top(t + 0.75, q, 38, 1.5, 0.05, 0x242839);
    }
  });
  block(x - 3, 0, 6, 4);
}
for (let [i, [x, y]] of [
  [2, 2],
  [2, 14],
  [2, 27],
  [42, 2],
  [42, 22],
  [42, 41],
  [4, 41],
  [16, 2],
].entries()) {
  piece("plant" + i, x + y, () => pot(x, y, 0, 1.3));
  block(x - 1, y - 1, 3, 3);
}
// Lounge: sofa and two armchairs around a coffee table, then a coffee bar.
rug(6, 34, 20, 9.75, 0xba795f, 0xffe4ac);
shade(12.5, 34.5, 12, 3.5);
for (let i of [0, 1, 2]) {
  const x = 13.25 + i * 3.5;
  // One piece per cushion, so depth sorting works along the sofa's length.
  piece("sofa" + i, x + 36.5, () => {
    if (!i) box(x - 0.75, 34.5, 0, 0.75, 3.5, 17, teal);
    box(x, 34.5, 0, 3.5, 3.5, 5, deep);
    box(x, 34.5, 5, 3.5, 1, 21, teal);
    box(x, 35.5, 5, 3.5, 2.5, 7, teal);
    line(pt(x + 0.25, 37.75, 12), pt(x + 3.25, 37.75, 12), 0x9fe0cd);
    if (i == 2) box(x + 3.5, 34.5, 0, 0.75, 3.5, 17, teal);
    if (i == 2) {
      // Throw pillow in the corner.
      const [u, v] = pt(x + 3, 35.75, 17);
      poly([[u - 7, v - 7], [u + 5, v - 5], [u + 6, v + 5], [u - 6, v + 5]], 0xffc65c, ink);
      line([u - 5, v - 5], [u + 3, v - 4], 0xffe39a);
    }
  });
  place([round(x + 1), 39], x + 1.75, 38.25, -1);
}
block(12, 34, 13, 4);
for (let [i, y] of [34.5, 39.25].entries()) {
  shade(6.5, y, 4, 3.75);
  piece("armchair" + i, y + 8.5, () => {
    box(6.5, y, 0, 4, 3.75, 5, deep);
    box(6.5, y, 5, 1, 3.75, 21, tomato);
    box(7.5, y, 5, 3, 0.75, 11, tomato);
    box(7.5, y + 0.75, 5, 3, 2.25, 7, tomato);
    box(7.5, y + 3, 5, 3, 0.75, 11, tomato);
  });
  block(6, Math.floor(y), 5, 4);
  place([11, Math.floor(y) + 2], 10.75, y + 1.9, 1);
}
shade(14.5, 40.5, 6, 2.25);
piece("table", 14.5 + 42, () => {
  for (let t of [14.75, 19.75])
    for (let q of [40.75, 42.25]) box(t, q, 0, 0.5, 0.5, 8, oak);
  box(14.5, 40.5, 8, 6, 2.25, 2, wood);
  box(15, 41, 10, 1.75, 1.25, 1, [sky, 0x4d7a9c, 0x6fa6c8]);
  box(15.1, 41.1, 11, 1.5, 1, 1, paper);
  mug(18, 41.5, 10, 0xff7958);
  pot(19.7, 41.4, 10, 0.42);
});
block(14, 40, 7, 3);
shade(29, 35, 8, 2.75);
piece("bar", 29 + 37, () => {
  box(29, 35, 0, 8, 2.75, 19, oak);
  for (let t = 0; t < 4; t++) {
    front(29.25 + t * 2, 37.75, 3, 1.5, 13, 0xc27f50, 0x884934);
    pixel(...pt(30.5 + t * 2, 37.75, 10), bone);
  }
  box(28.75, 34.75, 19, 8.5, 3.25, 2, paper);
  // Espresso machine.
  box(29.5, 35.25, 21, 2.75, 1.75, 4, iron);
  box(29.5, 35.25, 25, 2.75, 0.75, 8, iron);
  box(29.5, 35.25, 33, 2.75, 1.75, 6, tomato);
  front(30, 37, 35, 0.5, 2, jade);
  front(31, 37, 35, 0.75, 2, bone);
  front(30.75, 36.75, 29, 0.25, 4, ink);
  mug(30.75, 36.75, 25, bone);
  // Cups, a jar of beans and a small plant.
  mug(33.25, 36.75, 21, 0x69cfbd);
  mug(34.25, 36.75, 21, 0xffca59);
  box(33, 35.25, 21, 1, 1, 9, [0xd9eef0, 0x6d4438, 0x82543f]);
  pot(36, 36, 21, 0.55);
});
block(28, 34, 10, 4);
shade(33.5, 40, 2.5, 2.5);
piece("counter", 33.5 + 42, () => {
  box(34.5, 41, 0, 0.75, 0.75, 17, iron);
  box(33.25, 39.75, 17, 3.25, 3, 2, wood);
  mug(34.25, 41.75, 19, 0x69cfbd);
});
block(33, 39, 4, 4);
piece("stool", 31.5 + 41, () => {
  for (let [t, q] of [[31, 40.5], [32.25, 40.5], [31, 41.75], [32.25, 41.75]])
    box(t, q, 0, 0.25, 0.25, 13, iron);
  box(30.75, 40.25, 13, 2, 2, 3, teal);
});
block(30, 40, 3, 2);
place([31, 42], 32.75, 41.25, 1, 5);
point("door", 26, 43);
// Breaks: 0 coffee, 1 books, 2 window view.
for (let [x, y, activity] of [
  [30, 38, 0],
  [4, 18, 1],
  [35, 3, 2],
  [27, 36, 0],
  [4, 31, 1],
  [38, 3, 2],
  [4, 5, 1],
  [30, 2, 2],
])
  point("break", x, y, { activity });
png("floor", base);
for (const p of points)
  if (grid[(p.x >> 2) + (p.y >> 2) * 44]) throw Error(JSON.stringify(p));
const layers = [
  { type: "imagelayer", name: "floor", image: "floor.png" },
  { type: "objectgroup", name: "furniture", objects },
  {
    type: "tilelayer",
    name: "collision",
    width: N,
    height: N,
    data: grid,
    visible: false,
  },
  { type: "objectgroup", name: "poi", objects: points },
];
fs.writeFileSync(
  path.join(out, "office.tmj"),
  JSON.stringify({
    type: "map",
    orientation: "isometric",
    width: N,
    height: N,
    tilewidth: 8,
    tileheight: 4,
    layers,
  }),
);
