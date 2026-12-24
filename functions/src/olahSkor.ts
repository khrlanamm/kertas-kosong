/**
 * Mengolah jawaban satu tryout menjadi skor estimasi skala UTBK beserta bahan pratinjau admin (A-189). Modul murni.
 *
 * Tiap subtes dikalibrasi sendiri dengan IRT (`irt.ts`), lalu kemampuan peserta diskalakan linear ke rata-rata 500 dan
 * simpangan baku 100. Skor karena itu relatif terhadap peserta tryout ini, bukan peserta UTBK nasional.
 *
 * Jawaban seorang peserta pada satu subtes ditulis sebagai pola: satu huruf per soal, sesuai urutan soal.
 */
import { BENAR, SALAH, TIDAK_DISAJIKAN, kalibrasi, type HasilKalibrasi } from "./irt.js";

export const POLA = { benar: "1", salah: "0", kosong: "k", tidakDisajikan: "-" } as const;

/**
 * Batas atasnya longgar: skor UTBK asli bisa melewati 800, sedangkan pada tryout ratusan peserta, benar semua pun biasanya hanya
 * mencapai 740 sampai 790.
 */
export const SKALA = { rata: 500, sd: 100, min: 200, maks: 1000, lebarKotak: 50 } as const;
/** Skor subtes yang tidak dikerjakan atau dikumpulkan kosong. */
export const SKOR_KOSONG = SKALA.min;

/** Peserta minimal untuk skor skala (Rasch) dan untuk model dua parameter. */
export const PESERTA_RASCH = 50;
export const PESERTA_2PL = 100;
/** Soal minimal yang punya jawaban benar dan salah. Di bawah ini kemampuan tidak bisa dibedakan. */
const SOAL_MINIMAL = 5;
/** Simpangan baku prior log a pada 2PL. Sengaja kuat: peserta tryout hanya ratusan. */
const SD_LOG_A_2PL = 0.25;

export type Tingkat = "hijau" | "kuning" | "merah";
/** `mentah`: tanpa skor skala. `luar`: skornya diolah developer di luar portal. */
export type ModelSubtes = "2pl" | "rasch" | "mentah" | "luar";

export interface Peringatan {
  tingkat: "kuning" | "merah";
  kode: string;
  subtesId: string | null;
  soalId: string | null;
  pesan: string;
}

export interface Ringkasan {
  peserta: number;
  rata: number;
  sd: number;
  min: number;
  maks: number;
  /** Jumlah peserta per kotak selebar 50 poin, dari 200 sampai 1000. */
  histogram: number[];
}

export interface SoalOlahan {
  id: string;
  nomor: number;
  benar: number;
  dayaBeda: number | null;
  a: number | null;
  b: number | null;
  disajikan: number;
  tanda: Tingkat;
}

export interface SubtesOlahan {
  id: string;
  model: ModelSubtes;
  peserta: number;
  lembarKosong: number;
  jumlahSoal: number;
  konvergen: boolean;
  rataBenar: number;
  kr20: number | null;
  galat: number | null;
  korelasiMentah: number | null;
  skor: Ringkasan | null;
  soal: SoalOlahan[];
}

export interface HasilPeserta {
  benar: number;
  kosong: number;
  jumlah: number;
  skor: number | null;
}

export interface PesertaMasuk {
  uid: string;
  nama: string;
  sekolah: string;
  /** Pola jawaban per subtes. Subtes yang tidak dimulai tidak ada kuncinya. */
  pola: Record<string, string>;
}

export interface SubtesMasuk {
  id: string;
  /** Id soal sesuai urutan pola. */
  soal: string[];
}

export interface PesertaOlahan {
  uid: string;
  kode: string;
  nama: string;
  sekolah: string;
  benar: number;
  rata: number | null;
  hasil: Record<string, HasilPeserta>;
}

export interface Olahan {
  peserta: number;
  status: Tingkat;
  bisaTerbit: boolean;
  peringatan: Peringatan[];
  gabungan: Ringkasan;
  subtes: SubtesOlahan[];
  skor: PesertaOlahan[];
}

