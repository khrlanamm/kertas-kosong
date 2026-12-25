// Tes situs: redirect /cbt di firebase.json, tautan pendaftaran portal di site.ts, tombol daftar di PilihPeran,
// dan meta pratinjau tautan di index.html portal. Tanpa emulator dan tanpa build web.
//
// Semua berkas dibaca sebagai teks. TypeScript dan Astro tidak diimpor, jadi tes ini tetap cepat dan tidak ikut
// rusak oleh perubahan di luar hal yang dijaganya.
import assert from "node:assert/strict";
import { readdirSync, readFileSync, statSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { describe, test } from "node:test";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const akar = resolve(here, "../../..");
const baca = (...jalur) => readFileSync(join(akar, ...jalur), "utf8");

const teksSite = baca("apps/web/src/config/site.ts");
const firebase = JSON.parse(baca("firebase.json"));

/** Tiga tautan pendaftaran portal: nama properti di `site.links` dan jalur tujuannya di portal. */
const TAUTAN_DAFTAR = [
  { nama: "pendaftaranPeserta", jalur: "/program/bimbel-ayo-kuliah-2027/daftar/peserta" },
  { nama: "pendaftaranTentor", jalur: "/program/bimbel-ayo-kuliah-2027/daftar/tentor" },
  { nama: "pendaftaranFasilitator", jalur: "/program/bimbel-ayo-kuliah-2027/daftar/fasilitator" },
];

/** Tautan portal di site.ts, yaitu `const portal = "https://..."` atau `portal: "https://..."` di dalam `links`. */
function tautanPortal() {
  const cocok =
    teksSite.match(/\bconst\s+portal\b[^=\n]*=\s*"([^"]*)"/) ?? teksSite.match(/^\s*portal\s*:\s*"([^"]*)"/m);
  assert.ok(cocok, "site.ts tidak memuat tautan portal (const portal = \"https://...\")");
  assert.match(cocok[1], /^https:\/\/[^/\s]+$/, "tautan portal harus alamat https tanpa garis miring di akhir");
  return cocok[1];
}

/**
 * Nilai satu properti tautan di site.ts, dengan `${portal}` diganti alamat portal.
 * Properti ditulis satu baris, mis. `pendaftaranPeserta: portal && `${portal}/daftar/peserta`,`.
 */
function nilaiTautan(nama, portal) {
  const baris = teksSite.match(new RegExp(`^\\s*${nama}\\s*:\\s*(.+?),?\\s*$`, "m"));
  assert.ok(baris, `site.ts tidak memuat properti ${nama}`);
  const literal = baris[1].match(/`[^`]*`|"[^"]*"|'[^']*'/);
  assert.ok(literal, `${nama} di site.ts harus berisi teks tautan: ${baris[1]}`);
  return literal[0].slice(1, -1).replaceAll("${portal}", portal);
}

function berkasRekursif(folder, filter) {
  const hasil = [];
  for (const nama of readdirSync(folder)) {
    const jalur = join(folder, nama);
    const st = statSync(jalur);
    if (st.isDirectory()) {
      if (nama === "node_modules" || nama === "assets" || nama.startsWith(".")) continue;
      hasil.push(...berkasRekursif(jalur, filter));
    } else if (filter(jalur)) hasil.push(jalur);
  }
  return hasil;
}

describe("firebase.json: redirect /cbt di situs website", () => {
  const situs = firebase.hosting.find((h) => h.site === "kertas-kosong");
  const situsPortal = firebase.hosting.find((h) => h.site === "kertas-kosong-portal");

  test("situs website dan situs portal ada", () => {
    assert.ok(situs, "hosting situs kertas-kosong tidak ditemukan");
    assert.ok(situsPortal, "hosting situs kertas-kosong-portal tidak ditemukan");
  });

  for (const sumber of ["/cbt", "/cbt/**"]) {
    test(`${sumber} dialihkan 302 ke tautan portal di site.ts`, () => {
      const aturan = (situs.redirects ?? []).filter((r) => r.source === sumber);
      assert.equal(aturan.length, 1, `harus tepat satu redirect untuk ${sumber}`);
      assert.equal(aturan[0].type, 302, `${sumber} harus 302, bukan redirect permanen`);
      assert.equal(aturan[0].destination, tautanPortal(), `tujuan ${sumber} harus sama persis dengan tautan portal`);
    });
  }

  test("redirect lama tetap ada", () => {
    for (const [sumber, tujuan] of [
      ["/portal-bimbel", "/bimbel"],
      ["/tryout", "/bimbel"],
    ]) {
      const aturan = situs.redirects.find((r) => r.source === sumber);
      assert.ok(aturan, `redirect ${sumber} hilang`);
      assert.equal(aturan.destination, tujuan);
      assert.equal(aturan.type, 301);
    }
  });

  test("situs portal tidak mengalihkan /cbt (menghindari redirect berputar)", () => {
    const berputar = (situsPortal.redirects ?? []).filter((r) => r.source.startsWith("/cbt"));
    assert.deepEqual(berputar, []);
  });

  test("header situs website tidak berubah", () => {
    const umum = situs.headers.find((h) => h.source === "**");
    assert.ok(umum, "header ** hilang");
    const kunci = umum.headers.map((h) => h.key).sort();
    assert.deepEqual(kunci, ["Referrer-Policy", "X-Content-Type-Options", "X-Frame-Options"]);
    assert.ok(situs.headers.some((h) => h.source === "/_astro/**"), "header /_astro/** hilang");
  });
});

describe("site.ts: tautan pendaftaran portal", () => {
  for (const { nama, jalur } of TAUTAN_DAFTAR) {
    test(`${nama} menuju {portal}${jalur}`, () => {
      const portal = tautanPortal();
      const tautan = nilaiTautan(nama, portal);
      assert.equal(tautan, `${portal}${jalur}`);
      assert.ok(tautan.endsWith(jalur), `${nama} harus berakhiran ${jalur}`);
    });
  }

  test("tautan pendaftaran ikut kosong bila portal dikosongkan (tombol tersembunyi)", () => {
    for (const { nama } of TAUTAN_DAFTAR) {
      const baris = teksSite.match(new RegExp(`^\\s*${nama}\\s*:\\s*(.+?),?\\s*$`, "m"))[1];
      assert.match(baris, /^portal\s*&&/, `${nama} harus berbentuk \`portal && ...\` supaya kosong bila portal kosong`);
    }
  });

  test("tautan formulir lama sudah tidak dipakai di website", () => {
    const berkas = berkasRekursif(join(akar, "apps/web/src"), (j) => /\.(astro|ts|md|mdx)$/.test(j));
    for (const j of berkas) {
      assert.doesNotMatch(readFileSync(j, "utf8"), /pendaftaranBimbel|pendaftaranRelawan/, `${j} masih memakai tautan formulir lama`);
    }
  });
});

