// Tes layar muat portal: apps/portal/web/muat.js dijalankan di node:vm dengan elemen yang dibaca dari index.html yang
// sebenarnya, jendela tiruan, dan jam yang digerakkan tes. Tanpa browser dan tanpa build web.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { describe, test } from "node:test";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

const here = dirname(fileURLToPath(import.meta.url));
const baca = (nama) => readFileSync(resolve(here, "../../../apps/portal/web", nama), "utf8");
const skrip = baca("muat.js");
const html = baca("index.html");

/** Jendela tiruan dengan layar muat dari index.html. `maju(ms)` menggerakkan jam, `kirim` mengirim event ke `window`. */
function buka() {
  const pendengar = () => {
    const daftar = [];
    return {
      addEventListener: (jenis, fungsi) => daftar.push([jenis, fungsi]),
      removeEventListener: (jenis, fungsi) => {
        const i = daftar.findIndex(([j, f]) => j === jenis && f === fungsi);
        if (i >= 0) daftar.splice(i, 1);
      },
      kirim: (jenis, isi = {}) => {
        for (const [, fungsi] of daftar.filter(([j]) => j === jenis)) fungsi(isi);
      },
    };
  };

  const elemen = new Map();
  for (const [, atribut, isi] of html.matchAll(/<\w+\s([^>]*\bid="[^"]+"[^>]*)>([^<]*)/g)) {
    const id = atribut.match(/\bid="([^"]+)"/)[1];
    elemen.set(id, {
      ...pendengar(),
      hidden: /\shidden\b/.test(atribut),
      textContent: isi.trim(),
      style: {},
      classList: { add() {} },
      dihapus: false,
      setAttribute() {},
      focus() {},
      remove() {
        this.dihapus = true;
      },
    });
  }

  let kini = 0;
  let nomor = 0;
  const pewaktu = new Map();
  const pasang = (fungsi, ms, ulang) => {
    pewaktu.set(++nomor, { fungsi, pada: kini + ms, ulang: ulang ? ms : 0 });
    return nomor;
  };
  const jendela = { ...pendengar(), matchMedia: () => ({ matches: false }) };
  let muatUlang = 0;
  const dunia = {
    window: jendela,
    document: { getElementById: (id) => elemen.get(id) ?? null },
    location: { href: "https://portal.contoh/", origin: "https://portal.contoh", reload: () => muatUlang++ },
    setTimeout: (fungsi, ms) => pasang(fungsi, ms),
    setInterval: (fungsi, ms) => pasang(fungsi, ms, true),
    clearTimeout: (id) => pewaktu.delete(id),
    clearInterval: (id) => pewaktu.delete(id),
    ErrorEvent: class {},
    HTMLScriptElement: class {},
    URL,
  };
  vm.runInNewContext(skrip, dunia);

  return {
    el: (id) => {
      assert.ok(elemen.has(id), `index.html tidak punya #${id}`);
      return elemen.get(id);
    },
    kirim: jendela.kirim,
    tahap: (n) => jendela.kirim("muat-tahap", { detail: n }),
    maju(ms) {
      const akhir = kini + ms;
      for (;;) {
        const [id, p] = [...pewaktu].filter(([, x]) => x.pada <= akhir).sort(([, a], [, b]) => a.pada - b.pada)[0] ?? [];
        if (!p) break;
        kini = p.pada;
        if (p.ulang) p.pada += p.ulang;
        else pewaktu.delete(id);
        p.fungsi();
      }
      kini = akhir;
    },
    get gagal() {
      return !elemen.get("muat-gagal").hidden;
    },
    get muatUlang() {
      return muatUlang;
    },
  };
}

const ditolak = (reason) => ({ reason });
const bernama = (name) => Object.assign(new Error("x"), { name });

