import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/model_alumni.dart';
import '../../data/model.dart' show Json;
import '../batas_tulis.dart';
import 'galat_bimbel.dart';
import 'pelaksana_kueri.dart';
import 'tulis_bank.dart' show jenisGambarBank;

// Tulisan admin untuk direktori Konsultasi Jurusan (kontrak bagian 4.16, A-117). Dokumen `alumni/{id}` ditulis langsung lewat
// rules (hanya admin); foto diunggah ke Storage `alumni/{id}/{berkas}` dan dokumen menyimpan jalur serta URL unduhannya. Kunci
// dokumen yang dikirim PERSIS yang diizinkan firestore.rules; pembangun payload di sini murni dan diuji tersendiri.

/// Semua kunci dokumen `alumni/{id}` (urutan mengikuti rules).
const List<String> kunciDokumenAlumni = [
  'nama',
  'kampus',
  'fakultas',
  'jurusan',
  'prodi',
  'noWa',
  'email',
  'instagram',
  'tiktok',
  'label',
  'konselor',
  'fotoPath',
  'fotoUrl',
  'setuju',
  'setujuOleh',
  'dibuat',
  'diperbarui',
  'diperbaruiOleh',
];

/// Payload murni untuk tiap tulisan alumni. Nilai waktu server berupa [FieldValue].
abstract final class PayloadAlumni {
  /// `create`: semua [kunciDokumenAlumni]. `setuju`, `dibuat`, dan `diperbarui` memakai jam server (rules: `request.time`).
  static Json buat({required IsiAlumni isi, required String uid, FotoAlumni? foto}) => {
    ...isi.keMap(),
    'fotoPath': foto?.path,
    'fotoUrl': foto?.url,
    'setuju': FieldValue.serverTimestamp(),
    'setujuOleh': uid,
    'dibuat': FieldValue.serverTimestamp(),
    'diperbarui': FieldValue.serverTimestamp(),
    'diperbaruiOleh': uid,
  };

  /// `update`: isi dan jejak pengubah. `setuju`, `setujuOleh`, dan `dibuat` tidak dikirim (rules: tidak berubah). [foto] (null:
  /// tanpa foto) hanya dikirim bila [gantiFoto], supaya foto yang baru diganti admin lain tidak kembali ke foto lama.
  static Json ubah({required IsiAlumni isi, required String uid, required bool gantiFoto, FotoAlumni? foto}) => {
    ...isi.keMap(),
    if (gantiFoto) ...{'fotoPath': foto?.path, 'fotoUrl': foto?.url},
    'diperbarui': FieldValue.serverTimestamp(),
    'diperbaruiOleh': uid,
  };
}

/// Jalur berkas foto baru: `alumni/{id}/foto-{waktu}.{ekstensi}`. Nama berkas berubah tiap unggah supaya URL lama tidak
/// tertukar dengan foto baru di cache peramban.
String jalurFotoAlumni(String id, int waktuMs, String jenis) {
  final ekstensi = switch (jenis) {
    'image/png' => 'png',
    'image/webp' => 'webp',
    _ => 'jpg',
  };
  return '${Kontrak.koleksiAlumni}/$id/foto-$waktuMs.$ekstensi';
}

/// Penulis `alumni` dan pengunggah foto `alumni/{id}/`. Galat dibungkus [GalatBimbel] supaya layar menampilkan pesan Indonesia.
/// Di tes diganti dengan fake yang `implements` kelas ini.
class TulisAlumni {
  TulisAlumni(FirebaseFirestore db, this._storage) : _kueri = PelaksanaKueri(db);

  final PelaksanaKueri _kueri;
  final FirebaseStorage _storage;

  DocumentReference<Json> _dok(String id) => _kueri.dokumen(Kontrak.koleksiAlumni, id);

  Future<T> _bungkus<T>(Future<T> Function() kerja) async {
    try {
      return await kerja();
    } catch (e, st) {
      Error.throwWithStackTrace(GalatBimbel.dari(e), st);
    }
  }

  /// Id dokumen baru (otomatis Firestore), dipakai juga untuk jalur foto sebelum dokumennya dibuat.
  String idBaru() => _kueri.koleksi(Kontrak.koleksiAlumni).doc().id;

  /// Unggah foto (JPEG, PNG, atau WebP di bawah 1 MiB) lalu kembalikan jalur dan URL unduhannya.
  Future<FotoAlumni> unggahFoto(String id, Uint8List data) => _bungkus(() async {
    final jenis = jenisGambarBank(data);
    if (jenis == null || data.length >= Kontrak.batasAlumniFotoMaksByte) {
      throw const GalatBimbel(kode: 'invalid-argument', pesan: 'Foto harus JPEG, PNG, atau WebP dan kurang dari 1 MB.');
    }
    final path = jalurFotoAlumni(id, DateTime.now().millisecondsSinceEpoch, jenis);
    final ref = _storage.ref(path);
    await ref.putData(data, SettableMetadata(contentType: jenis));
    return FotoAlumni(path: path, url: await ref.getDownloadURL());
  });

  /// Hapus berkas foto. Berkas yang sudah tidak ada dianggap berhasil.
  Future<void> hapusFoto(String path) => _bungkus(() async {
    try {
      await _storage.ref(path).delete();
    } on FirebaseException catch (e) {
      if (e.code != 'object-not-found') rethrow;
    }
  });

