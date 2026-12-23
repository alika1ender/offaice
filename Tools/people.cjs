// offaice · The studio. Standalone 48 × 76 character animation cells.
// All contours, palettes and poses are generated here, with no image inputs.
const { PNG } = require("pngjs"),
  fs = require("node:fs"),
  path = require("node:path");
const W = 48,
  H = 76,
  N = 24,
  sheet = new PNG({ width: W * N, height: H * 16 });
const swatch = (s) => s.split(" ").map((x) => parseInt(x, 16));
const ink = 0x2d2533,
  dark = 0x201e29,
  paper = 0xfff9e9;
const skins = [
  "9b4640 cd7451 ef9c6e ffc291 ffdbad",
  "844339 b55f40 d88153 eea669 ffc98c",
  "542d35 783d34 9d5141 bf7050 df9568",
  "9d4b45 d27860 f2a67f ffcca5 ffe3bc",
  "4e2a30 693534 8e4838 a35a44 c77f56",
  "854230 ae5a3e c67350 dd905d f7b57d",
].map(swatch);
const dyes = [
  "251e2a 362633 4d3541 6d494b 96695b", // espresso
  "241e2e 2f293d 403b55 58526c 78758c",
  "502736 753340 a54736 cc623e f69255",
  "693731 aa6036 df9243 f7be61 ffe398",
  "443d52 656078 9292a2 bec1ce e5eaf0",
  "58253c 963a56 d3536f f48388 ffbaa2",
  "2b202a 3a2330 592f34 7c4240 a95d4d",
  "4b2c36 744537 98593c bf804e e9aa6e",
].map(swatch);
const clothes = {
  ink: "1b2030 253045 36465e 4e6680 7894a4",
  pine: "15343c 1d4950 256667 37857d 6ab4a2",
  ocean: "202b4b 314478 425da5 6185d0 8fb4f8",
  cream: "6a4947 9e745e d1a985 f2d4a7 fdeccc",
  coral: "6e2739 9f3540 d45143 f4784d ffa568",
  sky: "243e59 356282 528cb2 79bdd7 b7e5ee",
  grape: "412748 5d416d 8261a1 a686c5 cab6de",
  moss: "2e4136 485c3c 688052 95a565 bdd18a",
  honey: "873932 b4622f df8c36 ffbd4a ffdb77",
  mint: "1d4945 27695d 419382 6dc1a1 abefc9",
  lilac: "4c3b62 715884 917cac b69ada e2cfff",
  milk: "51475a 817785 b8b0ad e6e3d6 fffbed",
  denim: "232c42 2f3d55 3a5775 51769a 82a4b7",
  rose: "74263e a73455 da5e71 f6848d ffb3b2",
};
for (let k in clothes) clothes[k] = swatch(clothes[k]);
// skin, hair, jacket, trousers, accessories, cut, garment, glasses, audio
const people = [
  [1, 0, "pine", "ink", "honey", "wave", "suit", "thin", 0],
  [3, 6, "coral", "ink", "honey", "bob", "jacket", "", 1],
  [2, 1, "ocean", "denim", "milk", "curl", "hood", "", 0],
  [0, 2, "moss", "ink", "coral", "bun", "bib", "round", 0],
  [4, 0, "ink", "denim", "honey", "cap", "jacket", "", 0],
  [3, 3, "sky", "ink", "rose", "pony", "suit", "", 0],
  [5, 4, "ink", "cream", "mint", "quiff", "scarf", "thin", 0],
  [1, 1, "honey", "denim", "rose", "puffs", "bib", "", 0],
  [3, 7, "denim", "ink", "mint", "wave", "jacket", "round", 0],
  [0, 5, "pine", "ink", "rose", "pixie", "hood", "", 0],
  [2, 0, "cream", "ink", "coral", "cap", "vest", "thin", 0],
  [5, 1, "honey", "ink", "pine", "wrap", "scarf", "", 0],
  [4, 1, "coral", "ink", "mint", "quiff", "vest", "", 1],
  [2, 0, "cream", "denim", "rose", "pony", "suit", "", 0],
  [0, 3, "mint", "denim", "ocean", "pixie", "jacket", "round", 0],
  [3, 4, "grape", "ink", "lilac", "bob", "hood", "", 1],
];
const pixels = new Int32Array(W * H);
let ox = 0,
  oy = 0;