const bulat = (x: number, desimal = 2) => {
  const k = 10 ** desimal;
  return Math.round(x * k) / k;
};
const rataRata = (v: readonly number[]) => (v.length === 0 ? 0 : v.reduce((s, x) => s + x, 0) / v.length);
function simpangan(v: readonly number[]): number {
  if (v.length < 2) return 0;
  const m = rataRata(v);
  return Math.sqrt(v.reduce((s, x) => s + (x - m) ** 2, 0) / (v.length - 1));
}

/** Korelasi Pearson, atau null bila salah satu tidak bervariasi. */
export function korelasi(x: readonly number[], y: readonly number[]): number | null {
  const sx = simpangan(x);
  const sy = simpangan(y);
  if (sx < 1e-12 || sy < 1e-12) return null;
  const mx = rataRata(x);
  const my = rataRata(y);
  return x.reduce((s, v, i) => s + (v - mx) * (y[i] - my), 0) / ((x.length - 1) * sx * sy);
}

export function ringkas(nilai: readonly number[]): Ringkasan {
  const kotak = new Array<number>((SKALA.maks - SKALA.min) / SKALA.lebarKotak).fill(0);
  for (const s of nilai) kotak[Math.max(0, Math.min(kotak.length - 1, Math.floor((s - SKALA.min) / SKALA.lebarKotak)))]++;
  return {
    peserta: nilai.length,
    rata: bulat(rataRata(nilai)),
    sd: bulat(simpangan(nilai)),
    min: nilai.length === 0 ? 0 : bulat(nilai.reduce((a, b) => Math.min(a, b))),
    maks: nilai.length === 0 ? 0 : bulat(nilai.reduce((a, b) => Math.max(a, b))),
    histogram: kotak,
  };
}

/** Hitung huruf dalam pola. */
export function hitungPola(pola: string): { benar: number; kosong: number; jumlah: number } {
  let benar = 0;
  let kosong = 0;
  let jumlah = 0;
  for (const c of pola) {
    if (c === POLA.tidakDisajikan) continue;
    jumlah++;
    if (c === POLA.benar) benar++;
    else if (c === POLA.kosong) kosong++;
  }
  return { benar, kosong, jumlah };
}

const adaJawaban = (pola: string) => pola.includes(POLA.benar) || pola.includes(POLA.salah);

/** KR-20 dari peserta yang mendapat semua soal. Soal yang tidak disajikan ke siapa pun (dianulir) tidak dihitung. */
function kr20(polaAsli: readonly string[]): number | null {
  const dipakai = [...(polaAsli[0] ?? "")].map((_, j) => j).filter((j) => polaAsli.some((p) => p[j] !== POLA.tidakDisajikan));
  const lengkap = polaAsli.map((p) => dipakai.map((j) => p[j]).join("")).filter((p) => !p.includes(POLA.tidakDisajikan));
  const jumlahSoal = dipakai.length;
  if (lengkap.length < 2 || jumlahSoal < 2) return null;
  const varian = simpangan(lengkap.map((p) => hitungPola(p).benar)) ** 2 * ((lengkap.length - 1) / lengkap.length);
  if (varian < 1e-12) return null;
  let pq = 0;
  for (let j = 0; j < jumlahSoal; j++) {
    const p = lengkap.filter((s) => s[j] === POLA.benar).length / lengkap.length;
    pq += p * (1 - p);
  }
  return (jumlahSoal / (jumlahSoal - 1)) * (1 - pq / varian);
}

/** Korelasi jawaban satu soal dengan proporsi benar soal lainnya (item-rest). */
function dayaBeda(pola: readonly string[], j: number): number | null {
  const x: number[] = [];
  const y: number[] = [];
  for (const p of pola) {
    if (p[j] === POLA.tidakDisajikan) continue;
    const { benar, jumlah } = hitungPola(p);
    if (jumlah < 2) continue;
    const ini = p[j] === POLA.benar ? 1 : 0;
    x.push(ini);
    y.push((benar - ini) / (jumlah - 1));
  }
  return x.length < 3 ? null : korelasi(x, y);
}

/** Batas KR-20 kuning mengikuti jumlah soal: subtes pendek yang sehat pun keandalannya lebih rendah. */
const batasKr20 = (jumlahSoal: number) => (jumlahSoal < 18 ? 0.5 : jumlahSoal < 25 ? 0.6 : 0.7);

