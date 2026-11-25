// Tes unit bagian murni hitungUlangSkor (kontrak bagian 8.6; A-51, A-73, A-80): keputusan per uid (peserta diterima menurut
// keanggotaan ATAU pendaftar), halaman berkursor yang menggabungkan dua sumber, dan ringkasan hasil satu halaman. Tanpa emulator.
import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { describe, test } from "node:test";

const M = await import("../../lib/bimbel/hitungUlangSkor/murni.js");
const S = await import("../../lib/bimbel/skema.js");
const { pesertaDiterima } = await import("../../lib/bimbel/presensi/umum.js");

// lib/ berformat CommonJS: pakai HttpsError dari require supaya instanceof cocok dengan kelas milik lib.
const { HttpsError } = createRequire(import.meta.url)("firebase-functions/v2/https");

/** Pembangkit acak deterministik (mulberry32) supaya kegagalan bisa diulang. */
function acak(benih) {
  let a = benih >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const PID = "prog-A";
const anggota = (ubah = {}) => ({ uid: "u1", programId: PID, peran: "peserta", status: "diterima", kelas: "A", mapel: [], nama: "Siti Aminah", ...ubah });
const pendaftar = (ubah = {}, nama = "Siti Aminah") => ({ uid: "u1", programId: PID, peran: "peserta", status: "diterima", kelas: "A", data: { nama }, ...ubah });
const putuskan = (a, p) => M.putuskanSkorUid({ programId: PID, anggota: a, pendaftar: p });

describe("pendaftarPesertaDiterima", () => {
  test("status diterima dengan peran peserta; peran kosong, hilang, atau null dibaca peserta (kontrak 4.2)", () => {
    assert.equal(M.pendaftarPesertaDiterima(pendaftar()), true);
    for (const peran of [undefined, null, ""]) assert.equal(M.pendaftarPesertaDiterima(pendaftar({ peran })), true, `peran ${String(peran)}`);
  });

  test("bukan peserta atau belum diterima: tidak", () => {
    for (const peran of ["tentor", "fasilitator", "admin", "Peserta", 1, {}]) assert.equal(M.pendaftarPesertaDiterima(pendaftar({ peran })), false, `peran ${String(peran)}`);
    for (const status of ["menunggu", "ditolak", "Diterima", "", null, undefined, 1]) assert.equal(M.pendaftarPesertaDiterima(pendaftar({ status })), false, `status ${String(status)}`);
    assert.equal(M.pendaftarPesertaDiterima(undefined), false);
    assert.equal(M.pendaftarPesertaDiterima({}), false);
  });
});

describe("putuskanSkorUid: keanggotaan menunjuk program ini", () => {
  test("peserta diterima tanpa pendaftar: bangun dari keanggotaan; keanggotaan tidak diubah", () => {
    assert.deepEqual(putuskan(anggota(), undefined), { aksi: "bangun", nama: "Siti Aminah", kelas: "A", namaAnggotaBaru: null });
  });

  test("nama pendaftar sama dengan keanggotaan: tidak ada yang disegarkan", () => {
    assert.deepEqual(putuskan(anggota(), pendaftar()), { aksi: "bangun", nama: "Siti Aminah", kelas: "A", namaAnggotaBaru: null });
  });

  test("R16: nama pendaftar berubah (salah ketik diperbaiki): nama baru dipakai untuk skor dan disegarkan ke keanggotaan", () => {
    const k = putuskan(anggota({ nama: "Sitti Aminah" }), pendaftar({}, "Siti Aminah"));
    assert.deepEqual(k, { aksi: "bangun", nama: "Siti Aminah", kelas: "A", namaAnggotaBaru: "Siti Aminah" });
  });

  test("nama pendaftar dipangkas dan dipotong seperti putuskan; kosong atau bukan teks memakai nama keanggotaan", () => {
    assert.equal(putuskan(anggota({ nama: "Lama" }), pendaftar({}, "  Siti Aminah \n")).nama, "Siti Aminah");
    const panjang = "x".repeat(S.BATAS.namaMaks + 40);
    assert.equal(putuskan(anggota({ nama: "Lama" }), pendaftar({}, panjang)).nama, "x".repeat(S.BATAS.namaMaks));
    for (const nama of ["", "   ", undefined, null, 5, {}]) {
      // `data.nama` diisi langsung: `undefined` lewat parameter berbawaan akan diganti nama bawaan.
      const k = putuskan(anggota({ nama: "Nama Keanggotaan" }), { ...pendaftar(), data: { nama } });
      assert.deepEqual(k, { aksi: "bangun", nama: "Nama Keanggotaan", kelas: "A", namaAnggotaBaru: null }, `nama ${JSON.stringify(nama)}`);
    }
    assert.equal(putuskan(anggota({ nama: "Nama Keanggotaan" }), { ...pendaftar(), data: undefined }).nama, "Nama Keanggotaan");
  });

  test("nama keanggotaan rusak (bukan teks): pendaftar memperbaikinya", () => {
    assert.deepEqual(putuskan(anggota({ nama: 5 }), pendaftar()), { aksi: "bangun", nama: "Siti Aminah", kelas: "A", namaAnggotaBaru: "Siti Aminah" });
  });

  test("kelas dan status di pendaftar tidak mengubah keputusan: keanggotaan yang berlaku untuk program ini", () => {
    const k = putuskan(anggota({ kelas: "B" }), pendaftar({ kelas: "A", status: "menunggu" }));
    assert.equal(k.aksi, "bangun");
    assert.equal(k.kelas, "B", "kelas dari keanggotaan");
  });

  test("keanggotaan yang sudah diterima tetapi belum berkelas atau berkelas rusak: kelas null", () => {
    assert.equal(putuskan(anggota({ kelas: null }), undefined).kelas, null);
    assert.equal(putuskan(anggota({ kelas: "bukan kelas!" }), undefined).kelas, null);
  });

  test("bukan peserta diterima (menunggu, tentor, fasilitator) dan pendaftar juga bukan: hapus skor", () => {
    assert.deepEqual(putuskan(anggota({ status: "menunggu" }), undefined), { aksi: "hapus" });
    assert.deepEqual(putuskan(anggota({ peran: "tentor" }), undefined), { aksi: "hapus" });
    assert.deepEqual(putuskan(anggota({ peran: "fasilitator" }), pendaftar({ peran: "fasilitator" })), { aksi: "hapus" });
    assert.deepEqual(putuskan(anggota({ status: "menunggu" }), pendaftar({ status: "menunggu" })), { aksi: "hapus" });
  });

  test("keanggotaan program INI yang bukan peserta diterima tetapi pendaftar diterima sebagai peserta (janggal): skor TIDAK dihapus, dibangun dari pendaftar, keanggotaan tidak disentuh", () => {
    // Skor hanya dihapus bila keanggotaan DAN pendaftar sama-sama bukan peserta diterima program ini.
    const harap = { aksi: "bangun", nama: "Budi Santoso", kelas: "B", namaAnggotaBaru: null };
    assert.deepEqual(putuskan(anggota({ status: "menunggu", nama: "Nama Lama" }), pendaftar({ kelas: "B" }, "Budi Santoso")), harap);
    assert.deepEqual(putuskan(anggota({ peran: "tentor", nama: "Nama Lama" }), pendaftar({ kelas: "B" }, "Budi Santoso")), harap);
  });
});

describe("putuskanSkorUid: keanggotaan tidak menunjuk program ini (A-80, temuan 0)", () => {
  const lain = (ubah = {}) => anggota({ programId: "program-lain", status: "menunggu", kelas: null, nama: "Nama di Program Lain", ...ubah });

  test("pendaftar diterima sebagai peserta: skor dipertahankan; nama dan kelas dari pendaftar; keanggotaan program lain TIDAK disentuh", () => {
    assert.deepEqual(putuskan(lain(), pendaftar({ kelas: "B" }, "Budi Santoso")), { aksi: "bangun", nama: "Budi Santoso", kelas: "B", namaAnggotaBaru: null });
  });

  test("tanpa keanggotaan sama sekali: pendaftar diterima tetap dipertahankan", () => {
    assert.deepEqual(putuskan(undefined, pendaftar()), { aksi: "bangun", nama: "Siti Aminah", kelas: "A", namaAnggotaBaru: null });
  });

  test("peran pendaftar kosong dibaca peserta", () => {
    assert.equal(putuskan(lain(), pendaftar({ peran: undefined })).aksi, "bangun");
    assert.equal(putuskan(lain(), pendaftar({ peran: "" })).aksi, "bangun");
  });

  test("kelas pendaftar yang kosong atau bukan id kelas sah dibaca null", () => {
    for (const kelas of [null, "", undefined, "kelas rusak!", 5]) assert.equal(putuskan(lain(), pendaftar({ kelas })).kelas, null, `kelas ${String(kelas)}`);
  });

  test("nama pendaftar kosong: 'Tanpa nama' seperti putuskan, bukan nama program lain", () => {
    assert.equal(putuskan(lain(), pendaftar({}, "")).nama, "Tanpa nama");
    assert.equal(putuskan(lain(), { ...pendaftar(), data: undefined }).nama, "Tanpa nama");
  });

  test("nama keanggotaan program lain tidak pernah dipakai dan tidak pernah disegarkan", () => {
    const k = putuskan(lain({ nama: "Rahasia Program Lain" }), pendaftar({}, "Siti Aminah"));
    assert.equal(k.nama, "Siti Aminah");
    assert.equal(k.namaAnggotaBaru, null);
  });

  test("pendaftar menunggu, ditolak, atau bukan peserta: hapus skor (kasus program aktif hx04 tetap dihapus)", () => {
    for (const ubah of [{ status: "menunggu" }, { status: "ditolak" }, { peran: "tentor" }, { peran: "fasilitator" }]) {
      assert.deepEqual(putuskan(lain(), pendaftar(ubah)), { aksi: "hapus" }, JSON.stringify(ubah));
    }
  });

  test("tanpa pendaftar: hapus skor (keanggotaan program lain, atau tidak ada keanggotaan)", () => {
    assert.deepEqual(putuskan(lain(), undefined), { aksi: "hapus" });
    assert.deepEqual(putuskan(undefined, undefined), { aksi: "hapus" });
  });

  test("keputusan keanggotaan tetap sama dengan pesertaDiterima presensi untuk kasus yang bukan urusan pendaftar", () => {
    for (const ubah of [{}, { status: "menunggu" }, { peran: "tentor" }, { programId: "lain" }, { kelas: null }, { nama: 5 }]) {
      const k = anggota(ubah);
      const peserta = pesertaDiterima(k, PID);
      const hasil = putuskan(k, undefined);
      if (peserta === null) assert.deepEqual(hasil, { aksi: "hapus" }, JSON.stringify(ubah));
      else assert.deepEqual(hasil, { aksi: "bangun", nama: peserta.nama, kelas: peserta.kelas, namaAnggotaBaru: null }, JSON.stringify(ubah));
    }
  });
});

// ---------------------------------------------------------------------------------------------
// susunHalaman
// ---------------------------------------------------------------------------------------------

const uid = (n) => `u${String(n).padStart(3, "0")}`;
const rentang = (a, b) => Array.from({ length: b - a + 1 }, (_, i) => uid(a + i));
const entri = (ids, calon = true) => ids.map((id) => ({ id, calon }));
const sumber = (ids, { penuh = false, calon = true } = {}) => ({ entri: entri(ids, calon), penuh });

describe("susunHalaman", () => {
  test("semua sumber habis: gabungan tanpa duplikat, urut, lanjut null", () => {
    const h = M.susunHalaman([sumber(["u003", "u001"]), sumber(["u002", "u003"])], 40);
    assert.deepEqual(h, { halaman: ["u001", "u002", "u003"], lanjut: null });
    assert.deepEqual(M.susunHalaman([], 40), { halaman: [], lanjut: null });
    assert.deepEqual(M.susunHalaman([sumber([]), sumber([])], 40), { halaman: [], lanjut: null });
  });

  test("tepat satu halaman penuh yang habis: lanjut null (tanpa halaman kosong tambahan)", () => {
    assert.deepEqual(M.susunHalaman([sumber(rentang(1, 40))], 40), { halaman: rentang(1, 40), lanjut: null });
  });

  test("satu sumber penuh (ukuran + 1): halaman = ukuran pertama, lanjut = uid ke-ukuran", () => {
    const h = M.susunHalaman([sumber(rentang(1, 41), { penuh: true }), sumber([])], 40);
    assert.deepEqual(h, { halaman: rentang(1, 40), lanjut: uid(40) });
  });

  test("sumber penuh yang calonnya kurang dari ukuran: lanjut = ujung yang sudah pasti lengkap", () => {
    // Sumber penuh dengan 5 entri; ukuran 4 + 1. Dua calon saja yang peserta diterima.
    const a = { entri: [{ id: "a1", calon: false }, { id: "a2", calon: true }, { id: "a3", calon: false }, { id: "a4", calon: true }, { id: "a5", calon: false }], penuh: true };
    assert.deepEqual(M.susunHalaman([a], 4), { halaman: ["a2", "a4"], lanjut: "a5" });
  });

  test("dua sumber penuh berujung beda: batas = ujung yang lebih awal, calon di luar batas ditunda", () => {
    const rapat = sumber(rentang(1, 41).filter((_, i) => i < 41), { penuh: true }); // u001..u041
    const jarang = sumber(["u010", "u020", "u030", "u050", "u060"], { penuh: true }); // berhenti di u060
    const h = M.susunHalaman([rapat, jarang], 40);
    // Batas u041: calon sampai u041 saja (u050 dan u060 menunggu halaman berikutnya).
    assert.equal(h.halaman.length, 40);
    assert.equal(h.lanjut, uid(40));
    assert.ok(!h.halaman.includes("u050"));

    const kecil = sumber(rentang(1, 5), { penuh: true });
    const luas = sumber(rentang(1, 3).concat(["u100", "u200"]), { penuh: true });
    assert.deepEqual(M.susunHalaman([kecil, luas], 40), { halaman: rentang(1, 5), lanjut: "u005" }, "batas = ujung sumber yang paling awal berhenti");
  });

  test("entri yang bukan calon tidak masuk halaman tetapi tetap menggeser batas (selalu maju)", () => {
    const h = M.susunHalaman([sumber(rentang(1, 41), { penuh: true, calon: false }), sumber([])], 40);
    assert.deepEqual(h, { halaman: [], lanjut: uid(41) });
  });

  test("uid yang calon di salah satu sumber masuk walau bukan calon di sumber lain (skor yatim)", () => {
    const anggotaSaja = sumber(["u001", "u002"], { calon: false });
    const skor = sumber(["u002", "u009"]);
    assert.deepEqual(M.susunHalaman([anggotaSaja, skor], 40), { halaman: ["u002", "u009"], lanjut: null });
  });

  test("id yang bukan id dokumen aman dilewati dan tidak pernah menjadi lanjut", () => {
    const ids = [...rentang(1, 40), "u041 x"];
    const h = M.susunHalaman([sumber(ids, { penuh: true })], 40);
    assert.deepEqual(h, { halaman: rentang(1, 40), lanjut: uid(40) });
    const tidakAman = ["a b", "..", "__x__", "-awal", "a/b", ""];
    const g = M.susunHalaman([sumber(["u001", ...tidakAman])], 40);
    assert.deepEqual(g, { halaman: ["u001"], lanjut: null });
  });

  test("ukuran kecil: lanjut selalu uid terakhir halaman bila calon melebihi ukuran", () => {
    assert.deepEqual(M.susunHalaman([sumber(["a", "b", "c", "d"])], 2), { halaman: ["a", "b"], lanjut: "b" });
    assert.deepEqual(M.susunHalaman([sumber(["a", "b"])], 2), { halaman: ["a", "b"], lanjut: null });
  });

  test("uji acak: mengulang halaman dengan kursor menghasilkan semua calon tepat sekali, urut, dan selalu maju", () => {
    for (let benih = 1; benih <= 200; benih++) {
      const rnd = acak(benih);
      const ukuran = 1 + Math.floor(rnd() * 8);
      const semesta = rentang(1, 3 + Math.floor(rnd() * 60));
      const dariSemesta = (peluang, calonPeluang) =>
        semesta.filter(() => rnd() < peluang).map((id) => ({ id, calon: rnd() < calonPeluang }));
      const anggotaPenuh = dariSemesta(0.2 + rnd() * 0.8, 0.3 + rnd() * 0.7);
      const skorPenuh = dariSemesta(0.1 + rnd() * 0.9, 1).map((e) => ({ ...e, calon: true }));
      const harapan = [...new Set([...anggotaPenuh.filter((e) => e.calon).map((e) => e.id), ...skorPenuh.map((e) => e.id)])].sort();

      // Meniru kueri berkursor: urut id, setelah kursor (eksklusif), paling banyak ukuran + 1.
      const ambil = (daftar, setelah) => {
        const sisa = setelah === undefined ? daftar : daftar.filter((e) => e.id > setelah);
        const potong = sisa.slice(0, ukuran + 1);
        return { entri: potong, penuh: potong.length >= ukuran + 1 };
      };
      const kumpul = [];
      let setelah;
      for (let putaran = 0; ; putaran++) {
        assert.ok(putaran < 500, `benih ${benih}: berputar tanpa akhir`);
        const h = M.susunHalaman([ambil(anggotaPenuh, setelah), ambil(skorPenuh, setelah)], ukuran);
        assert.ok(h.halaman.length <= ukuran, `benih ${benih}: halaman melebihi ukuran`);
        assert.deepEqual(h.halaman, [...h.halaman].sort(), `benih ${benih}: halaman urut`);
        for (const u of h.halaman) assert.ok(setelah === undefined || u > setelah, `benih ${benih}: ${u} bukan setelah kursor ${setelah}`);
        kumpul.push(...h.halaman);
        if (h.lanjut === null) break;
        assert.ok(setelah === undefined || h.lanjut > setelah, `benih ${benih}: kursor tidak maju (${setelah} -> ${h.lanjut})`);
        for (const u of h.halaman) assert.ok(u <= h.lanjut, `benih ${benih}: lanjut ${h.lanjut} di depan ${u}`);
        setelah = h.lanjut;
      }
      assert.deepEqual(kumpul, harapan, `benih ${benih} (ukuran ${ukuran}): semua calon tepat sekali dan urut`);
    }
  });
});

// ---------------------------------------------------------------------------------------------
// ringkasHalaman (temuan 10: kegagalan sebagian tidak boleh ditelan)
// ---------------------------------------------------------------------------------------------

describe("ringkasHalaman", () => {
  const ok = (nilai) => ({ ok: true, nilai });
  const gagal = (galat) => ({ ok: false, galat });
  const SIBUK = "Server sedang sibuk. Coba lagi.";
  const PESAN_SEBAGIAN = "Sebagian skor belum terhitung. Coba lagi.";

  test("semua berhasil: diperiksa, diperbaiki (yang bernilai true), dan lanjut", () => {
    assert.deepEqual(M.ringkasHalaman([ok(true), ok(false), ok(true), ok(false)], "u040"), { diperiksa: 4, diperbaiki: 2, lanjut: "u040" });
    assert.deepEqual(M.ringkasHalaman([ok(false)], null), { diperiksa: 1, diperbaiki: 0, lanjut: null });
    assert.deepEqual(M.ringkasHalaman([], null), { diperiksa: 0, diperbaiki: 0, lanjut: null });
  });

  test("satu uid gagal dengan HttpsError: galat ITU yang dilempar apa adanya, bukan laporan sukses", () => {
    const aborted = new HttpsError("aborted", SIBUK);
    let dicatat;
    assert.throws(
      () => M.ringkasHalaman([ok(true), ok(false), gagal(aborted), ok(true)], "u040", (info) => (dicatat = info)),
      (e) => e === aborted && e.code === "aborted" && e.message === SIBUK,
    );
    assert.deepEqual(dicatat, { gagal: 1, diperiksa: 4 }, "dicatat hanya jumlah, tanpa uid atau pesan");
  });

  test("galat biasa (bukan HttpsError) menjadi internal dengan pesan kontrak; pesan asli tidak bocor", () => {
    const galat = Object.assign(new Error("5 NOT_FOUND: pengguna/uid-rahasia-9 noHp 081234567890"), { code: 5 });
    for (const penyebab of [galat, "teks", 42, null, undefined, {}, { code: 5 }]) {
      assert.throws(
        () => M.ringkasHalaman([gagal(penyebab)], null),
        (e) => e instanceof HttpsError && e.code === "internal" && e.message === PESAN_SEBAGIAN && !/rahasia|0812/.test(e.message),
        String(penyebab),
      );
    }
  });

  test("beberapa gagal: galat pertama menurut urutan halaman yang diteruskan; semuanya dihitung", () => {
    const aborted = new HttpsError("aborted", SIBUK);
    const lain = new HttpsError("failed-precondition", "Program sedang dihapus.");
    let dicatat;
    assert.throws(() => M.ringkasHalaman([ok(true), gagal(lain), gagal(aborted), gagal(new Error("x"))], null, (info) => (dicatat = info)), (e) => e === lain);
    assert.deepEqual(dicatat, { gagal: 3, diperiksa: 4 });
    // Galat biasa lebih dulu dari HttpsError: yang pertama menurut urutan, bukan yang "paling penting".
    assert.throws(() => M.ringkasHalaman([gagal(new Error("biasa")), gagal(aborted)], null), (e) => e instanceof HttpsError && e.code === "internal");
  });

  test("tidak ada pencatat dan semua berhasil: pencatat tidak dipanggil", () => {
    M.ringkasHalaman([ok(true)], null, () => assert.fail("tidak boleh dicatat bila semua berhasil"));
  });
});

describe("jalankanHalaman (yang dipanggil pengendali)", () => {
  const SIBUK = "Server sedang sibuk. Coba lagi.";

  test("semua uid dihitung; hasilnya ringkasan halaman", async () => {
    const dipanggil = [];
    const r = await M.jalankanHalaman(["u1", "u2", "u3"], "u3", 2, async (u) => (dipanggil.push(u), u !== "u2"));
    assert.deepEqual(r, { diperiksa: 3, diperbaiki: 2, lanjut: "u3" });
    assert.deepEqual([...dipanggil].sort(), ["u1", "u2", "u3"]);
  });

  test("satu uid gagal: uid lain di halaman itu tetap dihitung, lalu panggilan GAGAL (bukan laporan sukses yang membuat UI maju)", async () => {
    const aborted = new HttpsError("aborted", SIBUK);
    const selesai = [];
    let dicatat;
    await assert.rejects(
      M.jalankanHalaman(
        ["u1", "u2", "u3", "u4"],
        "u4",
        2,
        async (u) => {
          if (u === "u2") throw aborted;
          selesai.push(u);
          return true;
        },
        (info) => (dicatat = info),
      ),
      (e) => e === aborted,
    );
    assert.deepEqual([...selesai].sort(), ["u1", "u3", "u4"], "kegagalan satu uid tidak menghentikan yang lain");
    assert.deepEqual(dicatat, { gagal: 1, diperiksa: 4 });
  });

  test("galat biasa dari satu uid menjadi internal berpesan kontrak", async () => {
    await assert.rejects(
      M.jalankanHalaman(["u1", "u2"], null, 10, async (u) => {
        if (u === "u1") throw new Error("5 NOT_FOUND: keanggotaan/uid-rahasia-9");
        return false;
      }),
      (e) => e instanceof HttpsError && e.code === "internal" && e.message === "Sebagian skor belum terhitung. Coba lagi.",
    );
  });

  test("halaman kosong: tidak ada yang dihitung", async () => {
    assert.deepEqual(await M.jalankanHalaman([], null, 10, async () => assert.fail("tidak boleh dipanggil")), { diperiksa: 0, diperbaiki: 0, lanjut: null });
  });
});
