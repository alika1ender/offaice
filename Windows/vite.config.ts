import { defineConfig } from "vite";

export default defineConfig({
  // Shared art and the map are read from ../assets.
  server: { port: 5178, strictPort: true, fs: { allow: [".."] } },
  build: { assetsInlineLimit: 0, chunkSizeWarningLimit: 900 },
});