function p(x, y, c) {
  x = Math.round(x) + ox;
  y = Math.round(y) + oy;
  if (x >= 0 && x < W && y >= 0 && y < H) pixels[x + W * y] = c;
}
function line(x0, y0, x1, y1, c) {
  let n = Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0), 1);
  for (let i = 0; i <= n; i++)
    p(x0 + ((x1 - x0) * i) / n, y0 + ((y1 - y0) * i) / n, c);
}
function box(x, y, w, h, c) {
  for (let j = 0; j < h; j++) line(x, y + j, x + w - 1, y + j, c);
}
function shape(c, ...xy) {
  let ys = xy.filter((_, i) => i % 2);
  for (let y = Math.min(...ys); y <= Math.max(...ys); y++) {
    let X = [];
    for (let j = 0; j < xy.length; j += 2) {
      let [x0, y0] = [xy[j], xy[j + 1]],
        k = (j + 2) % xy.length,
        [x1, y1] = [xy[k], xy[k + 1]];
      if ((y0 <= y && y1 > y) || (y1 <= y && y0 > y))
        X.push(x0 + ((x1 - x0) * (y - y0)) / (y1 - y0));
    }
    X.sort((a, b) => a - b);
    for (let j = 0; j < X.length - 1; j += 2)
      line(Math.round(X[j]), y, Math.round(X[j + 1]), y, c);
  }
  for (let j = 0; j < xy.length; j += 2)
    line(xy[j], xy[j + 1], xy[(j + 2) % xy.length], xy[(j + 3) % xy.length], c);
}
function ellipse(x, y, w, h, c) {
  for (let j = -h; j <= h; j++) {
    let r = Math.round(Math.sqrt(1 - (j * j) / (h + 0.15) ** 2) * w);
    line(x - r, y + j, x + r, y + j, c);
  }
}
function oval(x, y, w, h, c, edge = ink) {
  ellipse(x, y, w, h, edge);
  ellipse(x, y, w - 1, h - 1, c);
}
function stroke(x, y, x2, y2, r, c) {
  const n = Math.max(Math.abs(x2 - x), Math.abs(y2 - y), 1);
  for (let i = 0; i <= n; i++)
    ellipse(x + ((x2 - x) * i) / n, y + ((y2 - y) * i) / n, r, r, c);
}
function draw(n, pose) {
  const [s, t, a, b, acc, cut, outfit, spec, phones] = people[n];
  const S = skins[s],
    C = clothes[a],
    T = clothes[b],
    A = clothes[acc],
    hair = dyes[t];
  const back = pose >= 10 && pose <= 14,
    typing = pose === 13 || pose === 14,
    lounging = pose >= 18, // 18 sit, 19 eyes closed, 20 mug, 21 sip, 22 read, 23 chat
    sit = typing || lounging,
    walk = [1, 2, 6, 10, 11, 12].includes(pose);
  const step =
    pose === 1 || pose === 10 ? 1 : pose === 2 || pose === 11 ? -1 : 0;
  const waiting = pose === 3 || pose === 8,
    reading = pose === 5 || pose === 9 || pose === 22,
    mug = [4, 15, 16, 20, 21].includes(pose),
    sipping = pose === 16 || pose === 21;
  const lift = +!!step,
    smile = pose === 17 || pose === 23,
    blink = [7, 8, 9, 15, 19].includes(pose),
    jump = pose === 17 ? 2 : 0;
  const off = (sit ? 3 : 0) - (lift + jump);
  pixels.fill(0);
  ox = oy = 0;
  function leg(near) {
    let swing = near ? step : -step,
      x = near ? 19 : 27,
      y = near ? 71 : 68;
    let ankle = x + (sit ? 6 : swing * 5),
      foot = y + (back ? -1 : 1) * swing * 2 - (sit ? 2 : 0) - jump;
    const knee = x + (sit ? 7 : swing * 3),
      mid = sit ? 58 : 59 - jump;
    const shade = near ? 2 : 1;
    stroke(x, 51 + off, knee, mid, 4, ink);
    stroke(knee, mid, ankle, foot - 5, 4, ink);
    stroke(x, 51 + off, knee, mid, 3, T[shade]);
    stroke(knee, mid, ankle, foot - 5, 3, T[shade]);
    line(x - 2, 53 + off, knee - 2, mid, T[shade + 1]);
    line(knee - 2, mid + 1, ankle - 2, foot - 6, T[shade + 1]);
    line(ankle - 3, foot - 6, ankle + 2, foot - 5, T[0]);
    box(ankle - 2, foot - 5, 5, 2, C[4]);
    const toe = back ? -2 : 1;
    shape(
      ink,
      ankle - 4,
      foot - 3,
      ankle + 1,
      foot - 5,
      ankle + 5,
      foot - 3 + toe,
      ankle + 6,
      foot - 1 + toe,
      ankle + 5,
      foot + toe,
      ankle - 2,
      foot + 1,
      ankle - 4,
      foot,
    );
    line(ankle - 3, foot - 1, ankle + 4, foot - 1 + toe, 0xe0d9ca);
    line(ankle - 3, foot - 2, ankle + 2, foot - 3, near ? T[2] : T[1]);
    box(ankle + 1, foot - 3, 2, 1, 0xe6ddcc);
    p(ankle - 2, foot - 2, A[3]);
  }
  leg(false);
  leg(true);
  oy = off;
  function arm(near) {
    let x = near ? (typing ? 23 : 16) : 30,
      y = near ? 41 : 39;
    let handX = x - (near ? 1 : -1) * (walk ? step * 5 + 1 : 0),
      handY = near ? 52 : 49;
    let elbow = x + (near ? -2 : 2),
      bend = near ? 48 : 46;
    if (typing) {
      handX = near ? 33 : 39;
      handY = near ? (pose === 13 ? 44 : 42) : 40;
      elbow = near ? 21 : 34;
      bend = near ? 48 : 43;
    } else if (reading) {
      handX = near ? 27 : 34;
      handY = near ? 47 : 45;
    } else if (waiting) {
      handX = near ? 28 : 21;
      handY = near ? 46 : 48;
    } else if (mug && near) {
      handX = 27;
      handY = sipping ? 39 : 46;
    } else if (smile && !near) {
      elbow = 36;
      bend = 38;
      handX = 39;
      handY = 31;
    } else if (lounging) {
      // Hands rest in the lap.
      handX = near ? 25 : 31;
      handY = near ? 51 : 50;
    }
    if (walk) {
      elbow += near ? -step * 2 : step * 2;
      handY -= 2;
    }
    let col = near ? C[3] : C[2];
    stroke(x, y, elbow, bend, 4, ink);
    stroke(elbow, bend, handX, handY, 3, ink);
    stroke(x, y, elbow, bend, 3, col);
    stroke(elbow, bend, handX, handY, 2, col);
    line(x - 2, y, elbow - 2, bend - 1, near ? C[4] : C[3]);
    if (near) line(x + 2, y, elbow + 2, bend - 2, C[1]);
    let wx = Math.round(handX * 0.66 + elbow * 0.34),
      wy = Math.round(handY * 0.66 + bend * 0.34);
    ellipse(wx, wy, 2, 2, C[1]);
    line(wx - 2, wy, wx, wy, C[2]);
    oval(handX, handY, 3, 3, S[2]);
    box(handX - 2, handY - 1, 4, 2, S[3]);
    p(handX + 1, handY + 1, S[1]);
  }
  arm(false);
  // Jacket, neck and seam. Large flat patches read at one display pixel.
  shape(ink, 14, 39, 19, 35, 27, 34, 32, 38, 32, 51, 27, 54, 18, 54, 14, 51);
  shape(C[2], 15, 39, 22, 35, 28, 36, 31, 38, 31, 50, 25, 53, 17, 52, 15, 49);
  shape(C[3], 17, 38, 23, 35, 29, 36, 30, 49, 26, 51, 18, 50);
  line(17, 50, 26, 51, C[1]);
  line(26, 51, 31, 49, C[1]);
  box(20, 33, 7, 7, S[1]);
  box(22, 36, 5, 3, S[2]);
  if (back) {
    line(17, 39, 23, 41, C[1]);
    line(23, 41, 29, 39, C[1]);
    if (outfit == "hood" || outfit == "jacket" || outfit == "vest") {
      shape(C[0], 15, 37, 19, 42, 24, 45, 29, 41, 30, 36);
      shape(C[2], 15, 37, 20, 41, 24, 43, 28, 41, 29, 37);
      line(17, 37, 22, 40, C[4]);
      line(22, 40, 28, 38, C[4]);
    }
    if (outfit == "bib") {
      line(19, 36, 27, 50, T[1]);
      line(20, 36, 28, 50, T[3]);
      line(28, 37, 17, 51, T[1]);
      line(29, 37, 18, 51, T[3]);
    }
  } else {
    if (outfit == "suit" || outfit == "jacket" || outfit == "vest") {
      shape(C[1], 20, 37, 25, 40, 28, 36, 30, 49, 26, 52, 22, 51);
      shape(paper, 22, 38, 26, 40, 28, 38, 29, 49, 26, 51, 24, 50);
      line(20, 39, 23, 50, C[0]);
      line(28, 39, 30, 49, C[0]);
      if (outfit == "suit") {
        shape(C[4], 18, 38, 21, 37, 24, 48, 19, 42, 21, 41);
        shape(C[4], 27, 38, 30, 38, 29, 42, 30, 43, 27, 47);
        if (n === 0) {
          box(25, 40, 2, 5, A[2]);
          box(25, 40, 3, 2, A[3]);
        }
      } else {
        box(19, 42, 3, 3, A[2]);
        line(19, 42, 21, 42, A[4]);
        if (outfit == "jacket") line(25, 42, 28, 42, A[2]);
      }
    } else if (outfit == "bib") {
      shape(
        T[2],
        19,
        36,
        21,
        37,
        22,
        42,
        28,
        41,
        28,
        36,
        30,
        38,
        30,
        50,
        26,
        53,
        18,
        52,
        19,
        47,
      );
      box(22, 44, 6, 5, T[1]);
      box(22, 44, 6, 3, T[3]);
      p(21, 42, 0xffcf73);
      p(29, 41, 0xffcf73);
    } else if (outfit == "scarf") {
      line(20, 38, 28, 40, A[0]);
      line(22, 40, 22, 48, A[2]);
      line(23, 40, 23, 50, A[3]);
      box(22, 47, 2, 1, A[4]);
      line(19, 37, 27, 39, A[3]);
    } else {
      line(17, 37, 24, 41, C[1]);
      line(19, 37, 24, 40, C[4]);
      line(24, 41, 28, 38, C[1]);
      box(23, 41, 1, 4, paper);
      box(27, 41, 1, 3, paper);
      line(21, 48, 23, 46, C[2]);
      line(23, 46, 28, 46, C[2]);
      line(28, 46, 30, 48, C[2]);
    }
  }
  if (!reading) arm(true);
  if (mug) {
    const y = sipping ? 34 : 41;
    oval(27, y + 3, 3, 3, C[2]);
    box(28, y, 8, 8, ink);
    box(29, y, 6, 7, 0xe4dcd7);
    box(29, y, 3, 6, paper);
    ellipse(31, y, 4, 1, ink);
    line(30, y, 34, y, 0x824933);
    box(31, y + 3, 2, 2, 0xd96041);
  }
  // Heads turn in 3/4 perspective.
  oy += reading ? 2 : 0;
  ox += waiting ? -1 : smile ? 1 : 0;
  let [h0, h1, h2, h3, h4] = hair;
  if (cut == "wrap") [h0, h1, h2, h3, h4] = A;
  if (cut == "bob" || cut == "wrap") {
    shape(
      ink,
      12,
      22,
      34,
      21,
      35,
      34,
      37,
      38,
      31,
      41,
      24,
      39,
      18,
      43,
      11,
      40,
      9,
      37,
    );
    shape(h1, 12, 23, 33, 24, 34, 35, 35, 38, 31, 40, 24, 38, 17, 41, 11, 38);
  }
  if (cut == "pony") {
    oval(11, 21, 6, 7, h2);
    oval(8, 29, 5, 8, h2);
    shape(h0, 5, 29, 13, 27, 10, 37, 4, 40, 7, 36, 3, 37);
    shape(h2, 4, 28, 12, 27, 8, 35, 5, 36);
    line(5, 26, 5, 32, h4);
    line(6, 22, 10, 18, h4);
    box(10, 17, 4, 7, A[3]);
  }
  if (cut == "bun" || cut == "puffs") {
    const puff = (x, y, r) => {
      oval(x, y, r, r - 1, h1);
      ellipse(x - 1, y - 1, r - 2, r - 3, h2);
      line(x - 4, y - 1, x - 1, y - 4, h3);
      box(x, y - 4, 3, 1, h4);
      line(x + 1, y + 2, x + 4, y - 2, h0);
    };
    if (cut == "puffs") {
      puff(35, 14, 6);
      puff(8, 12, 7);
      box(11, 17, 4, 2, A[3]);
    } else {
      puff(17, 11, 8);
      box(13, 14, 9, 2, A[3]);
    }
  }
  if (!back) {
    shape(
      ink,
      13,
      19,
      30,
      16,
      34,
      20,
      35,
      27,
      34,
      33,
      30,
      37,
      23,
      38,
      17,
      35,
      12,
      29,
    );
    shape(
      S[2],
      14,
      20,
      30,
      17,
      33,
      20,
      34,
      27,
      33,
      32,
      29,
      36,
      24,
      37,
      17,
      34,
      14,
      29,
    );
    shape(S[3], 17, 22, 32, 20, 33, 27, 32, 32, 29, 35, 24, 35, 18, 32);
    line(18, 24, 20, 30, S[4]);
    line(22, 33, 25, 34, S[4]);
    p(28, 29, S[4]);
    if (n == 6 || n == 10) {
      shape(
        h1,
        16,
        28,
        20,
        33,
        25,
        34,
        27,
        33,
        31,
        34,
        33,
        31,
        32,
        36,
        27,
        39,
        20,
        37,
        17,
        34,
      );
      line(20, 35, 23, 37, h3);
      line(23, 37, 28, 38, h2);
      box(27, 36, 3, 1, h3);
    }
    // Eye direction, eyebrows and ear.
    for (const [x, y] of [
      [23, 28],
      [31, 27],
    ]) {
      line(x - 2, y - 3, x + 1, y - 4, h0);
      if (blink || smile) {
        line(x - 1, y, x + 1, y - 1, ink);
        p(x + 2, y, ink);
      } else {
        box(x - 1, y - 1, 3, 4, ink);
        box(x - 1, y - 1, 1, 1, paper);
        p(x, y + 2, 0x593939);
      }
    }
    line(28, 29, 29, 31, S[1]);
    p(28, 31, S[1]);
    if (smile || sipping) {
      box(26, 33, 4, 2, S[0]);
      line(26, 33, 29, 33, paper);
    } else {
      line(26, 33, 29, 33, S[0]);
      if (!waiting) p(30, 32, S[0]);
    }
    if (n == 1 || n == 3 || n == 5 || n == 7 || n == 9 || n == 13 || n == 15) {
      line(20, 31, 22, 31, 0xd57062);
      p(32, 30, 0xd57062);
    }
    if (spec) {
      const c = spec == "round" ? ink : 0x473840;
      for (let [x, y, w] of [
        [23, 28, 4],
        [32, 27, 3],
      ]) {
        line(x - w + 1, y - 3, x + w - 1, y - 3, c);
        line(x - w, y - 2, x - w, y + 2, c);
        line(x + w, y - 2, x + w, y + 1, c);
        line(x - w + 1, y + 3, x + w - 1, y + 2, c);
        line(x - w + 1, y - 2, x - w + 2, y - 2, 0xffedca);
        if (spec == "round") p(x - w + 1, y - 3, A[3]);
      }
      line(27, 27, 29, 26, c);
      line(15, 26, 19, 27, c);
    }
  }
  // Hair silhouette, individual locks, rim highlights.
  shape(
    ink,
    11,
    29,
    10,
    20,
    13,
    16,
    18,
    13,
    28,
    12,
    33,
    15,
    36,
    21,
    32,
    24,
    28,
    22,
    21,
    23,
    17,
    27,
    17,
    33,
    14,
    34,
  );
  shape(
    h1,
    12,
    29,
    11,
    20,
    15,
    16,
    19,
    14,
    28,
    13,
    32,
    16,
    35,
    21,
    31,
    23,
    29,
    21,
    20,
    22,
    16,
    27,
    16,
    32,
    14,
    33,
  );
  shape(
    h2,
    12,
    25,
    12,
    19,
    17,
    15,
    27,
    13,
    32,
    16,
    34,
    20,
    28,
    18,
    18,
    23,
    14,
    28,
  );
  line(13, 21, 17, 16, h3);
  line(18, 16, 24, 14, h4);
  if (back) {
    oval(22, 26, 12, 11, h1);
    ellipse(23, 23, 11, 9, h2);
    line(13, 25, 17, 19, h3);
    line(17, 19, 23, 17, h4);
    line(14, 28, 17, 30, h3);
    line(20, 30, 27, 31, h1);
    if (cut == "bob" || cut == "wrap") {
      shape(h2, 12, 24, 33, 23, 34, 37, 29, 39, 26, 38, 17, 40, 11, 38);
      line(14, 29, 14, 37, h3);
      line(17, 31, 18, 39, h1);
    }
  }
  if (cut == "wave" || cut == "pixie" || cut == "quiff") {
    shape(
      ink,
      14,
      21,
      11,
      15,
      15,
      16,
      14,
      11,
      21,
      13,
      26,
      9,
      26,
      12,
      32,
      12,
      36,
      15,
      37,
      20,
      34,
      22,
      29,
      21,
      24,
      24,
      25,
      21,
      20,
      23,
      19,
      20,
    );
    shape(
      h2,
      15,
      20,
      13,
      17,
      17,
      17,
      16,
      13,
      21,
      14,
      25,
      11,
      25,
      14,
      31,
      13,
      35,
      16,
      36,
      19,
      32,
      21,
      29,
      19,
      26,
      21,
      27,
      19,
      21,
      22,
      22,
      19,
    );
    line(17, 18, 22, 15, h3);
    line(23, 15, 31, 14, h4);
    line(29, 17, 33, 17, h3);
    line(21, 20, 25, 18, h1);
    p(24, 13, h3);
    if (cut == "pixie" && !back) {
      shape(h1, 15, 20, 30, 17, 26, 21, 17, 26, 16, 29);
      shape(h2, 14, 19, 28, 17, 23, 21, 18, 23, 16, 26);
      line(16, 22, 21, 18, h4);
    }
    if (cut == "quiff") {
      line(12, 23, 16, 21, h3);
      line(12, 25, 15, 24, h0);
    }
  } else if (cut == "bob") {
    if (back) {
      line(14, 21, 21, 17, h3);
      line(15, 24, 20, 21, h3);
      line(27, 36, 31, 32, h1);
    }
    if (!back) {
      shape(
        ink,
        13,
        18,
        26,
        16,
        21,
        24,
        18,
        26,
        17,
        39,
        14,
        40,
        11,
        37,
        11,
        27,
      );
      shape(h2, 14, 18, 24, 17, 20, 23, 16, 26, 16, 37, 14, 39, 12, 36, 12, 26);
      line(13, 24, 17, 18, h3);
      line(14, 29, 14, 36, h3);
      shape(
        h0,
        21,
        21,
        30,
        16,
        35,
        22,
        35,
        24,
        31,
        23,
        29,
        21,
        29,
        24,
        23,
        24,
        25,
        21,
        21,
        25,
      );
      shape(
        h2,
        20,
        20,
        29,
        15,
        34,
        21,
        32,
        21,
        29,
        19,
        28,
        22,
        25,
        22,
        26,
        19,
        21,
        23,
      );
      line(17, 17, 24, 15, h3);
      line(24, 15, 29, 15, h4);
      line(21, 18, 24, 17, h4);
    }
  } else if (cut == "curl" || cut == "puffs") {
    for (let [x, y, r] of [
      [12, 26, 3],
      [11, 22, 4],
      [14, 17, 4],
      [19, 14, 5],
      [25, 14, 5],
      [30, 16, 5],
      [34, 19, 4],
      [27, 18, 5],
      [20, 19, 5],
      [16, 22, 4],
    ]) {
      ellipse(x, y, r + 1, r, h0);
      ellipse(x - 1, y - 1, r - 1, r - 2, h2);
      line(x - 2, y - 2, x, y - 3, h3);
      p(x + 1, y - 3, h3);
    }
    if (back) {
      for (let [x, y] of [
        [13, 28],
        [18, 25],
        [22, 25],
        [28, 25],
        [31, 27],
        [24, 29],
      ])
        ellipse(x, y, 4, 4, h1);
    }
  } else if (cut == "cap") {
    oval(22, 18, 13, 10, A[2]);
    ellipse(21, 17, 11, 8, A[3]);
    for (let i = 0; i < 6; i++) line(12 + i * 4, 19, 16 + i * 2, 10, A[2]);
    shape(A[0], 9, 21, 31, 16, 36, 18, 36, 23, 32, 22, 11, 28, 9, 26);
    shape(A[3], 10, 22, 31, 17, 35, 19, 35, 21, 31, 21, 11, 27, 10, 26);
    for (let i = 0; i < 8; i++)
      line(
        11 + i * 3,
        22 - Math.floor(i * 0.72),
        11 + i * 3,
        26 - Math.floor(i * 0.72),
        A[2],
      );
    box(15, 21, 5, 4, A[0]);
    box(16, 22, 3, 2, paper);
  } else if (cut == "wrap") {
    oval(22, 18, 12, 7, h2);
    shape(
      h1,
      10,
      20,
      24,
      13,
      33,
      16,
      36,
      23,
      30,
      20,
      20,
      21,
      16,
      26,
      23,
      37,
      31,
      39,
      24,
      42,
      11,
      37,
    );
    line(12, 21, 22, 15, h3);
    line(13, 32, 22, 39, h3);
    line(14, 34, 19, 39, h4);
  } else if (!back) {
    shape(h1, 14, 17, 23, 15, 28, 16, 23, 22, 18, 25, 16, 31);
    line(16, 23, 22, 18, h3);
    line(24, 18, 26, 16, h3);
    if (cut == "pony") {
      line(14, 17, 19, 15, A[3]);
      line(19, 15, 21, 13, A[3]);
      line(18, 16, 21, 14, A[4]);
    }
  }
  if (back) {
    line(19, 29, 23, 31, h1);
    line(24, 32, 29, 30, h1);
    line(27, 24, 30, 21, h3);
    if (cut != "wrap" && cut != "bob") oval(33, 29, 2, 3, S[2]);
  }
  if (!back && cut != "wrap" && cut != "bob") {
    oval(15, 30, 3, 3, S[2]);
    line(14, 29, 16, 29, S[3]);
    p(16, 30, S[0]);
    if (n % 2 == 1) {
      box(15, 32, 2, 2, A[3]);
      p(15, 32, paper);
    }
  }
  if (phones) {
    line(11, 26, 11, 18, ink);
    line(12, 18, 17, 12, ink);
    line(17, 12, 24, 11, ink);
    line(12, 26, 12, 19, A[3]);
    line(13, 18, 17, 13, A[3]);
    line(17, 13, 24, 12, A[4]);
    oval(13, 29, 5, 6, A[1]);
    ellipse(12, 28, 3, 4, A[3]);
    line(10, 27, 12, 25, A[4]);
    box(11, 28, 2, 3, A[2]);
  }
  if (reading) {
    ox = 0;
    oy = off;
    shape(ink, 21, 43, 37, 39, 36, 49, 21, 54);
    shape(0x49506a, 22, 44, 36, 40, 35, 48, 22, 53);
    line(22, 44, 36, 40, 0xbfcada);
    box(29, 45, 2, 2, 0xb6eccd);
    arm(true);
  }
  // One-pixel outer silhouette, including spaces between limbs.
  for (let y = 0; y < H; y++)
    for (let x = 0; x < W; x++) {
      const idx = y * W + x,
        i = 4 * (pose * W + x + (n * H + y) * sheet.width);
      let color = pixels[idx];
      if (
        !color &&
        [idx - 1, idx + 1, idx + W, idx - W].some(
          (k) => pixels[k] && pixels[k] != ink,
        )
      )
        color = ink;
      if (!color) continue;
      sheet.data[i] = color >> 16;
      sheet.data[i + 1] = color >> 8;
      sheet.data[i + 2] = color;
      sheet.data[i + 3] = 255;
    }
}
people.forEach((_, n) => {
  for (let f = 0; f < N; f++) draw(n, f);
});
fs.writeFileSync(
  path.join(__dirname, "../assets/studio.png"),
  PNG.sync.write(sheet),
);
if (process.argv[2]) {
  let zoom = 3,
    preview = new PNG({ width: 8 * W * zoom, height: 2 * H * zoom });
  for (let n = 0; n < people.length; n++)
    for (let y = 0; y < H * zoom; y++)
      for (let x = 0; x < W * zoom; x++) {
        let i =
          4 *
          (sheet.width * (H * n + Math.floor(y / zoom)) +
            Math.floor(x / zoom) +
            W * (Number(process.argv[3]) || 0));
        let k =
          4 *
          ((n % 8) * W * zoom +
            x +
            (Math.floor(n / 8) * H * zoom + y) * preview.width);
        preview.data.writeUInt32BE(
          sheet.data[i + 3] ? sheet.data.readUInt32BE(i) : 0xf4e6d2ff,
          k,
        );
      }
  fs.writeFileSync(process.argv[2], PNG.sync.write(preview));
}
