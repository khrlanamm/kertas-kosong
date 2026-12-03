// Orkestrasi satu jalan uji beban: semai, masuk, skenario, kriteria, laporan, bersihkan.
import { writeFileSync } from "node:fs";
import { join } from "node:path";
import { deleteApp } from "firebase-admin/app";
import { bersihkan } from "./bersihkan.mjs";
import { masukSemua, tutupKlien } from "./klien.mjs";
import { siapkanLingkungan } from "./lingkungan.mjs";
import { aturJadwalTryout, buatAkun, idJalan, Manifest, semaiProgram, semaiTryout } from "./semai.mjs";
import { GALAT_SERVER, skenarioAbsen, skenarioTryout, ukurSelisihJam } from "./skenario.mjs";
import { Pencatat, pantauEventLoop } from "./ukur.mjs";

export const SKENARIO = ["absen", "tryout", "gabungan"];

/** Kriteria lulus. Absen dari kontrak (bagian 8.0); tryout usulan uji beban 2026-12. */
export const KRITERIA = {
  p95Ms: 5_000,
  absenSemuaDalamMs: 60_000,
  kumpulSemuaDalamMs: 30_000,
  eventLoopP99Ms: 200,
};

const kriteria = (nama, nilai, lulus) => ({ nama, nilai, lulus: Boolean(lulus) });

/** Kriteria kinerja satu skenario dari catatan berlabel `label` (atau label skenario tryout). */
function nilaiKriteria(pencatat, hasil) {
  const daftar = [];
  if (hasil.absen) {
    const a = hasil.absen;
    const saring = (c) => c.label === a.label;
    const lat = pencatat.latensi("absen", saring);
    daftar.push(
      kriteria(`${a.label}: p95 absen < ${KRITERIA.p95Ms} ms`, lat.p95, lat.p95 !== null && lat.p95 < KRITERIA.p95Ms),
      kriteria(`${a.label}: tanpa 429 (resource-exhausted)`, pencatat.hitungKode("absen", "resource-exhausted", saring), pencatat.hitungKode("absen", "resource-exhausted", saring) === 0),
      kriteria(
        `${a.label}: tanpa galat server (${GALAT_SERVER.join("/")})`,
        GALAT_SERVER.reduce((n, k) => n + pencatat.hitungKode("absen", k, saring), 0),
        GALAT_SERVER.every((k) => pencatat.hitungKode("absen", k, saring) === 0),
      ),
      kriteria(`${a.label}: semua tercatat dalam ${KRITERIA.absenSemuaDalamMs / 1000} detik`, a.selesaiDalamMs, a.selesaiDalamMs !== null && a.selesaiDalamMs <= KRITERIA.absenSemuaDalamMs),
    );
  }
  if (hasil.tryout) {
    const t = hasil.tryout;
    const saring = (c) => c.tryout === t.label;
    for (const nama of ["mulaiSubtes", "kumpulkanSubtes"]) {
      const lat = pencatat.latensi(nama, saring);
      daftar.push(kriteria(`${t.label}: p95 ${nama} < ${KRITERIA.p95Ms} ms`, lat.p95, lat.p95 !== null && lat.p95 < KRITERIA.p95Ms));
    }
    const nama = ["mulaiSubtes", "kumpulkanSubtes", "tulisJawaban"];
    const n429 = nama.reduce((n, x) => n + pencatat.hitungKode(x, "resource-exhausted", saring), 0);
    const n5xx = nama.reduce((n, x) => n + GALAT_SERVER.reduce((m, k) => m + pencatat.hitungKode(x, k, saring), 0), 0);
    daftar.push(
      kriteria(`${t.label}: tanpa 429 (resource-exhausted)`, n429, n429 === 0),
      kriteria(`${t.label}: tanpa galat server (${GALAT_SERVER.join("/")})`, n5xx, n5xx === 0),
      kriteria(
        `${t.label}: semua terkumpul dalam ${KRITERIA.kumpulSemuaDalamMs / 1000} detik sesudah batas`,
        t.kumpulSelesaiDalamMs,
        [t.kumpulSelesaiDalamMs.s1, t.kumpulSelesaiDalamMs.s2].every((v) => v !== null && v <= KRITERIA.kumpulSemuaDalamMs),
      ),
    );
  }
  return daftar;
}

/**
 * Jalankan uji beban. Opsi:
 * - `target` ("emulator" | "produksi"), `proyek`, `sayaPaham`
 * - `akun` (jumlah akun), `skenario` (larik dari SKENARIO)
 * - `sebaranDetik` (rentang waktu pindai dan mulai), `durasiSubtesDetik`, `jumlahSoal`
 * - `folder` (tempat manifest dan laporan), `simpan` (lewati pembersihan), `log`
 * Mengembalikan laporan `{runId, ..., pemeriksaan[], kriteria[], bersih, lulusKebenaran, lulusKinerja}`.
 */
