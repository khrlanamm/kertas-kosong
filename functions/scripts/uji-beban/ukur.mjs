// Pengukuran uji beban: latensi per jenis panggilan, kode galat, dan jeda event loop generator.
import { monitorEventLoopDelay, performance } from "node:perf_hooks";

/** Kode galat Firebase tanpa awalan (`functions/aborted` menjadi `aborted`). Galat tanpa kode menjadi `lain`. */
export function kodeGalat(e) {
  const kode = String(e?.code ?? "lain");
  return kode.replace(/^(functions|firestore|auth)\//, "");
}

/** Persentil metode nearest-rank dari larik yang SUDAH terurut naik. Null bila kosong. */
export function persentil(urut, p) {
  if (urut.length === 0) return null;
  const i = Math.ceil((p / 100) * urut.length) - 1;
  return urut[Math.min(urut.length - 1, Math.max(0, i))];
}

const bulat = (v) => (v === null ? null : Math.round(v));

/** Ringkasan satu kumpulan latensi (ms). */
export function ringkasLatensi(nilai) {
  const urut = [...nilai].sort((a, b) => a - b);
  return {
    p50: bulat(persentil(urut, 50)),
    p95: bulat(persentil(urut, 95)),
    p99: bulat(persentil(urut, 99)),
    maks: bulat(urut.at(-1) ?? null),
  };
}

/**
 * Pencatat semua permintaan. Tiap catatan: `{nama, label, ms, kode, pada}`; `kode` null berarti berhasil.
 * `label` memisahkan fase dalam satu skenario (misalnya `mulai-s1` dan `mulai-s2`).
 */
export class Pencatat {
  constructor() {
    this.catatan = [];
  }

  /** Jalankan `fn`, catat lamanya dan hasilnya (plus `meta`), lalu teruskan hasil atau galatnya. */
  async ukur(nama, label, fn, meta = {}) {
    const t0 = performance.now();
    try {
      const hasil = await fn();
      this.catatan.push({ ...meta, nama, label, ms: performance.now() - t0, kode: null, pada: Date.now() });
      return hasil;
    } catch (e) {
      this.catatan.push({ ...meta, nama, label, ms: performance.now() - t0, kode: kodeGalat(e), pada: Date.now() });
      throw e;
    }
  }

  /** Ringkasan per `nama:label`: jumlah, berhasil, galat per kode, dan latensi semua percobaan. */
  ringkas(saring = () => true) {
    const kelompok = new Map();
    for (const c of this.catatan.filter(saring)) {
      const kunci = c.label ? `${c.nama}:${c.label}` : c.nama;
      if (!kelompok.has(kunci)) kelompok.set(kunci, []);
      kelompok.get(kunci).push(c);
    }
    const hasil = {};
    for (const [kunci, daftar] of kelompok) {
      const galat = {};
      for (const c of daftar) if (c.kode !== null) galat[c.kode] = (galat[c.kode] ?? 0) + 1;
      hasil[kunci] = {
        jumlah: daftar.length,
        berhasil: daftar.filter((c) => c.kode === null).length,
        galat,
        latensi: ringkasLatensi(daftar.map((c) => c.ms)),
      };
    }
    return hasil;
  }

  /** Latensi semua percobaan satu `nama` (semua label), untuk kriteria p95. */
  latensi(nama, saring = () => true) {
    return ringkasLatensi(this.catatan.filter((c) => c.nama === nama && saring(c)).map((c) => c.ms));
  }

  /** Jumlah percobaan `nama` dengan kode galat tertentu. */
  hitungKode(nama, kode, saring = () => true) {
    return this.catatan.filter((c) => c.nama === nama && c.kode === kode && saring(c)).length;
  }
}

/** Pantau jeda event loop proses ini. Jeda besar berarti generator sendiri yang lambat, bukan server. */
export function pantauEventLoop() {
  const h = monitorEventLoopDelay({ resolution: 10 });
  h.enable();
  return {
    selesai() {
      h.disable();
      return { p50: Math.round(h.percentile(50) / 1e6), p99: Math.round(h.percentile(99) / 1e6), maks: Math.round(h.max / 1e6) };
    },
  };
}