/**
 * Daya beda negatif menandakan kunci mungkin salah. Merah hanya bila melewati galat acaknya (sekitar 1/√n), lebih ketat pada
 * peserta sedikit. Di simulasi tryout 160 soal yang sehat, merah palsu muncul pada sekitar 7% tryout dengan 50 peserta, 11%
 * dengan 100, dan 6% dengan 150; satu kunci salah menjadi merah pada 34%, 64%, dan 75%. Sisanya tetap diperingatkan kuning.
 */
const PESERTA_DAYA_BEDA = 20;
const curigaKunci = (r: number, n: number): "merah" | "kuning" | null =>
  n < PESERTA_DAYA_BEDA || r >= 0 ? null : r < -(n < 100 ? 1.5 : 1) / Math.sqrt(n) ? "merah" : "kuning";

function periksaSoal(s: SoalOlahan, peserta: number): { tanda: Tingkat; alasan: Omit<Peringatan, "subtesId" | "soalId">[] } {
  const alasan: Omit<Peringatan, "subtesId" | "soalId">[] = [];
  const curiga = s.dayaBeda === null ? null : curigaKunci(s.dayaBeda, s.disajikan);
  if (peserta > 0 && s.disajikan > 0 && s.benar === 0) {
    alasan.push({ tingkat: "merah", kode: "soal-tanpa-benar", pesan: "Tidak ada peserta yang menjawab benar. Periksa kuncinya." });
  } else if (curiga !== null) {
    alasan.push({
      tingkat: curiga,
      kode: "curiga-kunci",
      pesan:
        curiga === "merah"
          ? "Peserta yang nilainya tinggi justru lebih sering salah di soal ini. Periksa kuncinya."
          : "Soal ini tidak membedakan peserta yang nilainya tinggi dan rendah. Sebaiknya periksa kuncinya.",
    });
  }
  if (s.disajikan > 0 && s.disajikan < peserta) {
    alasan.push({
      tingkat: "kuning",
      kode: "soal-tidak-merata",
      pesan: `Soal ini hanya disajikan ke ${s.disajikan} dari ${peserta} peserta, biasanya karena ditambahkan setelah tryout dimulai.`,
    });
  }
  const lemah = s.benar < 0.05 || s.benar > 0.95 || s.dayaBeda === null || s.dayaBeda < 0.1;
  const tanda = alasan.some((x) => x.tingkat === "merah") ? "merah" : alasan.length > 0 || lemah ? "kuning" : "hijau";
  return { tanda, alasan };
}

export interface HasilOlahSubtes {
  ringkasan: SubtesOlahan;
  /** Skor per peserta, urutan sama dengan masukan; null bila subtes tidak diberi skor skala. */
  skor: (number | null)[];
  peringatan: Peringatan[];
}

/**
 * Olah satu subtes.
 *
 * @param pola pola jawaban setiap peserta yang MEMULAI subtes ini
 */
