import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../data/bimbel/model_presensi.dart' show AlasanAbsen;
import 'pesan_skema.dart';

/// Galat fitur bimbel dalam bahasa Indonesia yang siap ditampilkan (kontrak bagian 8). Semua galat callable dan
/// Firestore dibungkus lewat [GalatBimbel.dari]; layar cukup menampilkan [pesan] dan, untuk absen, memeriksa [alasan].
class GalatBimbel implements Exception {
  const GalatBimbel({required this.kode, required this.pesan, this.alasan, this.sisaDetik, this.rincian = const {}});

  /// Kode galat Firebase (`permission-denied`, `aborted`, ...), atau `unknown`.
  final String kode;

  /// Pesan Indonesia pendek untuk pengguna.
  final String pesan;

  /// Alasan galat `absen` dari `details.alasan`; null bila tidak ada atau tidak dikenal.
  final AlasanAbsen? alasan;

  /// Sisa detik kunci sementara (`absen`, alasan `terkunci`); null bila tidak ada.
  final int? sisaDetik;

  /// `details` galat callable apa adanya (mis. `sertifikatBuka`: `alasan` dan `kabar`); kosong bila tidak ada.
  final Map<String, Object?> rincian;

  /// `details.alasan` sebagai teks; null bila tidak ada.
  String? get alasanTeks => rincian['alasan'] is String ? rincian['alasan'] as String : null;

  /// Batas panjang pesan server yang dipakai apa adanya.
  static const int pesanServerMaks = 200;

  static const String pesanTakTerjangkau = 'Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.';
  static const String pesanUmum = 'Terjadi kesalahan. Coba lagi.';

  /// Peta kode galat Firebase ke pesan bawaan.
  static const Map<String, String> pesanPerKode = {
    'unauthenticated': 'Silakan masuk terlebih dahulu.',
    'permission-denied': 'Kamu tidak punya izin untuk melakukan ini.',
    'not-found': 'Data tidak ditemukan.',
    'failed-precondition': 'Tindakan ini belum bisa dilakukan saat ini.',
    'invalid-argument': pesanDataTidakSesuai,
    'aborted': 'Server sedang sibuk. Coba lagi.',
    'resource-exhausted': 'Terlalu banyak permintaan. Tunggu sebentar lalu coba lagi.',
    'already-exists': 'Data sudah ada.',
    'unavailable': pesanTakTerjangkau,
    'deadline-exceeded': pesanTakTerjangkau,
    'internal': 'Terjadi kesalahan di server. Coba lagi.',
  };

  /// Ubah galat apa pun menjadi [GalatBimbel]. [GalatBimbel] dikembalikan apa adanya; [FirebaseFunctionsException] memakai
  /// `message` server bila Indonesia dan pendek, selain itu peta kode, dan pesan pemeriksa bentuk masukan diterjemahkan lebih dulu
  /// ([pesanSkema]); galat Firebase lain (mis. Firestore) memakai peta kode;
  /// [TimeoutException] dibaca sebagai server tidak terjangkau; sisanya pesan umum tanpa membocorkan detail teknis.
  factory GalatBimbel.dari(Object e) {
    if (e is GalatBimbel) return e;
    if (e is FirebaseFunctionsException) {
      final details = e.details;
      final sisa = details is Map && details['sisaDetik'] is num ? (details['sisaDetik'] as num).round() : null;
      // Kode `unavailable`, bukan `internal`: pengirim ulang otomatis (absen QR) mengenali jaringan putus dari kodenya.
      if (_tanpaSambungan(e)) return const GalatBimbel(kode: 'unavailable', pesan: pesanTakTerjangkau);
      return GalatBimbel(
        kode: e.code,
        pesan: _pesanServerAtauKode(e.code, tanpaStatusHttp(e.message)),
        alasan: AlasanAbsen.dari(details),
        sisaDetik: sisa,
        rincian: details is Map ? {for (final r in details.entries) '${r.key}': r.value} : const {},
      );
    }
    if (e is FirebaseException) {
      return GalatBimbel(kode: e.code, pesan: pesanPerKode[e.code] ?? pesanUmum);
    }
    if (e is TimeoutException) {
      return const GalatBimbel(kode: 'deadline-exceeded', pesan: pesanTakTerjangkau);
    }
    return const GalatBimbel(kode: 'unknown', pesan: pesanUmum);
  }

  static final RegExp _statusHttp = RegExp(r'\s*\[(\d+)\]\s*$');

  /// Buang status HTTP yang ditempelkan SDK JavaScript Firebase di akhir pesan callable: "Kelas penuh. [400]" menjadi
  /// "Kelas penuh.". Tanpa ini kodenya tampil ke pengguna, dan perbandingan dengan teks persis dari server tidak pernah cocok.
  static String? tanpaStatusHttp(String? pesan) => pesan?.replaceFirst(_statusHttp, '');

  /// Permintaan tidak pernah sampai ke server: SDK JavaScript melaporkannya sebagai `internal` dengan status 0 ("internal [0]").
  static bool _tanpaSambungan(FirebaseFunctionsException e) => e.code == 'internal' && _statusHttp.firstMatch(e.message ?? '')?.group(1) == '0';

  static String _pesanServerAtauKode(String kode, String? pesanServer) {
    final skema = pesanServer == null ? null : pesanSkema(pesanServer);
    if (skema != null) return skema;
    // Pesan yang hanya mengulang kode galat ("internal") bukan pesan untuk pengguna.
    if (pesanServer?.trim().toLowerCase() != kode && pesanIndonesiaPendek(pesanServer)) return pesanServer!.trim();
    return pesanPerKode[kode] ?? pesanUmum;
  }

  // Kata Inggris yang lazim muncul di galat bawaan Firebase atau Google; pesan server kita tidak memuatnya.
  static final RegExp _kataInggris = RegExp(
    r'\b(the|is|are|was|not|must|cannot|please|missing|insufficient|permission|permissions|error|failed|invalid|denied|unauthenticated|exception|request|required|found|argument)\b',
    caseSensitive: false,
  );

  /// Pesan layak ditampilkan apa adanya: tidak kosong, satu baris, paling banyak [pesanServerMaks] karakter, tanpa kata
  /// Inggris umum, dan bukan sekadar kode huruf besar seperti `INTERNAL`.
  static bool pesanIndonesiaPendek(String? pesan) {
    if (pesan == null) return false;
    final p = pesan.trim();
    if (p.isEmpty || p.length > pesanServerMaks || p.contains('\n')) return false;
    if (RegExp(r'^[A-Z_ ]+$').hasMatch(p)) return false;
    return !_kataInggris.hasMatch(p);
  }

  /// Jawaban server tidak pernah sampai, jadi pekerjaannya mungkin sudah dilakukan. `aborted` tidak termasuk: di situ server sudah
  /// menjawab bahwa ia membatalkannya.
  bool get jawabanHilang => kode == 'unavailable' || kode == 'deadline-exceeded';

  /// Server menolak karena data yang dilihat admin saat mulai mengubahnya sudah berganti (`dasar`, A-207 dan A-208).
  bool get dataBerganti => alasanTeks == 'berubah';

  /// Kunci sementara karena terlalu banyak tebakan kode (tunggu [sisaDetik]).
  bool get terkunciSementara => sisaDetik != null;

  @override
  String toString() => pesan;
}
