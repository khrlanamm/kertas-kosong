import 'dart:math' as math;

import '../../../data/bimbel/model_presensi.dart';

// Logika murni layar QR: kode mana yang tampil sekarang, kapan berganti, dan kapan daftar kode perlu diambil ulang dari
// server. Seluruhnya memakai jam server (milidetik); tidak ada pemanggilan jaringan di sini (kontrak bagian 8.6 dan 9).

/// Seberapa lama daftar kode dipercaya sebelum diambil ulang walau masih cukup (menjaga jam dan rahasia tetap sinkron).
const Duration usiaDaftarKodeMaks = Duration(minutes: 3);

/// Jeda sebelum mencoba lagi setelah pengambilan kode gagal.
const Duration jedaUlangKode = Duration(seconds: 8);

/// Daftar kode dianggap hampir habis bila jendela sekarang sudah sampai sini dari belakang (tersisa kurang dari ini).
const int jendelaCadanganMin = 2;

/// Satu keadaan tampilan kode pada suatu saat.
class TampilanKode {
  const TampilanKode({required this.jendela, required this.sisaMs, required this.periodeMs, required this.berikutnyaSiap});

  /// Jendela yang sedang berlaku (token QR dan kode 6 digit).
  final JendelaKode jendela;

  /// Milidetik sampai kode berganti.
  final int sisaMs;
  final int periodeMs;

  /// Kode jendela berikutnya sudah ada di daftar, jadi pergantian berikutnya tidak butuh server.
  final bool berikutnyaSiap;

  /// Detik sampai kode berganti, dibulatkan ke atas (tidak pernah di bawah 1 selama kode berlaku).
  int get sisaDetik => (sisaMs / 1000).ceil().clamp(1, 1 << 30);

  /// Saatnya berganti sudah tiba, tetapi penggantinya belum ada di daftar. Server masih menerima kode ini satu periode lagi.
  bool get tanpaPengganti => sisaMs == 0 && !berikutnyaSiap;

  /// Bagian periode yang sudah lewat, 0..1.
  double get kemajuan => periodeMs <= 0 ? 1 : (1 - sisaMs / periodeMs).clamp(0.0, 1.0);

  /// Kode 6 digit dikelompokkan 3-3, contoh "123 456".
  String get kodeTerkelompok => kelompokkanKode(jendela.kode);
}

/// "123456" menjadi "123 456". Teks yang bukan 6 digit dikembalikan apa adanya.
String kelompokkanKode(String kode) => kode.length == 6 ? '${kode.substring(0, 3)} ${kode.substring(3)}' : kode;

/// Kode yang berlaku pada [sekarangMs], atau null bila daftar sudah terlewati atau kosong. Kode berganti tiap
/// `periodeDetik` sejak `mulaiMs` jendelanya.
TampilanKode? tampilanKode(KodeAbsen kode, int sekarangMs) {
  final j = kode.pada(sekarangMs);
  if (j == null) return null;
  final periodeMs = kode.periodeDetik * 1000;
  final gantiMs = j.mulaiMs + periodeMs;
  final berikutnya = kode.daftar.any((d) => d.mulaiMs == gantiMs);
  return TampilanKode(jendela: j, sisaMs: (gantiMs - sekarangMs).clamp(0, periodeMs), periodeMs: periodeMs, berikutnyaSiap: berikutnya);
}

/// Sampai kapan [kode] masih memuat kode yang diterima server: akhir jendela terakhirnya, atau batas absen bila lebih dulu.
DateTime kodeBerlakuSampai(KodeAbsen kode) =>
    DateTime.fromMillisecondsSinceEpoch(math.min(kode.absenSampaiMs, kode.daftar.fold(0, (ms, j) => math.max(ms, j.berlakuSampaiMs))));

/// Alasan daftar kode perlu diambil ulang.
enum AlasanAmbilKode { belumAda, bukaKeBeda, hampirHabis, usang }

/// Apakah daftar kode perlu diambil ulang dari server sekarang. Null bila belum perlu.
/// - [kode] null: belum pernah diambil.
/// - `bukaKe` daftar lebih kecil daripada pertemuan: rahasia sudah diputar (dibuka ulang atau diputar ulang).
/// - Jendela sekarang tidak ada atau hampir di ujung daftar.
/// - Daftar lebih tua dari [usiaDaftarKodeMaks] ([diambilMs] jam server saat diambil).
AlasanAmbilKode? alasanAmbilKode({
  required KodeAbsen? kode,
  required int? diambilMs,
  required int sekarangMs,
  required int bukaKePertemuan,
  Duration usiaMaks = usiaDaftarKodeMaks,
}) {
  if (kode == null) return AlasanAmbilKode.belumAda;
  // Daftar lebih baru daripada dokumen pertemuan berarti stream pertemuan belum menyusul: bukan alasan mengambil ulang.
  if (kode.bukaKe < bukaKePertemuan) return AlasanAmbilKode.bukaKeBeda;
  final j = kode.pada(sekarangMs);
  if (j == null) return AlasanAmbilKode.hampirHabis;
  final urutan = kode.daftar.indexWhere((d) => d.mulaiMs == j.mulaiMs);
  if (urutan >= 0 && kode.daftar.length - 1 - urutan < jendelaCadanganMin) return AlasanAmbilKode.hampirHabis;
  if (diambilMs != null && sekarangMs - diambilMs >= usiaMaks.inMilliseconds) return AlasanAmbilKode.usang;
  return null;
}
