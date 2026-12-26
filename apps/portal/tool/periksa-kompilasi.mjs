#!/usr/bin/env node
// Memeriksa hasil kompilasi web (main.dart.js dan bagian yang dimuat belakangan) dari satu cacat dart2js yang tidak terlihat di
// `flutter test`, karena tes berjalan di Dart VM. Dipanggil tool/build-produksi.sh; build gagal bila polanya ditemukan.
//
// Cacatnya (Dart 3.13.3, juga pada -O4 yang dipakai build rilis): variabel lokal yang ditangkap closure disimpan di kotak
// (`i.a`). Di ujung blok `try`, dart2js menyalin isinya ke sebuah register (`h`) supaya kotak itu tidak perlu dibaca lagi. Bila
// nilai yang sama (null, true, 0, atau teks) datang dari dua jalan atau lebih, pengisian `h=null` dipindah ke depan `try`,
// lalu hilang dari hasil kompilasi. Register itu tetap berisi sisa nilai lain, atau belum pernah diisi sama sekali.
//
//   Object? galat;                                       // `galat != null` selalu benar bila galat dipakai di dalam closure
//   try { x = await muat(); } catch (e) { galat = e; }
//   if (galat != null) setState(() => _galat = '$galat');
//
// Akibat nyatanya: pindai QR absen seminar selalu ditolak "Kode di layar sudah berganti". Kena juga: variabel yang hanya
// kadang diisi di dalam `try` (`if (x) nama = await muat();`) sementara catch-nya keluar, dan `try` tanpa await.
//
// Jalan keluarnya: jangan mengisi variabel yang ditangkap closure dari dalam try atau catch. Kembalikan hasilnya dari fungsi
// pembantu, atau tangani galat di dalam catch lalu `return`. Polanya di kode Dart juga dijaga
// functions/test/unit/periksa-kompilasi.test.mjs, karena bila semua jalan kehilangan isiannya, JavaScript-nya tampak wajar.
//
// Pakai: node tool/periksa-kompilasi.mjs [build/web/main.dart.js] [bagian ...]
import fs from "node:fs";
import { pathToFileURL } from "node:url";
import { alirkan, buatGraf, hitungTangkap, konstanta, kumpulkanFungsi, namaRegister, nilaiAkhir, registerDisangkal, ts, uraikan } from "./alur-dart2js.mjs";

/**
 * Temuan yang sudah dicoba di browser dan ternyata tidak salah: `{ potongan, alasan }`. [potongan] dicari di teks fungsi
 * JavaScript-nya. Pilih yang tetap sama di build berikutnya, misalnya kalimat yang tampil di layar, karena nama seperti `h`
 * dan `i.a` berganti tiap build.
 */
export const PENGECUALIAN = [];

const ganti = (keadaan, reg, isi) => new Map(keadaan).set(reg, isi);
const tambahkan = (peta, kunci, isi) => {
  if (!peta.has(kunci)) peta.set(kunci, new Set());
  for (const x of isi) peta.get(kunci).add(x);
};
const tetap = (nama) => nama.startsWith("=");

/**
 * Nama untuk membandingkan nilai: dua simpul bernama sama pasti berisi nilai yang sama. Nama konstanta diawali "=".
 * [sampai] = isian yang bisa sampai di tiap pembacaan register.
 */
function penamaan(graf, sampai) {
  const nomor = new Map();
  const namaBaru = (n) => {
    if (!nomor.has(n)) nomor.set(n, `#${nomor.size}`);
    return nomor.get(n);
  };
  function namaNilai(n) {
    n = nilaiAkhir(n);
    const k = konstanta(n);
    if (k !== null) return `=${k}`;
    if (n.kind === ts.SyntaxKind.ThisKeyword) return "this";
    const reg = namaRegister(n);
    if (reg === undefined) return namaBaru(n);
    if (!graf.awal.has(reg)) return reg;
    const isian = [...(sampai.get(n) ?? [])];
    return isian.length === 1 ? namaIsian(isian[0]) : `${reg}:${isian.map((d) => d.id).sort()}`;
  }
  function namaIsian(d) {
    if (d.nama === undefined) {
      d.nama = `@${d.id}`; // sementara, supaya `a=b` dan `b=a` di dalam loop tidak berputar terus
      if (d.nilai) d.nama = namaNilai(d.nilai);
    }
    return d.nama;
  }
  /** Nama kolom `x.a`: objeknya, dari isian x bila hanya ada satu, lalu nama kolomnya. */
  function namaKotak(n) {
    const objek = nilaiAkhir(n.expression);
    const isian = [...(sampai.get(objek) ?? [])].filter((d) => !d.kosong);
    if (isian.length === 1) return `${namaIsian(isian[0])}.${n.name.text}`;
    return `${objek.kind === ts.SyntaxKind.PropertyAccessExpression ? namaKotak(objek) : namaNilai(objek)}.${n.name.text}`;
  }
  return { namaBaru, namaNilai, namaIsian, namaKotak };
}

