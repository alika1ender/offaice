const load = (files: Record<string, string>) =>
  Object.fromEntries(
    Object.entries(files).map(([path, url]) => [path.split("/").at(-1)!.replace(".png", ""), url]),
  );

/** Shared art, with files in Windows/assets taking precedence. */
export const art: Record<string, string> = {
  ...load(import.meta.glob("../../assets/*.png", { eager: true, query: "?url", import: "default" })),
  ...load(import.meta.glob("../assets/*.png", { eager: true, query: "?url", import: "default" })),
};

export const FRAME = { width: 24, height: 26 };
export const sheet = (seat: number) => `agent${seat % 12}`;
