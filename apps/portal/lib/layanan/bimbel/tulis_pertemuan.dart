import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/bimbel/kontrak.dart';
import '../../data/model.dart' show Json;
import '../../util/bimbel/tautan.dart';
import '../batas_tulis.dart';
import 'galat_bimbel.dart';
import 'pelaksana_kueri.dart';

// Tulis klien fasilitator ke `pertemuan/{id}` (tautan rekaman dan catatan) dan `meet/{pertemuanId}` (tautan rapat), persis
// sesuai firestore.rules (kontrak bagian 7 butir 6 dan 7, A-42, A-44):
//  - `pertemuan`: hanya kunci `catatan`, `linkRekaman`, `diperbarui` (waktu server), `diperbaruiOleh` (== uid sendiri).
//  - `meet`: kunci persis `tautan`, `diperbarui` (waktu server), `diperbaruiOleh` (== uid sendiri); pertemuannya harus ada.
// Pemeriksaan isi di sini hanya untuk pesan yang ramah; rules tetap penentu akhir.

/// Pola id pertemuan kanonik untuk dokumen `meet` (fase 1..12 tanpa nol di depan), sama dengan `idPertemuanValid` di rules.
final RegExp _polaIdMeet = RegExp(r'^[A-Za-z0-9]{1,10}_[a-z0-9]{1,12}_([1-9]|1[0-2])$');

/// Pesan galat tautan Meet, atau null bila sah. Dipakai layar untuk pesan di bawah kolom isian.
String? galatTautanMeet(String tautan) {
  final t = tautan.trim();
  if (t.isEmpty) return 'Tautan Meet belum diisi.';
  if (tautanMeetValid(t)) {
    if (meetPunyaRuang(t)) return null;
    return 'Tautan ini belum memuat kode ruangnya. Salin tautan lengkap dari Google Meet atau Zoom, misalnya https://meet.google.com/abc-defg-hij.';
  }
  return 'Tautan harus diawali https:// dan berasal dari Google Meet (meet.google.com) atau Zoom (zoom.us).';
}

/// Pesan galat tautan rekaman, atau null bila sah (kosong boleh). Tautan Meet ditolak dengan pesan tersendiri.
String? galatTautanRekaman(String tautan) {
  final t = tautan.trim();
  if (t.isEmpty) return null;
  if (tautanRekamanValid(t)) {
    return rekamanPunyaBerkas(t) ? null : 'Tautan ini belum menuju satu rekaman. Salin tautan berbagi dari berkas atau videonya.';
  }
  if (tautanMeetValid(t)) {
    return 'Itu tautan rapat, bukan rekaman. Tempel tautan rekaman dari Google Drive, YouTube, atau Zoom (alamat /rec/).';
  }
  return 'Tautan rekaman harus diawali https:// dan berasal dari Google Drive, YouTube, atau rekaman Zoom (alamat /rec/).';
}

/// Pesan bila [tempelan] di kolom Meet memuat kode sandi yang tidak ikut ke [tautan] yang akan disimpan, atau null.
String? galatSandiMeet(String tempelan, String tautan) => kodeSandiTerbuang(tempelan, tautan)
    ? 'Kode sandi di undangan ini tidak ikut di tautannya. Aktifkan kode sandi di tautan undangan Zoom lalu salin lagi, atau sisakan '
          'tautannya saja di sini bila peserta sudah tahu kodenya.'
    : null;

/// Seperti [galatSandiMeet], untuk kolom rekaman.
String? galatSandiRekaman(String tempelan, String tautan) => kodeSandiTerbuang(tempelan, tautan)
    ? 'Kode sandi di tempelan ini tidak ikut tersimpan. Tulis kodenya di Catatan pertemuan, lalu sisakan tautannya saja di sini.'
    : null;

/// Pesan galat catatan pertemuan, atau null bila sah (kosong boleh).
String? galatCatatan(String catatan) {
  final c = catatan.trim();
  if (c.length > Kontrak.batasCatatanPertemuanMaks) return 'Catatan terlalu panjang (maksimal ${Kontrak.batasCatatanPertemuanMaks} karakter).';
  if (!bukanTautanRapat(c)) return 'Catatan tidak boleh memuat tautan rapat. Pasang tautan Meet di kolom Meet.';
  return null;
}

/// Dokumen `meet` lengkap: kunci persis yang diizinkan rules. Dipakai untuk membuat dan mengubah.
Json dokumenMeet({required String tautan, required String uid}) => {
  'tautan': tautan.trim(),
  'diperbarui': FieldValue.serverTimestamp(),
  'diperbaruiOleh': uid,
};