  Future<void> buat(String id, IsiAlumni isi, {required String uid, FotoAlumni? foto}) =>
      _bungkus(() => batasiTulis(_dok(id).set(PayloadAlumni.buat(isi: isi, uid: uid, foto: foto))));

  Future<void> ubah(String id, IsiAlumni isi, {required String uid, required bool gantiFoto, FotoAlumni? foto}) =>
      _bungkus(() => batasiTulis(_dok(id).update(PayloadAlumni.ubah(isi: isi, uid: uid, gantiFoto: gantiFoto, foto: foto))));

  Future<void> hapus(String id) => _bungkus(() => batasiTulis(_dok(id).delete()));
}

/// Penulis direktori alumni. Di-override di tes.
final tulisAlumniProvider = Provider<TulisAlumni>((ref) => TulisAlumni(FirebaseFirestore.instance, FirebaseStorage.instance));

// ---------------------------------------------------------------------------------------------------------------------------
// Alur simpan dan hapus (urutan unggah, tulis dokumen, lalu bersihkan berkas lama). Murni terhadap [TulisAlumni], jadi diuji
// dengan fake.

/// Hasil simpan: [peringatan] terisi bila dokumen tersimpan tetapi berkas foto lama gagal dihapus.
class HasilSimpanAlumni {
  const HasilSimpanAlumni({required this.id, this.peringatan});

  final String id;
  final String? peringatan;
}

const String pesanFotoLamaTertinggal = 'Data tersimpan, tetapi berkas foto lama gagal dihapus dari penyimpanan.';

/// Foto yang dipilih di form: [tetap] memakai foto lama, [hapus] menghapus foto, [baru] mengunggah byte baru.
sealed class PilihanFotoAlumni {
  const PilihanFotoAlumni();
}

class FotoTetap extends PilihanFotoAlumni {
  const FotoTetap();
}

class FotoDihapus extends PilihanFotoAlumni {
  const FotoDihapus();
}

class FotoBaru extends PilihanFotoAlumni {
  const FotoBaru(this.data);

  final Uint8List data;
}

/// Simpan satu alumni. [lama] null berarti tambah baru (persetujuan dicatat saat itu). Urutan:
/// 1. unggah foto baru (bila ada);
/// 2. tulis dokumen; bila ditolak, berkas yang baru diunggah dihapus lagi lalu galat diteruskan. Selama tulisannya hanya tertunda
///    ([tertunda] dipanggil sekali, lihat [tungguTulis]) berkasnya dibiarkan, karena dokumen yang terkirim nanti menunjuk ke sana;
/// 3. hapus berkas foto lama yang diganti atau dibuang; kegagalan di langkah ini hanya menjadi [HasilSimpanAlumni.peringatan].
Future<HasilSimpanAlumni> simpanAlumni(
  TulisAlumni tulis, {
  required String uid,
  required IsiAlumni isi,
  required PilihanFotoAlumni foto,
  Alumni? lama,
  required void Function() tertunda,
  required bool Function() disampaikan,
}) async {
  final id = lama?.id ?? tulis.idBaru();
  final fotoLama = lama != null && lama.berfoto ? FotoAlumni(path: lama.fotoPath!, url: lama.fotoUrl!) : null;
  FotoAlumni? fotoBaru;
  if (foto is FotoBaru) fotoBaru = await tulis.unggahFoto(id, foto.data);
  try {
    await tungguTulis(
      () => lama == null ? tulis.buat(id, isi, uid: uid, foto: fotoBaru) : tulis.ubah(id, isi, uid: uid, gantiFoto: foto is! FotoTetap, foto: fotoBaru),
      tertunda: tertunda,
      disampaikan: disampaikan,
    );
  } catch (_) {
    if (fotoBaru != null) {
      try {
        await tulis.hapusFoto(fotoBaru.path);
      } catch (_) {
        // Berkas yatim; galat utama lebih penting untuk ditampilkan.
      }
    }
    rethrow;
  }
  final dibuang = fotoLama != null && foto is! FotoTetap ? fotoLama : null;
  if (dibuang != null) {
    try {
      await tulis.hapusFoto(dibuang.path);
    } catch (_) {
      return HasilSimpanAlumni(id: id, peringatan: pesanFotoLamaTertinggal);
    }
  }
  return HasilSimpanAlumni(id: id);
}

/// Hapus satu alumni: berkas fotonya dulu, lalu dokumennya. Foto yang belum bisa dihapus membiarkan datanya, supaya bisa dihapus
/// lagi: tanpa dokumen tidak ada yang menunjuk ke fotonya, padahal alamatnya masih bisa dibuka.
Future<void> hapusAlumni(TulisAlumni tulis, Alumni alumni) async {
  final path = alumni.fotoPath;
  if (path != null && path.isNotEmpty) {
    try {
      // Batas ini hanya berhenti menunggu: penghapusannya masih bisa berhasil, jadi pesannya tidak menyebut fotonya masih ada.
      await tulis.hapusFoto(path).timeout(batasTulis);
    } catch (_) {
      throw const GalatBimbel(kode: 'berkas', pesan: 'Penghapusan foto belum selesai. Periksa koneksi, lalu tekan Hapus lagi.');
    }
  }
  await tulis.hapus(alumni.id);
}