export async function jalankan(opsi) {
  const log = opsi.log ?? (() => {});
  const ling = siapkanLingkungan(opsi);
  const runId = idJalan();
  const manifest = Manifest.baru(opsi.folder, { runId, target: ling.target, proyek: ling.proyek });
  log(`jalan ${runId} di ${ling.target} (${ling.proyek}); manifest ${manifest.berkas}`);

  const pencatat = new Pencatat();
  const apps = [];
  let dibersihkan = false;
  const bersihkanSekali = async () => {
    if (dibersihkan || opsi.simpan) return null;
    dibersihkan = true;
    await tutupKlien(apps);
    log("membersihkan data uji...");
    return bersihkan(ling, manifest, { log });
  };
  const padaSinyal = async () => {
    log("dihentikan; membersihkan data uji...");
    try {
      const b = await bersihkanSekali();
      log(b ? `bersih: ${b.lulus ? "ya" : `TIDAK, sisa: ${b.sisa.join(", ")}`}` : "pembersihan dilewati");
    } finally {
      process.exit(130);
    }
  };
  if (opsi.tanganiSinyal) process.once("SIGINT", padaSinyal);

  const laporan = {
    runId,
    target: ling.target,
    proyek: ling.proyek,
    mulai: new Date().toISOString(),
    opsi: {
      akun: opsi.akun,
      skenario: opsi.skenario,
      sebaranDetik: opsi.sebaranDetik,
      durasiSubtesDetik: opsi.durasiSubtesDetik,
      jumlahSoal: opsi.jumlahSoal,
    },
    skenario: {},
    pemeriksaan: [],
    kriteria: [],
  };
  const eventLoop = pantauEventLoop();
  try {
    const akun = await buatAkun(ling, manifest, opsi.akun, { log });
    const mapelAbsen = { absen: "pu", gabungan: "pk" };
    const pertemuanIds = opsi.skenario.filter((s) => mapelAbsen[s]).flatMap((s) => ["A", "B"].map((k) => `${k}_${mapelAbsen[s]}_1`));
    const { programId, rahasia } = await semaiProgram(ling, manifest, akun, pertemuanIds);
    const tryout = {};
    for (const s of opsi.skenario.filter((x) => x !== "absen")) {
      tryout[s] = await semaiTryout(ling, manifest, { ujianId: `${runId}-${s}`, programId, jumlahSoal: opsi.jumlahSoal, durasiS1Detik: opsi.durasiSubtesDetik });
    }
    log(`program ${programId}, pertemuan ${pertemuanIds.join(" ") || "-"}, tryout ${Object.keys(tryout).join(" ") || "-"}`);

    const klien = await masukSemua(ling, akun, apps, { log });
    const selisihJam = await ukurSelisihJam(klien[0], ling.batasAbsenMs);
    laporan.selisihJamMs = selisihJam;
    log(`selisih jam server - lokal: ${selisihJam} ms`);

    const sebaranMs = opsi.sebaranDetik * 1000;
    const persiapanMs = ling.target === "emulator" ? 3_000 : 10_000;
    const jalankanTryout = (s, T0) =>
      skenarioTryout({
        ling,
        klien,
        ujianId: tryout[s].ujianId,
        kunci: tryout[s].kunci,
        T0,
        sebaranMs: Math.min(sebaranMs, 5_000),
        durasiMs: opsi.durasiSubtesDetik * 1000,
        selisihJam,
        pencatat: pencatatBerlabel(pencatat, s),
        label: s,
        aturJadwal: (b, t) => aturJadwalTryout(ling, tryout[s].ujianId, b, t),
      });
    const jalankanAbsen = (s, mulaiPada) =>
      skenarioAbsen({ ling, klien, programId, rahasia, mapel: mapelAbsen[s], mulaiPada, sebaranMs, selisihJam, pencatat, label: `absen-${s}` });

    for (const s of opsi.skenario) {
      const T0 = Date.now() + persiapanMs;
      log(`skenario ${s} mulai ${new Date(T0).toISOString()}`);
      const hasil = {};
      if (s === "absen") hasil.absen = await jalankanAbsen(s, T0);
      if (s === "tryout") hasil.tryout = await jalankanTryout(s, T0);
      if (s === "gabungan") [hasil.tryout, hasil.absen] = await Promise.all([jalankanTryout(s, T0), jalankanAbsen(s, T0)]);
      laporan.skenario[s] = hasil;
      for (const h of [hasil.absen, hasil.tryout].filter(Boolean)) laporan.pemeriksaan.push(...h.pemeriksaan);
      laporan.kriteria.push(...nilaiKriteria(pencatat, hasil));
      log(`skenario ${s} selesai`);
    }
  } finally {
    laporan.eventLoopMs = eventLoop.selesai();
    laporan.ringkasanPanggilan = pencatat.ringkas();
    laporan.selesai = new Date().toISOString();
    try {
      laporan.bersih = await bersihkanSekali();
    } finally {
      if (opsi.tanganiSinyal) process.removeListener("SIGINT", padaSinyal);
      await tutupKlien(apps);
      await deleteApp(ling.appAdmin).catch(() => {});
    }
  }

  laporan.kriteria.push(
    kriteria(`jeda event loop generator p99 < ${KRITERIA.eventLoopP99Ms} ms (angka latensi bisa dipercaya)`, laporan.eventLoopMs.p99, laporan.eventLoopMs.p99 < KRITERIA.eventLoopP99Ms),
  );
  laporan.lulusKebenaran = laporan.pemeriksaan.every((p) => p.lulus) && (laporan.bersih === null || laporan.bersih.lulus);
  laporan.lulusKinerja = laporan.kriteria.every((k) => k.lulus);
  const berkas = join(opsi.folder, `${runId}-hasil.json`);
  writeFileSync(berkas, `${JSON.stringify(laporan, null, 2)}\n`);
  laporan.berkas = berkas;
  return laporan;
}

/** Pencatat yang menandai tiap catatan dengan nama skenario tryout, supaya kriteria per skenario bisa dipisah. */
function pencatatBerlabel(pencatat, tryout) {
  return { ukur: (nama, label, fn) => pencatat.ukur(nama, `${tryout}/${label}`, fn, { tryout }) };
}