/// Perubahan `pertemuan` oleh fasilitator atau admin: hanya kunci yang diizinkan rules. Kolom yang null tidak ikut ditulis.
Json perubahanPertemuan({String? linkRekaman, String? catatan, required String uid}) => {
  'linkRekaman': ?linkRekaman?.trim(),
  'catatan': ?catatan?.trim(),
  'diperbarui': FieldValue.serverTimestamp(),
  'diperbaruiOleh': uid,
};

GalatBimbel _tolak(String pesan) => GalatBimbel(kode: 'invalid-argument', pesan: pesan);

/// Penulis `pertemuan` dan `meet`. Galat apa pun dibungkus [GalatBimbel] (pesan Indonesia). Dipisahkan dari Firestore
/// supaya layar bisa diuji dengan penulis palsu.
abstract interface class PenulisPertemuan {
  /// Pasang atau ubah tautan Meet: dibuat bila belum ada, diganti bila sudah. Pertemuannya harus ada (diperiksa rules).
  Future<void> simpanMeet({required String programId, required String pertemuanId, required String uid, required String tautan});

  /// Hapus tautan Meet.
  Future<void> hapusMeet({required String programId, required String pertemuanId});

  /// Ubah tautan rekaman (kosong = hapus) dan catatan pertemuan. Yang null dibiarkan: orang lain, atau orang yang sama di perangkat
  /// lain, bisa mengubah kolom itu selagi dialognya terbuka.
  Future<void> simpanRekamanCatatan({
    required String programId,
    required String pertemuanId,
    required String uid,
    String? linkRekaman,
    String? catatan,
  });
}

/// Implementasi Firestore. Jalur dibangun dari [Kontrak] lewat [PelaksanaKueri] (id diperiksa aman).
class PenulisPertemuanFirestore implements PenulisPertemuan {
  PenulisPertemuanFirestore(FirebaseFirestore db) : _kueri = PelaksanaKueri(db);

  final PelaksanaKueri _kueri;

  static String _anak(String koleksi) => '${Kontrak.koleksiProgram}/{pid}/$koleksi';

  DocumentReference<Json> _dokumen(String pid, String koleksi, String id) => _kueri.dokumen(_anak(koleksi), id, {'pid': pid});

  @override
  Future<void> simpanMeet({required String programId, required String pertemuanId, required String uid, required String tautan}) async {
    final galat = galatTautanMeet(tautan);
    if (galat != null) throw _tolak(galat);
    if (!_polaIdMeet.hasMatch(pertemuanId)) throw _tolak('Pertemuan tidak dikenal.');
    try {
      // Langsung ditulis tanpa membaca dulu, supaya `batasiTulis` menghitung seluruh lamanya menunggu di koneksi lambat.
      await batasiTulis(_dokumen(programId, Kontrak.koleksiMeet, pertemuanId).set(dokumenMeet(tautan: tautan, uid: uid)));
    } catch (e, st) {
      Error.throwWithStackTrace(GalatBimbel.dari(e), st);
    }
  }

  @override
  Future<void> hapusMeet({required String programId, required String pertemuanId}) async {
    try {
      await batasiTulis(_dokumen(programId, Kontrak.koleksiMeet, pertemuanId).delete());
    } catch (e, st) {
      Error.throwWithStackTrace(GalatBimbel.dari(e), st);
    }
  }

  @override
  Future<void> simpanRekamanCatatan({
    required String programId,
    required String pertemuanId,
    required String uid,
    String? linkRekaman,
    String? catatan,
  }) async {
    final galat = galatTautanRekaman(linkRekaman ?? '') ?? galatCatatan(catatan ?? '');
    if (galat != null) throw _tolak(galat);
    try {
      await batasiTulis(
        _dokumen(programId, Kontrak.koleksiPertemuan, pertemuanId).update(perubahanPertemuan(linkRekaman: linkRekaman, catatan: catatan, uid: uid)),
      );
    } catch (e, st) {
      Error.throwWithStackTrace(GalatBimbel.dari(e), st);
    }
  }
}

/// Penulis pertemuan untuk layar fasilitator; diganti dengan penulis palsu di tes.
final penulisPertemuanProvider = Provider<PenulisPertemuan>((ref) => PenulisPertemuanFirestore(FirebaseFirestore.instance));