export function olahSubtes(subtes: SubtesMasuk, pola: readonly string[]): HasilOlahSubtes {
  const m = subtes.soal.length;
  if (pola.some((p) => p.length !== m)) throw new RangeError(`Panjang pola subtes ${subtes.id} tidak cocok.`);
  const peringatan: Peringatan[] = [];
  const catat = (p: Omit<Peringatan, "subtesId" | "soalId">, soalId: string | null = null) => peringatan.push({ ...p, subtesId: subtes.id, soalId });

  // Lembar tanpa satu pun jawaban tidak ikut kalibrasi: baris nol menggeser rata-rata dan simpangan baku peserta lain.
  const aktif = pola.map((p, i) => (adaJawaban(p) ? i : -1)).filter((i) => i >= 0);
  const polaAktif = aktif.map((i) => pola[i]);
  const n = aktif.length;

  const soal: SoalOlahan[] = subtes.soal.map((id, j) => {
    const disajikan = polaAktif.filter((p) => p[j] !== POLA.tidakDisajikan).length;
    const benar = polaAktif.filter((p) => p[j] === POLA.benar).length;
    const r = dayaBeda(polaAktif, j);
    return {
      id,
      nomor: j + 1,
      benar: disajikan === 0 ? 0 : bulat(benar / disajikan, 4),
      dayaBeda: r === null ? null : bulat(r, 3),
      a: null,
      b: null,
      disajikan,
      tanda: "hijau",
    };
  });
  // Soal yang dijawab benar semua atau salah semua tidak membedakan siapa pun dan parameternya tak terhingga.
  const terpakai = soal.map((_, j) => j).filter((j) => polaAktif.some((p) => p[j] === POLA.benar) && polaAktif.some((p) => p[j] === POLA.salah || p[j] === POLA.kosong));

  let model: ModelSubtes = n >= PESERTA_2PL ? "2pl" : n >= PESERTA_RASCH ? "rasch" : "mentah";
  if (n < PESERTA_RASCH) {
    catat({
      tingkat: "merah",
      kode: "peserta-kurang",
      pesan: `Baru ${n} peserta yang mengerjakan, kurang dari ${PESERTA_RASCH}. Subtes ini tidak diberi skor skala, hanya jumlah benar.`,
    });
  } else if (terpakai.length < SOAL_MINIMAL) {
    model = "mentah";
    catat({
      tingkat: "merah",
      kode: "soal-kurang",
      pesan: `Kurang dari ${SOAL_MINIMAL} soal yang bisa membedakan peserta. Subtes ini tidak diberi skor skala, hanya jumlah benar.`,
    });
  } else if (model === "rasch") {
    catat({
      tingkat: "kuning",
      kode: "peserta-sedikit",
      pesan: `Peserta ${n} orang, kurang dari ${PESERTA_2PL}. Skor memakai model sederhana: jumlah benar yang sama mendapat skor yang sama.`,
    });
  }

  let hasil: HasilKalibrasi | null = null;
  if (model !== "mentah") {
    const x = new Int8Array(n * terpakai.length);
    polaAktif.forEach((p, i) =>
      terpakai.forEach((j, k) => {
        x[i * terpakai.length + k] = p[j] === POLA.benar ? BENAR : p[j] === POLA.tidakDisajikan ? TIDAK_DISAJIKAN : SALAH;
      }),
    );
    hasil = kalibrasi(x, n, terpakai.length, { model: "rasch" });
    // Daya beda bersama dari Rasch menjadi pusat prior 2PL, supaya soal yang datanya lemah kembali ke rata-rata subtes ini.
    if (model === "2pl") hasil = kalibrasi(x, n, terpakai.length, { model: "2pl", rataLogA: Math.log(hasil.a[0]), sdLogA: SD_LOG_A_2PL });
  }

  const skor: (number | null)[] = pola.map(() => null);
  let konvergen = true;
  let galat: number | null = null;
  let korelasiMentah: number | null = null;
  let skorAktif: number[] = [];
  if (hasil) {
    const sd = simpangan(hasil.theta);
    konvergen = hasil.konvergen && sd > 1e-6;
    if (!konvergen) {
      catat({ tingkat: "merah", kode: "gagal-konvergen", pesan: "Perhitungan tidak mencapai hasil yang stabil. Skor tidak bisa diterbitkan; tahan untuk developer." });
    }
    const m0 = rataRata(hasil.theta);
    const mentah = hasil.theta.map((t) => (sd > 1e-6 ? SKALA.rata + (SKALA.sd * (t - m0)) / sd : SKALA.rata));
    skorAktif = mentah.map((s) => bulat(Math.max(SKALA.min, Math.min(SKALA.maks, s))));
    const dibatasi = mentah.filter((s) => s < SKALA.min || s > SKALA.maks).length / n;
    aktif.forEach((i, k) => (skor[i] = skorAktif[k]));
    pola.forEach((p, i) => {
      if (!adaJawaban(p)) skor[i] = SKOR_KOSONG;
    });
    terpakai.forEach((j, k) => {
      soal[j].a = bulat(hasil.a[k], 3);
      soal[j].b = bulat(hasil.b[k], 3);
    });
    galat = sd > 1e-6 ? bulat((Math.sqrt(rataRata(hasil.galat.map((g) => g * g))) / sd) * SKALA.sd, 1) : null;
    const r = korelasi(
      skorAktif,
      polaAktif.map((p) => {
        const h = hitungPola(p);
        return h.benar / h.jumlah;
      }),
    );
    korelasiMentah = r === null ? null : bulat(r, 4);
    if (r !== null && r < 0.98) {
      catat({
        tingkat: r < 0.95 ? "merah" : "kuning",
        kode: "beda-dari-mentah",
        pesan: "Urutan skor cukup berbeda dari urutan jumlah benar. Periksa soal yang ditandai sebelum menerbitkan.",
      });
    }
    if (dibatasi > 0.01) {
      catat({
        tingkat: dibatasi > 0.05 ? "merah" : "kuning",
        kode: "terkena-batas",
        pesan: `${bulat(dibatasi * 100, 1).toString().replace(".", ",")}% peserta terkena batas skala ${SKALA.min}-${SKALA.maks}.`,
      });
    }
  }

  const keandalan = kr20(polaAktif);
  if (n >= PESERTA_RASCH && keandalan !== null && keandalan < batasKr20(m)) {
    catat({
      tingkat: keandalan < 0.4 ? "merah" : "kuning",
      kode: "keandalan-rendah",
      pesan: "Soal-soal subtes ini kurang konsisten mengukur hal yang sama, jadi skornya kurang bisa diandalkan.",
    });
  }
  for (const s of soal) {
    const { tanda, alasan } = periksaSoal(s, n);
    s.tanda = tanda;
    for (const a of alasan) catat(a, s.id);
  }

  return {
    ringkasan: {
      id: subtes.id,
      model,
      peserta: n,
      lembarKosong: pola.length - n,
      jumlahSoal: m,
      konvergen,
      rataBenar: bulat(rataRata(polaAktif.map((p) => hitungPola(p).benar))),
      kr20: keandalan === null ? null : bulat(keandalan, 3),
      galat,
      korelasiMentah,
      skor: hasil ? ringkas(skorAktif) : null,
      soal,
    },
    skor,
    peringatan,
  };
}