describe("tombol daftar di halaman website", () => {
  const halaman = {
    "PilihPeran.astro": baca("apps/web/src/components/PilihPeran.astro"),
    "bimbel.astro": baca("apps/web/src/pages/bimbel.astro"),
  };

  for (const { nama } of TAUTAN_DAFTAR) {
    test(`PilihPeran.astro merujuk ${nama} dan menampilkannya hanya bila terisi`, () => {
      const teks = halaman["PilihPeran.astro"];
      assert.match(teks, new RegExp(`href=\\{site\\.links\\.${nama}\\}`), `tombol ${nama} tidak ada`);
      assert.match(teks, new RegExp(`site\\.links\\.${nama}\\s*(&&|\\?)`), `${nama} harus dijaga kondisi (kosong = tersembunyi)`);
    });
  }

  test("bimbel.astro memakai pendaftaranPeserta dengan penjaga kosong", () => {
    const teks = halaman["bimbel.astro"];
    assert.match(teks, /href=\{site\.links\.pendaftaranPeserta\}/);
    assert.match(teks, /site\.links\.pendaftaranPeserta\s*\?/);
  });

  test("fasilitator adalah objek data dengan tugas dan syarat", () => {
    const teks = baca("apps/web/src/data/terlibat.ts");
    const blok = teks.match(/export const fasilitator = \{([\s\S]*?)\n\};/);
    assert.ok(blok, "fasilitator di terlibat.ts harus objek data");
    for (const kunci of ["ajakan", "tugas", "syarat", "didapat"]) {
      assert.match(blok[1], new RegExp(`\\b${kunci}\\s*:`), `fasilitator tanpa ${kunci}`);
    }
    assert.match(halaman["PilihPeran.astro"], /fasilitator\.tugas/);
    assert.match(halaman["PilihPeran.astro"], /fasilitator\.syarat/);
  });
});

