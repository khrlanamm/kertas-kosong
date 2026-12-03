// Alat uji beban (scripts/uji-beban.mjs) dalam ukuran kecil di emulator: 20 akun memindai QR absen serentak, lalu
// mengerjakan tryout dua subtes serentak sambil absen di pertemuan lain. Menegaskan keadaan akhir (tanpa absen ganda,
// skor = jumlah absen, tanpa jawaban hilang, nilai sesuai kunci, jawaban sesudah batas ditolak) dan pembersihan total.
// Latensi emulator tidak dinilai. Jalankan lewat `npm run test:emulator`.
import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { jalankan } from "../scripts/uji-beban/jalan.mjs";

test("uji beban kecil: absen QR dan tryout serentak menjaga data, lalu bersih tanpa sisa", { timeout: 300_000 }, async (t) => {
  const folder = mkdtempSync(join(tmpdir(), "uji-beban-"));
  try {
    const laporan = await jalankan({
      target: "emulator",
      akun: 20,
      skenario: ["absen", "gabungan"],
      sebaranDetik: 2,
      durasiSubtesDetik: 15,
      jumlahSoal: 5,
      folder,
      log: (pesan) => t.diagnostic(pesan),
    });
    assert.deepEqual(
      laporan.pemeriksaan.filter((p) => !p.lulus),
      [],
      "semua pemeriksaan kebenaran lulus",
    );
    assert.equal(laporan.pemeriksaan.length, 19, "lima pemeriksaan per skenario absen, sembilan untuk tryout");
    assert.deepEqual(laporan.bersih, { lulus: true, sisa: [] }, "tidak ada sisa data uji");
    assert.equal(laporan.skenario.absen.absen.jumlahSukses, 22, "20 akun, satu pindai ganda dan satu kode 6 digit");
    assert.ok(laporan.skenario.gabungan.tryout.jumlahJawabanTersimpan > 0, "ada jawaban yang tersimpan");
    assert.equal(laporan.lulusKebenaran, true);
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
});
