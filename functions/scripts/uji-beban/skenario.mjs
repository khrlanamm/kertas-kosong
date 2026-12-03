// Skenario uji beban. Tiap akun berperilaku seperti portal: absen mengulang seperti halaman_absen.dart, tryout
// menyimpan jawaban satu kolom per `update` seperti repo.dart dan mengumpulkan otomatis saat waktu habis seperti
// pengerjaan.dart. Sesudah skenario, keadaan akhir Firestore dibaca lewat Admin SDK dan dibandingkan dengan harapan.
import { randomInt } from "node:crypto";
import { getFirestore } from "firebase-admin/firestore";
import { kodeGalat } from "./ukur.mjs";
import { PERIODE_DETIK } from "./semai.mjs";

const KJ = await import("../../lib/bimbel/kodeJendela.js");

const tidur = (ms) => new Promise((r) => setTimeout(r, Math.max(0, ms)));
const tidurSampai = (t) => tidur(t - Date.now());

/** Kode galat yang diulang portal pada absen lewat token (halaman_absen.dart). */
const ULANG_ABSEN = new Set(["unavailable", "deadline-exceeded", "aborted"]);
/** Jeda ulang absen portal: 1, 2, lalu 3 detik (provider_peserta.dart). */
const JEDA_ULANG_ABSEN = [1000, 2000, 3000];
/** Galat sementara saat memulai subtes; di portal peserta menekan Mulai lagi. */
const ULANG_TRYOUT = new Set(["unavailable", "deadline-exceeded", "aborted", "internal", "resource-exhausted", "unknown"]);
/** Kode yang dihitung sebagai galat sisi server (HTTP 5xx). */
export const GALAT_SERVER = ["internal", "unavailable", "unknown", "data-loss"];

/** Pemeriksaan kebenaran: `{nama, lulus, rincian}`. */
const periksa = (nama, lulus, rincian = "") => ({ nama, lulus: Boolean(lulus), rincian });

/**
 * Selisih jam server dikurangi jam lokal (ms), dari panggilan `waktuServer` dengan waktu tempuh terpendek.
 * Token QR diturunkan dari jam server, sama seperti layar QR fasilitator.
 */
export async function ukurSelisihJam(k, batasMs) {
  let terbaik = null;
  for (let i = 0; i < 5; i++) {
    const t0 = Date.now();
    const r = await k.panggil("waktuServer", {}, batasMs);
    const t1 = Date.now();
    if (terbaik === null || t1 - t0 < terbaik.tempuh) terbaik = { tempuh: t1 - t0, selisih: r.sekarangMs - (t0 + t1) / 2 };
  }
  return Math.round(terbaik.selisih);
}

// ---------------------------------------------------------------------------------------------
// Absen QR
// ---------------------------------------------------------------------------------------------

/**
 * Semua akun memindai QR pertemuan kelasnya (`{kelas}_{mapel}_1`) dalam rentang `[mulaiPada, mulaiPada + sebaranMs]`.
 * Sekitar 3% memakai kode 6 digit (tanpa ulang, seperti portal), 10% memindai dua kali bersamaan, sisanya token.
 */
