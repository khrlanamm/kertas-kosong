// @ts-check
import { defineConfig } from "astro/config";
import sitemap from "@astrojs/sitemap";
import tailwindcss from "@tailwindcss/vite";

// Alamat publik website. Bisa diganti lewat env SITE_URL (mis. untuk pratinjau),
// misalnya: SITE_URL=https://kertas-kosong.web.app npm run build
const site = process.env.SITE_URL ?? "https://kertaskosong.id";

export default defineConfig({
  site,
  // Halaman dibuat sebagai `tentang.html`, lalu Firebase Hosting (cleanUrls)
  // menyajikannya di `/tentang` tanpa garis miring di akhir.
  trailingSlash: "never",
  build: { format: "file" },
  integrations: [sitemap()],
  vite: { plugins: [tailwindcss()] },
});