/**
 * Pembacaan register yang salah di satu fungsi: `[{ simpul, register, kotak }]`. [kotak] null berarti register itu bisa dibaca
 * sebelum pernah diisi. Selain itu register salah bila, dari semua jalan yang sampai di pembacaannya, di satu jalan ia diisi
 * dengan isi kotak (jadi memang pengganti kotak itu), dan di jalan lain kotaknya berisi konstanta sedangkan register masih
 * berisi sisa nilai lain. Contohnya:
 *
 *   case 0: h=n.a … i.a=null; p=4 …       seharusnya ada `h=null` di sini
 *   case 4: k=A.F(o.pop()); h=i.a=k …     jalan catch: isi h sama dengan isi i.a
 *   case 6: if(h!=null) …                 jalan sukses: i.a berisi null, h masih berisi n.a
 */
function periksaFungsi(fungsi) {
  const graf = buatGraf(fungsi);
  const instruksi = graf.blok.flatMap((b) => b.isi);
  const temuan = [];

  // Tahap 1: isian yang bisa sampai di tiap pembacaan register.
  const sampai = new Map(), belumDiisi = new Set();
  alirkan(graf, new Map([...graf.awal].map(([reg, d]) => [reg, new Set([d])])), (x, st, konteks) => {
    if (x.op === "isi") return ganti(st, x.reg, new Set([x.isian]));
    if (x.op !== "baca") return st;
    tambahkan(sampai, x.simpul, st.get(x.reg));
    // Nilai kembali fungsi async memang boleh kosong: `return A.x(q,r)` terakhir, yang tidak punya tujuan lagi.
    const nilaiKembali = konteks.tujuan === null && graf.dikembalikan.has(x.simpul);
    if (!nilaiKembali && [...st.get(x.reg)].some((d) => d.kosong)) belumDiisi.add(x);
    return st;
  });
  const { namaBaru, namaNilai, namaIsian, namaKotak } = penamaan(graf, sampai);

  // Salinan `a=b`: isi a ditelusuri sampai ke isian asalnya, dan yang dinilai pembacaan a, bukan pembacaan b.
  const disalin = (d) => {
    const n = d.nilai && nilaiAkhir(d.nilai);
    return n && sampai.has(n) ? n : null;
  };
  const penyalin = new Set(graf.isian.map(disalin));
  const asalIsian = (d, sudah = new Set()) => {
    if (sudah.has(d)) return [];
    sudah.add(d);
    const n = disalin(d);
    return n ? [...sampai.get(n)].flatMap((e) => asalIsian(e, sudah)) : [d];
  };
  const pembacaan = instruksi.filter((x) => x.op === "baca" && sampai.has(x.simpul) && !penyalin.has(x.simpul));
  const asalBaca = pembacaan.map((x) => new Set([...sampai.get(x.simpul)].flatMap((d) => asalIsian(d))));

  // Semua akses kotak, per kotak; `nama` = nilai yang disimpan atau dibaca.
  const simpanan = instruksi.filter((x) => x.op === "simpan"), muatan = instruksi.filter((x) => x.op === "muat");
  for (const x of simpanan) x.nama = namaNilai(x.nilai);
  for (const x of muatan) x.nama = namaBaru(x.simpul);
  const akses = Map.groupBy([...simpanan, ...muatan], (x) => namaKotak(x.sasaran ?? x.simpul));
  const simpanDari = new Map(simpanan.map((x) => [x.simpul, x]));
  const pernahDisimpan = new Set(simpanan.map((x) => x.nama));

  for (const daftar of akses.values()) {
    if (!daftar.some((x) => x.op === "simpan" && tetap(x.nama))) continue;
    const register = registerKotak(new Set(daftar.map((x) => x.nama)));
    if (register.size === 0) continue;
    for (const [x, pasangan] of pasanganDiPembacaan(daftar, register)) if (!penyalin.has(x.simpul)) putuskan(x, [...pasangan]);
  }
  for (const x of belumDiisi) if (!temuan.some((t) => t.register === x.reg)) temuan.push({ simpul: x.simpul, register: x.reg, kotak: null });
  return temuan;

  /** Register yang pernah berisi isi kotak, beserta register yang disalin darinya atau kepadanya. */
  function registerKotak(namaIsi) {
    const hasil = new Set(graf.isian.filter((d) => d.nilai && namaIsi.has(namaIsian(d))).map((d) => d.reg));
    for (let banyak = -1; banyak !== hasil.size; ) {
      banyak = hasil.size;
      for (const d of graf.isian) {
        const dari = disalin(d)?.text;
        if (dari && (hasil.has(d.reg) || hasil.has(dari))) hasil.add(d.reg).add(dari);
      }
    }
    return hasil;
  }

  /**
   * Tahap 2, untuk satu kotak: di tiap pembacaan, pasangan yang tiba bersama `{ isian, akses, sama }`: isian register, akses
   * kotak yang terakhir (null: isi kotak tidak diketahui), dan apakah isi keduanya pasti sama.
   */
  function pasanganDiPembacaan(daftar, register) {
    const semua = new Map(), nomorAkses = new Map(daftar.map((x, i) => [x, i])), hasil = new Map();
    const pasang = (isian, akses, sama) => {
      const kunci = `${isian.id}/${nomorAkses.get(akses)}/${sama}`;
      if (!semua.has(kunci)) semua.set(kunci, { isian, akses, sama });
      return semua.get(kunci);
    };
    const petakan = (st, reg, dari, f) => ganti(st, reg, new Set([...st.get(dari)].map(f)));
    const semuaRegister = (st, f) => new Map([...st].map(([reg, ps]) => [reg, new Set([...ps].map((p) => f(p, reg)))]));
    // Isian yang nilainya diketahui di sebuah cabang: id-nya tetap memuat asalnya.
    const diketahui = new Map();
    const pastikan = (d, nama) => {
      const id = `${(d.asal ?? d).id}${nama}`;
      if (!diketahui.has(id)) diketahui.set(id, { ...d, id, nama, asal: d.asal ?? d });
      return diketahui.get(id);
    };
    const [salahSatu] = register;
    const mula = new Map([...register].map((reg) => [reg, new Set([pasang(graf.awal.get(reg), null, false)])]));

    const langkah = (x, st) => {
      if (nomorAkses.has(x)) {
        const penulis = x.nilai && namaRegister(nilaiAkhir(x.nilai)); // `i.a=k`: register k pasti sama dengan kotaknya
        return semuaRegister(st, (p, reg) => pasang(p.isian, x, reg === penulis || (namaIsian(p.isian) === x.nama && !tetap(x.nama))));
      }
      if (!register.has(x.reg)) return st;
      if (x.op === "baca") tambahkan(hasil, x, st.get(x.reg));
      if (x.op === "tahu") {
        const mungkin = [...st.get(x.reg)].filter((p) => !tetap(namaIsian(p.isian)) || (namaIsian(p.isian) === `=${x.konstanta}`) !== x.bukan);
        return ganti(st, x.reg, new Set(x.bukan ? mungkin : mungkin.map((p) => pasang(pastikan(p.isian, `=${x.konstanta}`), p.akses, p.sama))));
      }
      if (x.op !== "isi") return st;
      const dari = disalin(x.isian)?.text;
      if (register.has(dari)) return ganti(st, x.reg, st.get(dari));
      const disangkal = registerDisangkal(x.isian.nilai);
      if (register.has(disangkal)) {
        return petakan(st, x.reg, disangkal, (p) => {
          const lawan = { "=true": "=false", "=false": "=true" }[namaIsian(p.isian)];
          return pasang(lawan ? pastikan(x.isian, lawan) : x.isian, p.akses, false);
        });
      }
      return petakan(st, x.reg, salahSatu, ({ akses }) => pasang(x.isian, akses, akses?.nama === namaIsian(x.isian)));
    };
    alirkan(graf, mula, langkah, (b, st) => (b.lupa ? semuaRegister(st, (p) => pasang(p.isian, null, false)) : st));
    return hasil;
  }

  /** Catat temuan bila di antara [pasangan] yang tiba di pembacaan [x] ada register yang basi. */
  function putuskan(x, pasangan) {
    const asal = (p) => p.isian.asal ?? p.isian;
    const cocok = pasangan.filter((p) => p.sama), isianCocok = new Set(cocok.map(asal));
    // Konstanta yang hilang, hilang di semua jalan yang membawanya. Jadi `h=null` di satu jalan bukan bukti untuk null yang
    // hilang di jalan lain, kecuali ditulis sekaligus dengan kotaknya: `h=i.a=null`.
    const terbukti = (c) => cocok.some((p) => p.akses.nama !== c || simpanDari.get(p.isian.nilai) === p.akses);
    // Sisa nilai lain: belum pernah diisi, dipakai di tempat lain untuk keperluannya sendiri, atau isi kotak lain.
    const sisa = (d) =>
      d.kosong ||
      (!tetap(namaIsian(d)) && !isianCocok.has(d) && pernahDisimpan.has(namaIsian(d))) ||
      asalBaca.some((s) => s.has(d) && ![...s].some((e) => isianCocok.has(e)));
    const basi = pasangan.find(
      (p) => !p.sama && p.akses?.op === "simpan" && tetap(p.akses.nama) && p.akses.nama !== namaIsian(p.isian) && terbukti(p.akses.nama) && sisa(asal(p)),
    );
    if (basi) temuan.push({ simpul: x.simpul, register: x.reg, kotak: basi.akses.sasaran });
  }
}