describe("layar muat: unduhan yang gagal tanpa event galat", () => {
  // Pemuat Firebase dan CanvasKit membuang penolakannya, jadi yang tersisa hanya `unhandledrejection`.
  for (const [nama, alasan] of [
    ["impor skrip gagal", new TypeError("Failed to fetch dynamically imported module")],
    ["wasm terpotong", new WebAssembly.CompileError("x")],
    ["wasm tidak cocok", new WebAssembly.LinkError("x")],
    ["unduhan dibatalkan", bernama("AbortError")],
    ["jaringan putus", bernama("NetworkError")],
  ]) {
    test(`${nama}: pesan gagal dan tombol Muat ulang tampil`, () => {
      const layar = buka();
      layar.tahap(2);
      layar.kirim("unhandledrejection", ditolak(alasan));
      assert.equal(layar.gagal, true);
      assert.equal(layar.el("muat-kemajuan").hidden, true);
      layar.el("muat-ulang").kirim("click");
      assert.equal(layar.muatUlang, 1);
    });
  }

  test("penolakan lain, atau yang datang sesudah tampilan pertama, diabaikan", () => {
    const layar = buka();
    for (const alasan of ["teks", undefined, null, new Error("x"), { kode: 1 }]) layar.kirim("unhandledrejection", ditolak(alasan));
    assert.equal(layar.gagal, false);
    layar.kirim("flutter-first-frame");
    layar.kirim("unhandledrejection", ditolak(new TypeError("x")));
    assert.equal(layar.gagal, false);
  });

  test("salah tebak pulih sendiri: portal yang ternyata siap tetap menutup layarnya", () => {
    const layar = buka();
    layar.kirim("unhandledrejection", ditolak(new TypeError("dari ekstensi")));
    assert.equal(layar.gagal, true);
    layar.kirim("flutter-first-frame");
    layar.kirim("portal-siap");
    layar.maju(1000);
    assert.equal(layar.el("layar-muat").dihapus, true);
  });
});

describe("layar muat: pemuatan yang lama", () => {
  test("teks lambat tampil pada detik ke-12, tombol Muat ulang belum", () => {
    const layar = buka();
    assert.equal(layar.el("muat-lambat").hidden, true);
    layar.maju(12_000);
    assert.equal(layar.el("muat-lambat").hidden, false);
    assert.equal(layar.el("muat-buntu").hidden, true);
  });

  for (const [tahap, ms] of [
    [1, 90_000],
    [2, 40_000],
    [3, 40_000],
  ]) {
    test(`langkah ${tahap} yang tidak berganti selama ${ms / 1000} detik memberi tombol Muat ulang tanpa menghentikan pemuatan`, () => {
      const layar = buka();
      layar.maju(5_000);
      for (let n = 2; n <= tahap; n++) layar.tahap(n);
      layar.maju(ms - (tahap === 1 ? 5_000 : 0) - 1);
      assert.equal(layar.el("muat-buntu").hidden, true);
      layar.maju(1);
      assert.equal(layar.el("muat-buntu").hidden, false);
      assert.match(layar.el("muat-buntu-teks").textContent, /Kalau tetap berhenti di sini, tekan Muat ulang\.$/);
      assert.equal(layar.el("muat-buntu-teks").textContent.startsWith("Unduhan pertama bisa lebih dari satu menit"), tahap === 1);
      assert.equal(layar.gagal, false);
      assert.equal(layar.el("muat-kemajuan").hidden, false);
      layar.el("muat-ulang-buntu").kirim("click");
      assert.equal(layar.muatUlang, 1);
    });
  }

  test("langkah berikutnya menyembunyikan tombolnya dan menghitung dari awal; sesudah tampilan pertama tidak muncul lagi", () => {
    const layar = buka();
    layar.maju(90_000);
    layar.tahap(2);
    assert.equal(layar.el("muat-buntu").hidden, true);
    layar.maju(39_999);
    assert.equal(layar.el("muat-buntu").hidden, true);
    layar.maju(1);
    assert.equal(layar.el("muat-buntu").hidden, false);
    layar.kirim("flutter-first-frame");
    assert.equal(layar.el("muat-buntu").hidden, true);
  });

  test("layar yang diam saja tidak pernah dinyatakan gagal karena waktu", () => {
    const layar = buka();
    layar.maju(30 * 60_000);
    assert.equal(layar.gagal, false);
    assert.equal(layar.el("layar-muat").dihapus, false);
  });

  test("teksnya tidak melarang memuat ulang", () => {
    assert.doesNotMatch(html, /tidak perlu memuat ulang/i);
    assert.match(html, /Koneksimu agak lambat\. Tunggu sebentar\./);
  });
});