export async function skenarioAbsen({ ling, klien, programId, rahasia, mapel, mulaiPada, sebaranMs, selisihJam, pencatat, label }) {
  const nKode = Math.max(1, Math.round(klien.length * 0.03));
  const nGanda = Math.max(1, Math.round(klien.length * 0.1));

  // Token dari jam server dikurangi 3 detik: jendela token tidak pernah mendahului jendela server (server menerima w dan w-1).
  const turunan = (pertemuanId) =>
    KJ.turunkanKode(rahasia[pertemuanId], pertemuanId, 1, KJ.nomorJendela(Date.now() + selisihJam - 3000, PERIODE_DETIK));

  async function satuAbsen(k, data, bolehUlang) {
    for (let coba = 0; ; coba++) {
      try {
        const ok = await pencatat.ukur("absen", label, () => k.panggil("absen", data, ling.batasAbsenMs));
        return { ok, pada: Date.now(), coba };
      } catch (e) {
        const kode = kodeGalat(e);
        if (bolehUlang && coba < JEDA_ULANG_ABSEN.length && ULANG_ABSEN.has(kode)) {
          await tidur(JEDA_ULANG_ABSEN[coba]);
          continue;
        }
        return { galat: { kode, alasan: e.details?.alasan ?? null, pesan: String(e.message ?? "") }, pada: Date.now(), coba };
      }
    }
  }

  const hasil = await Promise.all(
    klien.map(async (k, i) => {
      const pertemuanId = `${k.kelas}_${mapel}_1`;
      await tidurSampai(mulaiPada + Math.random() * sebaranMs);
      const kode = turunan(pertemuanId);
      const pakaiKode = i < nKode;
      const ganda = !pakaiKode && i < nKode + nGanda;
      const data = { programId, pertemuanId, ...(pakaiKode ? { kode: kode.kode } : { token: kode.token }) };
      const jawab = await Promise.all(Array.from({ length: ganda ? 2 : 1 }, () => satuAbsen(k, data, !pakaiKode)));
      return { uid: k.uid, pertemuanId, cara: pakaiKode ? "kode" : "token", ganda, jawab };
    }),
  );

  // Keadaan akhir
  const db = getFirestore(ling.appAdmin);
  const ids = [...new Set(hasil.map((h) => h.pertemuanId))];
  const uidSah = new Set(klien.map((k) => k.uid));
  const absenSkenario = (await db.collection(`program/${programId}/absen`).where("pertemuanId", "in", ids).get()).docs.map((d) => d.data());
  const absenProgram = (await db.collection(`program/${programId}/absen`).get()).docs.map((d) => d.data());
  const skor = new Map((await db.collection(`program/${programId}/skor`).get()).docs.map((d) => [d.id, d.data()]));
  let coba = 0;
  for (const id of ids) coba += (await db.collection(`program/${programId}/pertemuan/${id}/coba`).count().get()).data().count;

  const tanpaHasil = hasil.filter((h) => !h.jawab.some((j) => j.ok));
  const berhasilGanda = hasil.filter((h) => h.jawab.filter((j) => j.ok?.status === "berhasil").length !== 1 && h.jawab.some((j) => j.ok));
  const skorSalah = [...uidSah].filter((uid) => {
    const milik = absenProgram.filter((a) => a.uid === uid);
    const s = skor.get(uid);
    return !s || s.hadir !== milik.length || s.poin !== milik.reduce((n, a) => n + a.poinDasar + a.poinBonus, 0);
  });
  const galatAkhir = {};
  for (const h of tanpaHasil) for (const j of h.jawab) if (j.galat) galatAkhir[j.galat.alasan ?? j.galat.kode] = (galatAkhir[j.galat.alasan ?? j.galat.kode] ?? 0) + 1;

  const sukses = hasil.flatMap((h) => h.jawab.filter((j) => j.ok).map((j) => j.pada));
  const pertamaBerhasil = hasil.map((h) => Math.min(...h.jawab.filter((j) => j.ok).map((j) => j.pada))).filter(Number.isFinite);
  const selesaiDalamMs = pertamaBerhasil.length > 0 ? Math.max(...pertamaBerhasil) - mulaiPada : null;

  return {
    label,
    jumlahAkun: klien.length,
    caraKode: nKode,
    pemindaiGanda: nGanda,
    selesaiDalamMs,
    jumlahUlang: hasil.reduce((n, h) => n + h.jawab.reduce((m, j) => m + j.coba, 0), 0),
    status: hasil
      .flatMap((h) => h.jawab)
      .reduce((p, j) => {
        const kunci = j.ok ? j.ok.status : `galat:${j.galat.alasan ?? j.galat.kode}`;
        p[kunci] = (p[kunci] ?? 0) + 1;
        return p;
      }, {}),
    pemeriksaan: [
      periksa(`${label}: semua akun akhirnya tercatat hadir`, tanpaHasil.length === 0, tanpaHasil.length ? `${tanpaHasil.length} gagal: ${JSON.stringify(galatAkhir)}` : ""),
      periksa(
        `${label}: tepat satu dokumen absen per akun`,
        absenSkenario.length === klien.length && new Set(absenSkenario.map((a) => a.uid)).size === klien.length && absenSkenario.every((a) => uidSah.has(a.uid)),
        `${absenSkenario.length} dokumen untuk ${klien.length} akun`,
      ),
      periksa(`${label}: tiap akun tepat satu "berhasil" (pindai ganda menjadi "sudahAbsen")`, berhasilGanda.length === 0, berhasilGanda.length ? `${berhasilGanda.length} akun menyimpang` : ""),
      periksa(`${label}: skor = jumlah absen (hadir dan poin)`, skorSalah.length === 0, skorSalah.length ? `${skorSalah.length} skor tidak cocok` : ""),
      periksa(`${label}: tanpa catatan tebakan salah (coba)`, coba === 0, `${coba} dokumen coba`),
    ],
    jumlahSukses: sukses.length,
  };
}

