import 'dart:math';

import '../data/model.dart';

/// Susunan subtes UTBK-SNBT 2027: 160 soal, 195 menit, tanpa jeda. Literasi Ilmu Pengetahuan (30 soal menurut PDF resmi SNPMB
/// 2027) menggantikan Literasi dalam Bahasa Indonesia; id `lbi` tetap supaya data lama tetap cocok. SNPMB belum mengumumkan
/// waktu per subtes, jadi pembagian waktu 2026 masih dipakai.
const templateUtbk = [
  Subtes(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU', durasiDetik: 1800, targetSoal: 30),
  Subtes(id: 'ppu', nama: 'Pengetahuan dan Pemahaman Umum', singkatan: 'PPU', durasiDetik: 900, targetSoal: 20),
  Subtes(id: 'pbm', nama: 'Pemahaman Bacaan dan Menulis', singkatan: 'PBM', durasiDetik: 1500, targetSoal: 20),
  Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200, targetSoal: 20),
  Subtes(id: 'lbi', nama: 'Literasi Ilmu Pengetahuan', singkatan: 'LIP', durasiDetik: 2550, targetSoal: 30),
  Subtes(id: 'lbe', nama: 'Literasi dalam Bahasa Inggris', singkatan: 'LBE', durasiDetik: 1200, targetSoal: 20),
  Subtes(id: 'pm', nama: 'Penalaran Matematika', singkatan: 'PM', durasiDetik: 2550, targetSoal: 20),
];

/// Pengaturan awal tryout dari [templateUtbk]: peserta langsung melihat benar, salah, dan kosong; skornya diperiksa admin dulu.
const pengaturanUtbk = PengaturanUjian(acakOpsi: true, hasilSegera: true, metodeSkor: MetodeSkor.irt);

final _acak = Random.secure();

/// ID pendek acak, aman dipakai sebagai ID dokumen atau ID pilihan jawaban.
String idAcak([String awalan = '']) {
  const huruf = 'abcdefghijkmnpqrstuvwxyz23456789';
  return awalan + List.generate(8, (_) => huruf[_acak.nextInt(huruf.length)]).join();
}

/// Huruf A, B, C, ... untuk urutan pilihan jawaban yang ditampilkan.
String hurufOpsi(int i) => String.fromCharCode(65 + i);
