import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../util/template.dart' show idAcak;
import 'galat_bimbel.dart';
import 'tulis_bank.dart' show batasGambarBankByte, jenisGambarBank;

// Gambar penjelas pertanyaan pendaftaran (kontrak A-166): admin mengunggah ke Storage `pertanyaan/{pid}/{berkas}` dan program
// menyimpan URL unduhannya. Berkas lama tidak pernah dihapus dari portal: program yang belum disimpan ulang dan salinan program
// masih menunjuk ke berkas yang sama.

/// Jalur berkas gambar baru: `pertanyaan/{pid}/gambar-{acak}.{ekstensi}`.
String jalurIlustrasi(String pid, String jenis) {
  final ekstensi = switch (jenis) {
    'image/png' => 'png',
    'image/webp' => 'webp',
    _ => 'jpg',
  };
  return 'pertanyaan/$pid/${idAcak('gambar-')}.$ekstensi';
}

/// Pengunggah gambar pertanyaan. Di tes diganti dengan fake yang `implements` kelas ini.
class TulisIlustrasi {
  TulisIlustrasi(this._storage);

  final FirebaseStorage _storage;

  /// Unggah satu gambar (JPEG, PNG, atau WebP di bawah 2 MiB) dan kembalikan URL unduhannya. Galat dibungkus [GalatBimbel].
  Future<String> unggah(String pid, Uint8List data) async {
    final jenis = jenisGambarBank(data);
    if (jenis == null || data.length >= batasGambarBankByte) {
      throw const GalatBimbel(kode: 'invalid-argument', pesan: 'Gambar harus JPEG, PNG, atau WebP dan kurang dari 2 MB.');
    }
    try {
      final ref = _storage.ref(jalurIlustrasi(pid, jenis));
      await ref.putData(data, SettableMetadata(contentType: jenis));
      return await ref.getDownloadURL();
    } catch (e, st) {
      Error.throwWithStackTrace(GalatBimbel.dari(e), st);
    }
  }
}

final tulisIlustrasiProvider = Provider<TulisIlustrasi>((ref) => TulisIlustrasi(FirebaseStorage.instance));
