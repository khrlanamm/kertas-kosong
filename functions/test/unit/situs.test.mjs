// Tes situs: redirect dan header di firebase.json, tautan pendaftaran portal di site.ts, tombol daftar di halaman,
// dan meta pratinjau tautan di index.html portal. Tanpa emulator dan tanpa build web.
// Perhitungan tanggal (status daftar dan kegiatan) diuji di situs-waktu.test.mjs.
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
    assert.deepEqual(kunci, [
      "Cache-Control",
      "Content-Security-Policy",
      "Permissions-Policy",
      "Referrer-Policy",
      "X-Content-Type-Options",
      "X-Frame-Options",
    ]);
  });

  test("halaman selalu dicek ulang, berkas ber-hash disimpan setahun", () => {
    const nilai = (sumber) =>
      situs.headers.find((h) => h.source === sumber)?.headers.find((h) => h.key === "Cache-Control")?.value;
    assert.equal(nilai("**"), "no-cache");
    assert.match(nilai("/_astro/**"), /max-age=31536000.*immutable/);
    // Aturan yang ditulis belakangan menang, jadi /_astro/** harus paling akhir.
    assert.equal(situs.headers.at(-1).source, "/_astro/**");
  });
});

describe("firebase.json: alamat pendek yang dicetak di poster dan QR", () => {
  const situs = firebase.hosting.find((h) => h.site === "kertas-kosong");
  const tujuan = (sumber) => {
    const aturan = situs.redirects.filter((r) => r.source === sumber);
    assert.equal(aturan.length, 1, `harus tepat satu redirect untuk ${sumber}`);
    assert.equal(aturan[0].type, 302, `${sumber} harus 302 supaya tujuannya bisa diganti`);
    return aturan[0].destination;
  };

  for (const { nama, jalur } of TAUTAN_DAFTAR) {
    const pendek = `/daftar/${jalur.split("/").at(-1)}`;
    test(`${pendek} menuju formulir yang sama dengan ${nama}`, () => {
      assert.equal(tujuan(pendek), nilaiTautan(nama, tautanPortal()));
    });
  }

  test("/daftar/seminar menuju halaman info yang tombol daftarnya langsung ke portal", () => {
    const halaman = tujuan("/daftar/seminar");
    const id = halaman.match(/^\/kegiatan\/([a-z0-9-]+)$/)?.[1];
    assert.ok(id, `tujuan /daftar/seminar harus halaman kegiatan, sekarang ${halaman}`);
    assert.match(baca(`apps/web/src/content/kegiatan/${id}.md`), /^daftarSebagai: seminar$/m);
    // Kalau tombolnya memakai alamat pendek, pengunjung kembali ke halaman yang sama.
    const data = baca("apps/web/src/data/pendaftaran.ts");
    const href = [...data.matchAll(/^\s*href: (.+),$/gm)].map(([, nilai]) => nilai);
    assert.deepEqual(href, [
      "site.links.pendaftaranSeminar",
      "site.links.pendaftaranPeserta",
      "site.links.pendaftaranTentor",
      "site.links.pendaftaranFasilitator",
    ]);
    assert.match(nilaiTautan("pendaftaranSeminar", tautanPortal()), /^https:\/\/portal\..+\/program\/seminar-/);
  });

  test("alamat program di portal memakai alamat tetap yang dikenal portal", () => {
    const dart = baca("apps/portal/lib/rute_bimbel/alamat_program.dart");
    const dikenal = [...dart.slice(dart.indexOf("alamatProgram = {"), dart.indexOf("};")).matchAll(/^\s*'([a-z0-9-]+)': '/gm)].map((m) => m[1]);
    assert.ok(dikenal.length >= 2, "alamatProgram tidak terbaca");
    const awalan = `${tautanPortal()}/program/`;
    const dipakai = situs.redirects.filter((r) => r.destination.startsWith(awalan)).map((r) => [r.source, r.destination.slice(awalan.length).split("/")[0]]);
    assert.ok(dipakai.length >= 5, `hanya ${dipakai.length} redirect ke program`);
    for (const [sumber, alamat] of dipakai) assert.ok(dikenal.includes(alamat), `${sumber}: portal tidak mengenal /program/${alamat}`);
  });

  test("halaman yang ada tidak tertimpa redirect", () => {
    const sumber = new Set(situs.redirects.map((r) => r.source));
    for (const jalur of ["/", "/daftar", "/bimbel", "/ayo-terlibat", "/panduan-relawan", "/kegiatan", "/privasi", "/twibbon/ayo-kuliah-2027"]) {
      assert.ok(!sumber.has(jalur), `${jalur} dialihkan, padahal halamannya ada`);
    }
  });

  test("tujuan redirect di dalam website punya halaman", () => {
    for (const { source, destination } of situs.redirects) {
      if (!destination.startsWith("/")) continue;
      const jalur = destination.split("#")[0].slice(1);
      const kegiatan = jalur.match(/^kegiatan\/(.+)$/)?.[1];
      const twibbon = jalur.match(/^twibbon\/(.+)$/)?.[1];
      if (kegiatan) assert.doesNotThrow(() => baca(`apps/web/src/content/kegiatan/${kegiatan}.md`), `${source} menuju kegiatan yang tidak ada`);
      else if (twibbon) assert.match(baca("apps/web/src/data/twibbon.ts"), new RegExp(`slug: "${twibbon}"`), `${source} menuju twibbon yang tidak ada`);
      else assert.doesNotThrow(() => baca(`apps/web/src/pages/${jalur}.astro`), `${source} menuju halaman yang tidak ada`);
    }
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

  for (const peran of ["peserta", "tentor", "fasilitator"]) {
    test(`PilihPeran.astro memakai TombolDaftar untuk ${peran}`, () => {
      assert.match(halaman["PilihPeran.astro"], new RegExp(`<TombolDaftar peran="${peran}"`), `tombol ${peran} tidak ada`);
    });
  }

  test("TombolDaftar.astro hanya menampilkan tombol bila tautannya terisi", () => {
    const teks = baca("apps/web/src/components/TombolDaftar.astro");
    assert.match(teks, /\{\s*p\.href \? \(/, "tombol harus dijaga kondisi (kosong = tersembunyi)");
    assert.match(teks, /: p\.href\}/, "tombol harus memakai tautan dari data/pendaftaran.ts");
  });

  test("bimbel.astro memakai tombol daftar peserta dengan penjaga kosong", () => {
    const teks = halaman["bimbel.astro"];
    assert.match(teks, /<TombolDaftar peran="peserta"/);
    assert.match(teks, /site\.links\.pendaftaranPeserta\s*\?/);
  });

  test("tidak ada tombol daftar yang menulis alamat portal sendiri", () => {
    const berkas = berkasRekursif(join(akar, "apps/web/src"), (j) => /\.(astro|md)$/.test(j));
    for (const j of berkas) {
      assert.doesNotMatch(readFileSync(j, "utf8"), /href=\{site\.links\.pendaftaran|\/daftar\/(peserta|tentor|fasilitator)/, `${j} harus memakai TombolDaftar supaya tombolnya ikut tanggal`);
    }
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

  test("nama portal sama di website, tab browser, pratinjau tautan, dan ikon layar utama", () => {
    const nama = teksSite.match(/^\s*portalNama\s*:\s*"([^"]+)"/m)?.[1];
    assert.ok(nama, "portalNama tidak ditemukan di site.ts");
    assert.match(html, new RegExp(`<title>${nama}</title>`));
    assert.equal(isi("property", "og:title"), nama);
    assert.equal(isi("name", "twitter:title"), nama);
    assert.ok(isi("name", "description").startsWith(`${nama} Komunitas Kertas Kosong`), "deskripsi harus diawali nama portal dan komunitas");
    assert.equal(JSON.parse(baca("apps/portal/web/manifest.json")).name, nama);
    assert.match(baca("apps/portal/lib/konfigurasi.dart"), new RegExp(`namaPortal = '${nama}'`));
  });

  test("nama lama portal tidak dipakai lagi di kode portal dan website", () => {
    const lama = ["apps/portal/lib", "apps/portal/web", "apps/web/src"].flatMap((folder) =>
      readdirSync(join(akar, folder), { recursive: true })
        .map((nama) => `${folder}/${nama}`)
        .filter((nama) => /\.(dart|html|js|json|astro|ts|md)$/.test(nama) && /Portal Bimbel/.test(baca(nama))),
    );
    assert.deepEqual(lama, [], "pakai Konfigurasi.namaPortal di portal, atau site.portalNama di website");
  });

  test("sitemap portal hanya memuat alamat dengan canonical sendiri", () => {
    // Semua alamat portal memakai index.html yang sama, dengan canonical ke halaman utama.
    const alamat = [...baca("apps/portal/web/sitemap.xml").matchAll(/<loc>([^<]+)<\/loc>/g)].map(([, a]) => a);
    assert.deepEqual(alamat, [`${tautanPortal()}/`]);
  });
});

describe("apps/portal/web/index.html: tanpa JavaScript", () => {
  const html = baca("apps/portal/web/index.html");
  const [kepala, badan] = html.split("<body>");
  const tanpaSkrip = (bagian) => [...bagian.matchAll(/<noscript>([\s\S]*?)<\/noscript>/g)].map(([, isi]) => isi).join("");

  test("layar muat disembunyikan supaya penjelasannya terbaca", () => {
    assert.match(tanpaSkrip(kepala), /<style>\s*#layar-muat \{ display: none; \}\s*<\/style>/);
    assert.match(tanpaSkrip(badan), /memerlukan JavaScript[\s\S]*href="https:\/\/kertaskosong\.id\/daftar"/);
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