/**
 * Pembacaan register yang salah di hasil kompilasi [js], satu per register dan kotak di tiap fungsi:
 * `{ jumlahAsync, jumlahTangkap, jumlahTry, temuan: [{ letak, register, kotak, cuplikan }], dikecualikan }`.
 */
export function cariSalahKompilasi(js, pengecualian = PENGECUALIAN) {
  const sumber = uraikan(js);
  const hasil = { jumlahAsync: 0, jumlahTangkap: 0, jumlahTry: 0, temuan: [], dikecualikan: [] };
  const teks = (n) => js.slice(n.getStart(sumber), n.end);
  for (const fungsi of kumpulkanFungsi(sumber)) {
    if (fungsi.mesin) hasil.jumlahAsync++;
    hasil.jumlahTangkap += hitungTangkap(fungsi);
    hasil.jumlahTry += fungsi.jumlahTry;
    const sudah = new Set();
    for (const { simpul, register, kotak } of periksaFungsi(fungsi)) {
      const letak = simpul.getStart(sumber);
      const t = { letak, register, kotak: kotak && teks(kotak), cuplikan: js.slice(Math.max(0, letak - 80), letak + 80).replace(/\s+/g, " ").trim() };
      if (sudah.has(`${register} ${t.kotak}`)) continue;
      sudah.add(`${register} ${t.kotak}`);
      const kecuali = pengecualian.find((p) => teks(fungsi.luar ?? fungsi.fn).includes(p.potongan));
      if (kecuali) hasil.dikecualikan.push({ ...t, alasan: kecuali.alasan });
      else hasil.temuan.push(t);
    }
  }
  return hasil;
}

