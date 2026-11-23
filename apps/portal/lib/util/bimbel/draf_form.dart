import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'draf_form_stub.dart' if (dart.library.js_interop) 'draf_form_web.dart' as platform;

/// Draf teks formulir pendaftaran di penyimpanan browser (`localStorage`). Hanya isian teks dan pilihan biasa:
/// TANPA foto dan TANPA centang persetujuan (persetujuan harus diberikan sadar setiap kali). Semua metode aman:
/// penyimpanan yang gagal atau rusak dibaca sebagai "tidak ada draf".
abstract class PenyimpanDraf {
  const PenyimpanDraf();

  String? baca(String kunci);

  void tulis(String kunci, String nilai);

  void hapus(String kunci);
}

/// Penyimpan nyata: `localStorage` di web, tidak menyimpan apa pun di platform lain.
class PenyimpanDrafBrowser extends PenyimpanDraf {
  const PenyimpanDrafBrowser();

  @override
  String? baca(String kunci) => platform.bacaDrafPlatform(kunci);

  @override
  void tulis(String kunci, String nilai) => platform.tulisDrafPlatform(kunci, nilai);

  @override
  void hapus(String kunci) => platform.hapusDrafPlatform(kunci);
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
}

final penyimpanDrafProvider = Provider<PenyimpanDraf>((ref) => const PenyimpanDrafBrowser());

/// Kunci draf satu orang untuk satu peran di satu program. Uid ikut supaya akun lain di komputer yang sama tidak
/// melihat draf orang lain.
String kunciDrafForm({required String uid, required String programId, required String peran}) => 'draf-daftar/$uid/$programId/$peran';

/// Baca draf sebagai peta; null bila tidak ada, bukan JSON, atau bukan peta.
Map<String, Object?>? bacaDrafForm(PenyimpanDraf penyimpan, String kunci) {
  try {
    final mentah = penyimpan.baca(kunci);
    if (mentah == null || mentah.isEmpty) return null;
    final v = jsonDecode(mentah);
    return v is Map ? {for (final e in v.entries) '${e.key}': e.value} : null;
  } catch (_) {
    return null;
  }
}

/// Simpan draf; galat penyimpanan diabaikan.
void tulisDrafForm(PenyimpanDraf penyimpan, String kunci, Map<String, Object?> isi) {
  try {
    penyimpan.tulis(kunci, jsonEncode(isi));
  } catch (_) {
    // Draf hanya kemudahan.
  }
}

void hapusDrafForm(PenyimpanDraf penyimpan, String kunci) {
  try {
    penyimpan.hapus(kunci);
  } catch (_) {
    // Diabaikan.
  }
}