/** Rata-rata semua subtes; subtes yang tidak dimulai bernilai 200. Null bila ada subtes tanpa skor skala. */
export function rataSubtes(subtes: readonly { id: string; model: ModelSubtes }[], hasil: Record<string, { skor: number | null }>): number | null {
  if (subtes.length === 0 || subtes.some((s) => s.model === "mentah")) return null;
  return bulat(rataRata(subtes.map((s) => hasil[s.id]?.skor ?? SKOR_KOSONG)));
}

/** Urutan dan kode peserta: rata-rata menurun, lalu jumlah benar menurun, lalu nama. */
export function urutkanPeserta<T extends { rata: number | null; benar: number; nama: string }>(peserta: readonly T[]): T[] {
  return [...peserta].sort((a, b) => (b.rata ?? -1) - (a.rata ?? -1) || b.benar - a.benar || a.nama.localeCompare(b.nama, "id"));
}

export function statusDari(peringatan: readonly Peringatan[]): Tingkat {
  return peringatan.some((p) => p.tingkat === "merah") ? "merah" : peringatan.length > 0 ? "kuning" : "hijau";
}

/** Peringatan yang tidak berlaku lagi begitu skor subtes diolah di luar portal. */
const KODE_PERHITUNGAN = new Set(["peserta-kurang", "peserta-sedikit", "soal-kurang", "gagal-konvergen", "beda-dari-mentah", "terkena-batas"]);

/**
 * Ganti skor sebagian atau semua subtes dengan hasil olahan developer, lalu susun ulang ringkasan, rata-rata, dan urutannya.
 * Kode peserta tidak berubah, supaya tetap cocok dengan matriks yang sudah diunduh.
 *
 * @param luar per subtes, skor tiap kode peserta yang memulai subtes itu
 */