// ---------------------------------------------------------------------------------------------
// Tryout
// ---------------------------------------------------------------------------------------------

/**
 * Tryout dua subtes berurutan. Semua akun memulai subtes 1 dalam `[T0, T0 + sebaranMs]`, menjawab dengan jeda acak,
 * dan mengumpulkan tepat saat `batas`. Lalu subtes 2 dimulai (jeda 0-3 detik); batasnya terpotong `tutup`, jadi semua
 * mengumpulkan pada detik yang sama. Sekitar 3% akun "lalai": tidak mengumpulkan subtes 1, mencoba menulis jawaban
 * 8 detik sesudah batas (harus ditolak rules), lalu memulai subtes 2 (fungsi menutup subtes 1 otomatis).
 */
export async function skenarioTryout({ ling, klien, ujianId, kunci, T0, sebaranMs, durasiMs, selisihJam, pencatat, label, aturJadwal }) {
  const nLalai = Math.max(1, Math.round(klien.length * 0.03));
  const bukaServer = T0 + selisihJam - 60_000;
  const tutupServer = T0 + selisihJam + sebaranMs + durasiMs + 10_000 + durasiMs;
  await aturJadwal(bukaServer, tutupServer);

  async function mulai(k, subtesId, lbl) {
    let akhir;
    for (let coba = 0; coba < 6; coba++) {
      const t0 = Date.now();
      try {
        const data = await pencatat.ukur("mulaiSubtes", lbl, () => k.panggil("mulaiSubtes", { ujianId, subtesId }, ling.batasTryoutMs));
        const selisih = data.sekarang - (t0 + Date.now()) / 2;
        if (!Array.isArray(data.soal)) throw Object.assign(new Error(`mulaiSubtes ${subtesId} berstatus ${data.status}`), { code: "status-tak-terduga" });
        return { data, batasLokal: data.batas - selisih };
      } catch (e) {
        akhir = e;
        if (!ULANG_TRYOUT.has(kodeGalat(e))) throw e;
        await tidur(2000 + Math.random() * 1000);
      }
    }
    throw akhir;
  }

  async function jawab(k, m, subtesId, harapan, catatan, lbl) {
    const jalur = `sesi/${ujianId}_${k.uid}/pengerjaan/${subtesId}`;
    const soal = m.data.soal;
    const akhirLokal = m.batasLokal - 4000;
    const jedaRata = Math.max(100, ((akhirLokal - Date.now()) * 0.8) / soal.length);
    const tulis = async (soalId, nilai) => {
      try {
        await pencatat.ukur("tulisJawaban", lbl, () => k.tulisJawaban(jalur, soalId, nilai));
        if (nilai === null) delete harapan.jawaban[soalId];
        else harapan.jawaban[soalId] = nilai;
      } catch (e) {
        catatan.galatTulis.push(kodeGalat(e));
      }
    };
    for (const s of soal) {
      await tidur(jedaRata * (0.5 + Math.random()));
      if (Date.now() >= akhirLokal) break;
      const opsi = s.opsi.map((o) => o.id);
      const salah = opsi.filter((o) => o !== kunci[s.id]);
      const pilih = () => (Math.random() < 0.65 ? kunci[s.id] : salah[randomInt(salah.length)]);
      await tulis(s.id, pilih());
      const r = Math.random();
      if (r < 0.1) await tulis(s.id, pilih());
      else if (r < 0.15) await tulis(s.id, null);
      if (Math.random() < 0.1) {
        try {
          await pencatat.ukur("tulisJawaban", lbl, () => k.tulisRagu(jalur, s.id));
          harapan.ragu.add(s.id);
        } catch (e) {
          catatan.galatTulis.push(kodeGalat(e));
        }
      }
    }
  }

  /** Kumpulkan tepat saat batas; bila gagal, ulang tiap 3 detik seperti portal (paling lama 2 menit). */
  async function kumpulkan(k, subtesId, batasLokal, catatan, lbl) {
    await tidurSampai(batasLokal);
    for (let coba = 0; coba < 40; coba++) {
      try {
        const r = await pencatat.ukur("kumpulkanSubtes", lbl, () => k.panggil("kumpulkanSubtes", { ujianId, subtesId }, ling.batasTryoutMs));
        catatan.kumpul = { lewatMs: Date.now() - batasLokal, coba, benar: r.benar ?? null };
        return;
      } catch (e) {
        catatan.galatKumpul.push(kodeGalat(e));
        await tidur(3000);
      }
    }
  }

  const benarDari = (h) => Object.entries(h.jawaban).filter(([id, v]) => kunci[id] === v).length;

  const hasil = await Promise.all(
    klien.map(async (k, i) => {
      const lalai = i >= klien.length - nLalai;
      const harapan = { s1: { jawaban: {}, ragu: new Set() }, s2: { jawaban: {}, ragu: new Set() } };
      const cat = { uid: k.uid, lalai, s1: { galatTulis: [], galatKumpul: [] }, s2: { galatTulis: [], galatKumpul: [] }, gagal: null };
      try {
        await tidurSampai(T0 + Math.random() * sebaranMs);
        const m1 = await mulai(k, "s1", "mulai-s1");
        await jawab(k, m1, "s1", harapan.s1, cat.s1, "s1");
        if (!lalai) {
          await kumpulkan(k, "s1", m1.batasLokal, cat.s1, "kumpul-s1");
          await tidur(Math.random() * 3000);
        } else {
          await tidurSampai(m1.batasLokal + 8000);
          const s = m1.data.soal[0];
          try {
            await pencatat.ukur("tulisTerlambat", "s1", () => k.tulisJawaban(`sesi/${ujianId}_${k.uid}/pengerjaan/s1`, s.id, s.opsi[0].id));
            cat.terlambat = "diterima";
          } catch (e) {
            cat.terlambat = kodeGalat(e);
          }
        }
        const m2 = await mulai(k, "s2", "mulai-s2");
        cat.s2.batasServer = m2.data.batas;
        await jawab(k, m2, "s2", harapan.s2, cat.s2, "s2");
        await kumpulkan(k, "s2", m2.batasLokal, cat.s2, "kumpul-s2");
      } catch (e) {
        cat.gagal = { kode: kodeGalat(e), pesan: String(e.message ?? "") };
      }
      return { k, harapan, cat, benar: { s1: benarDari(harapan.s1), s2: benarDari(harapan.s2) } };
    }),
  );

  // Keadaan akhir
  const db = getFirestore(ling.appAdmin);
  const jumlahSesi = (await db.collection("sesi").where("ujianId", "==", ujianId).count().get()).data().count;
  const menyimpang = { gagal: [], sesi: [], jawaban: [], ragu: [], nilai: [], kumpulLambat: [], batasS2: [], terlambat: [] };
  const lewat = { s1: [], s2: [] };
  for (const { k, harapan, cat, benar } of hasil) {
    if (cat.gagal) menyimpang.gagal.push(`${k.indeks + 1}:${cat.gagal.kode}`);
    const sesi = (await db.doc(`sesi/${ujianId}_${k.uid}`).get()).data();
    if (!sesi || sesi.status !== "selesai" || !["s1", "s2"].every((s) => sesi.subtesSelesai?.includes(s))) menyimpang.sesi.push(k.indeks + 1);
    for (const s of ["s1", "s2"]) {
      const kerja = (await db.doc(`sesi/${ujianId}_${k.uid}/pengerjaan/${s}`).get()).data();
      const urut = (o) => JSON.stringify(Object.entries(o ?? {}).sort(([a], [b]) => a.localeCompare(b)));
      if (!kerja || kerja.selesai !== true || urut(kerja.jawaban) !== urut(harapan[s].jawaban)) menyimpang.jawaban.push(`${k.indeks + 1}/${s}`);
      if (kerja && ![...harapan[s].ragu].every((id) => kerja.ragu?.[id] === true)) menyimpang.ragu.push(`${k.indeks + 1}/${s}`);
      if (sesi?.hasil?.[s]?.benar !== benar[s]) menyimpang.nilai.push(`${k.indeks + 1}/${s}`);
      const c = cat[s];
      if (!(cat.lalai && s === "s1")) {
        if (!c.kumpul) menyimpang.kumpulLambat.push(`${k.indeks + 1}/${s}:tidak terkumpul`);
        else {
          lewat[s].push(c.kumpul.lewatMs);
          if (c.kumpul.benar !== benar[s]) menyimpang.nilai.push(`${k.indeks + 1}/${s}:keluaran`);
        }
      }
    }
    if (cat.s2.batasServer !== undefined && Math.abs(cat.s2.batasServer - tutupServer) > 1) menyimpang.batasS2.push(k.indeks + 1);
    if (cat.lalai && cat.terlambat !== "permission-denied") menyimpang.terlambat.push(`${k.indeks + 1}:${cat.terlambat}`);
  }
  const daftar = (x) => (x.length ? `${x.length}: ${x.slice(0, 10).join(", ")}${x.length > 10 ? ", ..." : ""}` : "");
  const maks = (x) => (x.length ? Math.max(...x) : null);

  return {
    label,
    ujianId,
    jumlahAkun: klien.length,
    akunLalai: nLalai,
    jadwal: { bukaServer, tutupServer, durasiS1Ms: durasiMs },
    kumpulSelesaiDalamMs: { s1: maks(lewat.s1), s2: maks(lewat.s2) },
    jumlahJawabanTersimpan: hasil.reduce((n, h) => n + Object.keys(h.harapan.s1.jawaban).length + Object.keys(h.harapan.s2.jawaban).length, 0),
    galatTulis: hasil.flatMap((h) => [...h.cat.s1.galatTulis, ...h.cat.s2.galatTulis]).reduce((p, g) => ({ ...p, [g]: (p[g] ?? 0) + 1 }), {}),
    pemeriksaan: [
      periksa(`${label}: semua akun menyelesaikan alur tanpa galat akhir`, menyimpang.gagal.length === 0, daftar(menyimpang.gagal)),
      periksa(`${label}: satu sesi per akun`, jumlahSesi === klien.length, `${jumlahSesi} sesi untuk ${klien.length} akun`),
      periksa(`${label}: semua sesi selesai dengan dua subtes`, menyimpang.sesi.length === 0, daftar(menyimpang.sesi)),
      periksa(`${label}: tanpa jawaban hilang (jawaban tersimpan = jawaban terakhir yang ditulis)`, menyimpang.jawaban.length === 0, daftar(menyimpang.jawaban)),
      periksa(`${label}: tanda ragu tersimpan`, menyimpang.ragu.length === 0, daftar(menyimpang.ragu)),
      periksa(`${label}: nilai benar sesuai kunci`, menyimpang.nilai.length === 0, daftar(menyimpang.nilai)),
      periksa(`${label}: semua subtes terkumpul`, menyimpang.kumpulLambat.length === 0, daftar(menyimpang.kumpulLambat)),
      periksa(`${label}: batas subtes 2 terpotong tutup untuk semua`, menyimpang.batasS2.length === 0, daftar(menyimpang.batasS2)),
      periksa(`${label}: jawaban sesudah batas ditolak rules`, menyimpang.terlambat.length === 0, daftar(menyimpang.terlambat)),
    ],
  };
}
