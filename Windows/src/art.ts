const load = (files: Record<string, string>) =>
  Object.fromEntries(
    Object.entries(files).map(([path, url]) => [path.split("/").at(-1)!.replace(".png", ""), url]),
  );

/** Shared art, with files in Windows/assets taking precedence. */
export const art: Record<string, string> = {
  ...load(import.meta.glob("../../assets/*.png", { eager: true, query: "?url", import: "default" })),
  ...load(import.meta.glob("../assets/*.png", { eager: true, query: "?url", import: "default" })),
};

/** Detailed art that several pieces of furniture on the map share. Without a file here, the original is used. */
const DETAILED: [RegExp, string][] = [
  [/^desk[04]$/, "desk-lamp"], [/^desk2$/, "desk-single"], [/^desk\d$/, "desk-double"],
  [/^library1$/, "shelves-plant"], [/^library\d$/, "shelves"], [/^rack\d$/, "rack"],
  [/^sofa\d+$/, "sofa"], [/^plant\d$/, "plant"], [/^seat\d$/, "chair"],
];
export const furnitureArt = (name: string) => DETAILED.find(([names]) => names.test(name))![1];
/** Detailed furniture: pixels per scene unit, and the empty space above the original's top edge in scene units. */
export const DETAIL = { density: 8, headroom: 12 };

/** What shines at night on each desk: position from the item's top left corner and radius, in scene units. */
const SCREEN = 0x4f9dff, BULB = 0xffb14a;
export const LIGHTS: Record<string, { x: number; y: number; radius: number; color: number }[]> = {
  "desk-lamp": [{ x: 33, y: 5.5, radius: 20, color: SCREEN }, { x: 20, y: 7, radius: 20, color: BULB }],
  "desk-single": [{ x: 32, y: 5.5, radius: 20, color: SCREEN }],
  "desk-double": [{ x: 27, y: 5, radius: 20, color: SCREEN }, { x: 42, y: 14, radius: 18, color: SCREEN }],
};

/** Sides of one square character frame, in scene units. */
export const FRAME = 32;
/** Height of a speech bubble in scene units, and the number of bubbles on the sheet. */
export const BUBBLE = { height: 17, count: 9 };
export const sheet = (seat: number) => `agent${seat % 12}`;