export function pakaiSkorLuar(olahan: Olahan, luar: Record<string, Record<string, number>>): Olahan {
  if (Object.keys(luar).length === 0) throw new RangeError("Berkas tidak memuat skor subtes apa pun.");
  const idSubtes = new Set(olahan.subtes.map((s) => s.id));
  for (const id of Object.keys(luar)) if (!idSubtes.has(id)) throw new RangeError(`Subtes ${id} tidak ada di tryout ini.`);
  const skor = olahan.skor.map((p) => ({ ...p, hasil: structuredClone(p.hasil) }));
  const subtes = olahan.subtes.map((s): SubtesOlahan => {
    const baru = luar[s.id];
    if (!baru) return s;
    const ikut = skor.filter((p) => p.hasil[s.id]);
    const kode = new Set(ikut.map((p) => p.kode));
    const asing = Object.keys(baru).find((k) => !kode.has(k));
    if (asing) throw new RangeError(`${asing} tidak mengerjakan subtes ${s.id}.`);
    for (const p of ikut) {
      const nilai = baru[p.kode];
      if (!Number.isFinite(nilai) || nilai < SKALA.min || nilai > SKALA.maks) {
        throw new RangeError(`Skor ${p.kode} di subtes ${s.id} harus angka ${SKALA.min}-${SKALA.maks}.`);
      }
      p.hasil[s.id].skor = bulat(nilai);
    }
    const menjawab = ikut.filter((p) => p.hasil[s.id].kosong < p.hasil[s.id].jumlah);
    const nilai = menjawab.map((p) => p.hasil[s.id].skor!);
    const r = korelasi(nilai, menjawab.map((p) => p.hasil[s.id].benar));
    return {
      ...s,
      model: "luar",
      konvergen: true,
      galat: null,
      korelasiMentah: r === null ? null : bulat(r, 4),
      skor: ringkas(nilai),
      soal: s.soal.map((x) => ({ ...x, a: null, b: null })),
    };
  });
  const peringatan = olahan.peringatan.filter((p) => !(p.subtesId !== null && luar[p.subtesId] && KODE_PERHITUNGAN.has(p.kode)));
  const terurut = urutkanPeserta(skor.map((p) => ({ ...p, rata: rataSubtes(subtes, p.hasil) })));
  return {
    ...olahan,
    status: statusDari(peringatan),
    bisaTerbit: subtes.every((s) => s.konvergen),
    peringatan,
    gabungan: ringkas(terurut.map((s) => s.rata).filter((r): r is number => r !== null)),
    subtes,
    skor: terurut,
  };
}

/** Olah seluruh tryout. Peserta yang tidak memulai subtes apa pun tidak ikut. */
export function olahTryout(subtes: readonly SubtesMasuk[], semuaPeserta: readonly PesertaMasuk[]): Olahan {
  const peserta = semuaPeserta.filter((p) => subtes.some((s) => p.pola[s.id] !== undefined));
  const hasil: Record<string, HasilPeserta>[] = peserta.map(() => ({}));
  const ringkasan: SubtesOlahan[] = [];
  const peringatan: Peringatan[] = [];

  for (const s of subtes) {
    const ikut = peserta.map((p, i) => (p.pola[s.id] === undefined ? -1 : i)).filter((i) => i >= 0);
    const olah = olahSubtes(s, ikut.map((i) => peserta[i].pola[s.id]));
    ikut.forEach((i, k) => (hasil[i][s.id] = { ...hitungPola(peserta[i].pola[s.id]), skor: olah.skor[k] }));
    ringkasan.push(olah.ringkasan);
    peringatan.push(...olah.peringatan);
  }

  const skor = urutkanPeserta(
    peserta.map((p, i) => ({
      uid: p.uid,
      nama: p.nama,
      sekolah: p.sekolah,
      benar: Object.values(hasil[i]).reduce((t, h) => t + h.benar, 0),
      rata: rataSubtes(ringkasan, hasil[i]),
      hasil: hasil[i],
    })),
  ).map(({ uid, ...sisa }, i) => ({ uid, kode: `P${String(i + 1).padStart(3, "0")}`, ...sisa }));

  peringatan.sort((a, b) => (a.tingkat === b.tingkat ? 0 : a.tingkat === "merah" ? -1 : 1));
  return {
    peserta: peserta.length,
    status: statusDari(peringatan),
    bisaTerbit: ringkasan.every((r) => r.konvergen),
    peringatan,
    gabungan: ringkas(skor.map((s) => s.rata).filter((r): r is number => r !== null)),
    subtes: ringkasan,
    skor,
  };
}