function utama() {
  const [berkasUtama = "build/web/main.dart.js", ...bagian] = process.argv.slice(2);
  const gagal = (pesan) => {
    console.error(pesan);
    process.exitCode = 1;
  };
  if (!ts) return gagal('Pengurai JavaScript (paket typescript) tidak ditemukan. Jalankan "npm install" di functions, lalu ulangi build.');
  const hasil = [berkasUtama, ...bagian].map((berkas) => ({ berkas, ...cariSalahKompilasi(fs.readFileSync(berkas, "utf8")) }));
  const jumlah = (daftar) => {
    const total = (kolom) => daftar.reduce((n, h) => n + h[kolom], 0);
    return `${total("jumlahAsync")} fungsi async, ${total("jumlahTangkap")} blok catch di dalamnya, dan ${total("jumlahTry")} try lainnya`;
  };
  // Bagian yang kecil bisa memang tidak punya fungsi async; main.dart.js selalu punya.
  if (hasil[0].jumlahAsync === 0 || hasil[0].jumlahTangkap === 0) {
    return gagal(`${berkasUtama}: hanya mengenali ${jumlah([hasil[0]])}. Bentuk keluaran dart2js berubah; perbarui tool/alur-dart2js.mjs.`);
  }
  const uraian = (t) => (t.kotak ? `${t.kotak} salah dibaca lewat ${t.register}` : `${t.register} dibaca padahal bisa jadi belum diisi`);
  for (const { berkas, temuan, dikecualikan } of hasil) {
    for (const t of dikecualikan) console.log(`${berkas}: dikecualikan, ${uraian(t)}. Alasan: ${t.alasan}`);
    for (const t of temuan) gagal(`${berkas}: ${uraian(t)}: ${t.cuplikan}`);
  }
  if (hasil.some((h) => h.temuan.length > 0)) return gagal("Cacat dart2js: lihat penjelasan di tool/periksa-kompilasi.mjs, lalu ubah kode Dart-nya.");
  console.log(`Pola cacat tidak ditemukan (${jumlah(hasil)} diperiksa).`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(fs.realpathSync(process.argv[1])).href) utama();
