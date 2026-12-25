import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'draf_form_stub.dart' if (dart.library.js_interop) 'draf_form_web.dart' as platform;

/// Draf teks formulir di penyimpanan browser: isian teks dan pilihan, TANPA berkas dan TANPA centang persetujuan (persetujuan
/// harus diberikan sadar setiap kali). Semua metode aman: penyimpanan yang gagal atau rusak dibaca sebagai "tidak ada draf".
///
/// Isinya data pribadi dan komputer bisa dipakai orang lain, jadi draf tidak boleh tinggal selamanya: dihapus saat keluar akun
/// dan hapus akun, dan paling lama [umurDrafMaks].
/// - Formulir pendaftaran ([kunciDrafForm]): pengalaman, mapel, dan jawaban pertanyaan, di `localStorage`; dihapus juga saat
///   keluar program.
/// - Formulir profil ([kunciDrafProfil], A-196): di `sessionStorage`, jadi hanya terbaca di tab itu dan hilang bersama tabnya.
abstract class PenyimpanDraf {
  const PenyimpanDraf();

  String? baca(String kunci);

  void tulis(String kunci, String nilai);

  void hapus(String kunci);

  /// Hapus semua kunci yang berawalan [awalan].
  void hapusBerawalan(String awalan);
}

/// Penyimpan nyata: penyimpanan browser di web, tidak menyimpan apa pun di platform lain.
class PenyimpanDrafBrowser extends PenyimpanDraf {
  const PenyimpanDrafBrowser();

  @override
  String? baca(String kunci) => platform.bacaDrafPlatform(kunci);

  @override
  void tulis(String kunci, String nilai) => platform.tulisDrafPlatform(kunci, nilai);

  @override
  void hapus(String kunci) => platform.hapusDrafPlatform(kunci);

  @override
  void hapusBerawalan(String awalan) => platform.hapusDrafBerawalanPlatform(awalan);
}

/// Penyimpan di memori; dipakai tes.
class PenyimpanDrafMemori extends PenyimpanDraf {
  PenyimpanDrafMemori([Map<String, String>? awal]) : isi = awal ?? {};

  final Map<String, String> isi;

  @override
  String? baca(String kunci) => isi[kunci];

  @override
  void tulis(String kunci, String nilai) => isi[kunci] = nilai;

  @override
  void hapus(String kunci) => isi.remove(kunci);

  @override
  void hapusBerawalan(String awalan) => isi.removeWhere((kunci, _) => kunci.startsWith(awalan));
}

final penyimpanDrafProvider = Provider<PenyimpanDraf>((ref) => const PenyimpanDrafBrowser());

/// Awalan semua kunci draf pendaftaran.
const String awalanKunciDraf = 'draf-daftar/';

/// Awalan semua kunci draf formulir profil. Kunci berawalan ini disimpan di `sessionStorage`.
const String awalanKunciDrafProfil = 'draf-profil/';

/// Awalan antrean laporan unggah foto yang gagal (`PelaporFoto`), satu kunci per uid. Ikut dihapus saat keluar akun.
const String awalanKunciLaporFoto = 'lapor-foto/';

/// Umur draf paling lama. Draf yang lebih tua diabaikan dan dihapus saat dibaca.
const Duration umurDrafMaks = Duration(days: 7);

/// Stempel waktu draf yang lebih baru dari jam sekarang sebanyak ini dianggap rusak (selisih jam kecil masih wajar).
const Duration _selisihJamMaks = Duration(days: 1);

/// Kunci draf satu orang untuk satu peran di satu program. Uid ikut supaya akun lain di komputer yang sama tidak
/// melihat draf orang lain.
String kunciDrafForm({required String uid, required String programId, required String peran}) => '$awalanKunciDraf$uid/$programId/$peran';

/// Kunci draf formulir profil satu orang.
String kunciDrafProfil(String uid) => '$awalanKunciDrafProfil$uid';

/// Baca draf sebagai peta; null bila tidak ada, bukan JSON, atau bukan peta. Draf yang sudah lebih tua dari [umurDrafMaks]
/// (menurut [sekarang]; bawaan jam perangkat) atau yang stempel waktunya rusak diabaikan dan dihapus. Stempel waktu
/// tidak ikut dikembalikan. Draf lama tanpa stempel (ditulis sebelum ada umur draf) tetap dibaca; penulisan berikutnya
/// memberinya stempel.
Map<String, Object?>? bacaDrafForm(PenyimpanDraf penyimpan, String kunci, {DateTime? sekarang}) {
  try {
    final mentah = penyimpan.baca(kunci);
    if (mentah == null || mentah.isEmpty) return null;
    final v = jsonDecode(mentah);
    if (v is! Map) return null;
    final isi = {for (final e in v.entries) '${e.key}': e.value};
    if (_kedaluwarsa(isi.remove(_kunciStempel), sekarang ?? DateTime.now())) {
      penyimpan.hapus(kunci);
      return null;
    }
    return isi;
  } catch (_) {
    return null;
  }
}

const String _kunciStempel = 't';

/// [stempel] = milidetik sejak epoch saat draf ditulis; null berarti draf lama tanpa stempel.
bool _kedaluwarsa(Object? stempel, DateTime sekarang) {
  if (stempel == null) return false;
  if (stempel is! int) return true;
  final umur = sekarang.millisecondsSinceEpoch - stempel;
  return umur > umurDrafMaks.inMilliseconds || umur < -_selisihJamMaks.inMilliseconds;
}

/// Simpan draf dengan stempel waktu [sekarang] (bawaan jam perangkat); galat penyimpanan diabaikan. Mengembalikan true
/// bila draf benar-benar tersimpan (dibaca ulang), false bila penyimpanan diblokir atau penuh, supaya layar tidak
/// menyatakan draf tersimpan padahal tidak.
bool tulisDrafForm(PenyimpanDraf penyimpan, String kunci, Map<String, Object?> isi, {DateTime? sekarang}) {
  try {
    penyimpan.tulis(kunci, jsonEncode({...isi, _kunciStempel: (sekarang ?? DateTime.now()).millisecondsSinceEpoch}));
    return penyimpan.baca(kunci) != null;
  } catch (_) {
    // Draf hanya kemudahan.
    return false;
  }
}

void hapusDrafForm(PenyimpanDraf penyimpan, String kunci) {
  try {
    penyimpan.hapus(kunci);
  } catch (_) {
    // Diabaikan.
  }
}

/// Hapus SEMUA draf pendaftaran di browser ini (semua akun, semua program) dan draf profil di tab ini, beserta antrean laporan
/// unggah foto yang belum terkirim. Dipanggil saat keluar akun dan hapus akun.
void hapusSemuaDrafForm(PenyimpanDraf penyimpan) {
  for (final awalan in const [awalanKunciDraf, awalanKunciDrafProfil, awalanKunciLaporFoto]) {
    _hapusBerawalan(penyimpan, awalan);
  }
}

/// Hapus draf semua peran milik [uid] di satu program. Dipanggil saat keluar dari program. Garis miring di akhir awalan
/// menjaga program yang id-nya berawalan sama (`p1` dan `p10`) tidak ikut terhapus.
void hapusDrafFormProgram(PenyimpanDraf penyimpan, {required String uid, required String programId}) =>
    _hapusBerawalan(penyimpan, '$awalanKunciDraf$uid/$programId/');

void _hapusBerawalan(PenyimpanDraf penyimpan, String awalan) {
  try {
    penyimpan.hapusBerawalan(awalan);
  } catch (_) {
    // Diabaikan: penyimpanan yang gagal berarti tidak ada draf yang bisa dihapus.
  }
}