describe("apps/portal/web/index.html: pratinjau tautan", () => {
  const html = baca("apps/portal/web/index.html");

  /** Semua tag <meta> sebagai peta atribut, tanpa peduli urutan atribut. */
  const semuaMeta = [...html.matchAll(/<meta\s+([^>]*?)\/?>/gi)].map(([, atribut]) =>
    Object.fromEntries([...atribut.matchAll(/([\w:-]+)\s*=\s*"([^"]*)"/g)].map(([, k, v]) => [k, v])),
  );
  const isi = (kunci, nama) => semuaMeta.find((m) => m[kunci] === nama)?.content;

  for (const nama of ["og:title", "og:description", "og:type", "og:url"]) {
    test(`${nama} terisi`, () => {
      assert.ok(isi("property", nama), `meta ${nama} kosong atau tidak ada`);
    });
  }

  test("og:url menunjuk alamat portal", () => {
    assert.equal(isi("property", "og:url"), `${tautanPortal()}/`);
  });

  for (const nama of ["twitter:card", "twitter:title", "twitter:description"]) {
    test(`${nama} terisi`, () => {
      assert.ok(isi("name", nama), `meta ${nama} kosong atau tidak ada`);
    });
  }

  test("meta lama tidak berubah", () => {
    assert.match(isi("name", "description"), /^Portal Bimbel Ayo Kuliah Komunitas Kertas Kosong/);
    assert.match(html, /<title>Portal Bimbel Ayo Kuliah<\/title>/);
  });
});

describe("apps/portal/web/index.html: tanpa JavaScript", () => {
  const html = baca("apps/portal/web/index.html");
  const [kepala, badan] = html.split("<body>");
  const tanpaSkrip = (bagian) => [...bagian.matchAll(/<noscript>([\s\S]*?)<\/noscript>/g)].map(([, isi]) => isi).join("");

  test("layar muat disembunyikan supaya penjelasannya terbaca", () => {
    assert.match(tanpaSkrip(kepala), /<style>\s*#layar-muat \{ display: none; \}\s*<\/style>/);
    assert.match(tanpaSkrip(badan), /memerlukan JavaScript[\s\S]*href="https:\/\/kertaskosong\.id\/bimbel"/);
  });
});

describe("apps/portal/tool/build-produksi.sh: versi yang terpasang", () => {
  const skrip = baca("apps/portal/tool/build-produksi.sh");

  test("versi.json berisi versi yang sama dengan VERSI_PORTAL dan ditulis sesudah build", () => {
    const build = skrip.search(/^flutter build web .*--dart-define=VERSI_PORTAL="\$versi"$/m);
    const tulis = skrip.search(/^printf '\{"versi":"%s"\}\\n' "\$versi" > build\/web\/versi\.json$/m);
    const periksa = skrip.search(/^test -s build\/web\/versi\.json$/m);
    assert.ok(build > 0 && build < tulis && tulis < periksa, "urutan: flutter build, tulis versi.json, lalu periksa isinya");
  });

  test("versi.json tidak pernah diambil dari simpanan browser", () => {
    const portal = firebase.hosting.find((h) => h.site === "kertas-kosong-portal");
    const umum = portal.headers.find((h) => h.source === "**");
    assert.equal(umum.headers.find((h) => h.key === "Cache-Control")?.value, "no-cache");
  });
});
