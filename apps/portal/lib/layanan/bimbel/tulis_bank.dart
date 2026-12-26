import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/model_bank.dart';
import '../../data/model.dart' show Json, TipeSoal;
import '../../util/template.dart' show idAcak;
import '../batas_tulis.dart';
import 'galat_bimbel.dart';
import 'pelaksana_kueri.dart';

// Tulisan klien untuk bank soal (kontrak bagian 4.14, 4.15, 7 butir 12; A-45, A-46, dan A-173). Isi `bank_soal` ditulis
// langsung oleh tentor (buat, ubah isi, hapus) dan admin (buat, tinjau, ubah isi, hapus draf sendiri); gambar soal diunggah ke
// Storage `bank/{uid}/` milik pengunggah. Kunci dokumen yang dikirim tentor PERSIS yang diizinkan firestore.rules; pembangun
// payload di sini murni dan diuji tersendiri.

/// Awalan jalur Storage gambar soal bank (kontrak bagian 4.15): `bank/{uid}/{berkas}`.
const String awalanStorageBank = 'bank';

/// Gambar soal harus lebih kecil dari 2 MiB (tepat 2 MiB ditolak rules).
const int batasGambarBankByte = 2 * 1024 * 1024;

/// Kunci yang boleh dikirim tentor saat membuat butir (urutan mengikuti rules).
const List<String> kunciBuatBank = [
  'mapel',
  'programId',
  'penulisUid',
  'penulisNama',
  'tipe',
  'teks',
  'opsi',
  'pernyataan',
  'labelBs',
  'kunci',
  'pembahasan',
  'stimulus',
  'kelompok',
  'tingkat',
  'status',
  'dibuat',
  'diperbarui',
];

/// Kunci yang boleh diubah tentor pada butir yang sudah ada.
const List<String> kunciUbahBank = [
  'tipe',
  'teks',
  'opsi',
  'pernyataan',
  'labelBs',
  'kunci',
  'pembahasan',
  'stimulus',
  'kelompok',
  'tingkat',
  'status',
  'diperbarui',
];

/// Jenis gambar dari byte awal berkas: `image/jpeg`, `image/png`, `image/webp`, atau null bila bukan salah satunya.
String? jenisGambarBank(Uint8List d) {
  if (d.length >= 3 && d[0] == 0xFF && d[1] == 0xD8 && d[2] == 0xFF) return 'image/jpeg';
  if (d.length >= 8 && d[0] == 0x89 && d[1] == 0x50 && d[2] == 0x4E && d[3] == 0x47 && d[4] == 0x0D && d[5] == 0x0A && d[6] == 0x1A && d[7] == 0x0A) {
    return 'image/png';
  }
  if (d.length >= 12 &&
      d[0] == 0x52 && d[1] == 0x49 && d[2] == 0x46 && d[3] == 0x46 && // RIFF
      d[8] == 0x57 && d[9] == 0x45 && d[10] == 0x42 && d[11] == 0x50) {
    return 'image/webp';
  }
  return null;
}

/// Pesan galat bila berkas tidak boleh diunggah sebagai gambar soal bank, atau null bila sah. Rules Storage: jpeg, png, atau
/// webp dan kurang dari 2 MiB; tipe sebenarnya diperiksa dari byte awal (rules hanya melihat `contentType` yang diklaim). Akhiran
/// namanya hanya memilih kalimat penolakannya: JPEG dari Windows kadang bernama `.jfif`.
String? periksaGambarBank(String nama, String? ekstensi, Uint8List data) {
  if (data.isEmpty) return 'Berkas gambar kosong.';
  if (jenisGambarBank(data) == null) {
    final e = (ekstensi ?? nama.split('.').last).toLowerCase().replaceFirst('.', '');
    return const {'jpg', 'jpeg', 'png', 'webp'}.contains(e)
        ? 'Isi berkas bukan gambar JPEG, PNG, atau WebP yang sah.'
        : 'Gambar harus berformat JPEG, PNG, atau WebP.';
  }
  if (data.length >= batasGambarBankByte) return 'Ukuran gambar harus kurang dari 2 MB.';
  return null;
}

/// Nama gambar soal di Storage: waktu, id acak, dan akhiran menurut [tipe] isinya ([jenisGambarBank]). Nama berkas penggunanya tidak
/// dipakai: penyalin soal di server menolak nama yang sangat panjang atau memuat dua titik berurutan.
String namaGambarSoal(String tipe) =>
    '${DateTime.now().millisecondsSinceEpoch}-${idAcak()}.${tipe == 'image/jpeg' ? 'jpg' : tipe.split('/').last}';

/// Pesan galat bila isi butir melebihi batas kontrak (bagian 7 butir 12 dan skema), atau null. Hanya batas panjang dan jumlah;
/// kelengkapan soal diperiksa terpisah (`SoalBank.periksa`).
String? periksaBatasBank(SoalBank b) {
  final s = b.soal;
  if (s.teks.length > Kontrak.batasBankTeksMaks) return 'Teks soal terlalu panjang (maksimal ${Kontrak.batasBankTeksMaks} karakter).';
  if (s.pembahasan.length > Kontrak.batasBankPembahasanMaks) {
    return 'Pembahasan terlalu panjang (maksimal ${Kontrak.batasBankPembahasanMaks} karakter).';
  }
  if (s.opsi.any((o) => o.teks.length > Kontrak.batasBankOpsiMaks) || s.pernyataan.any((o) => o.teks.length > Kontrak.batasBankOpsiMaks)) {
    return 'Ada pilihan atau pernyataan yang terlalu panjang (maksimal ${Kontrak.batasBankOpsiMaks} karakter).';
  }
  // Batas jumlah dan panjang berikut sama dengan butirSoalSah, kunciSoalSah, dan labelBs di firestore.rules (A-222).
  if (s.opsi.length > 20 || s.pernyataan.length > 20) return 'Paling banyak 20 pilihan atau pernyataan.';
  final jawaban = s.kunciIsian.jawaban;
  if (jawaban.length > 20 || jawaban.any((j) => j.length > 100)) {
    return 'Jawaban yang diterima paling banyak 20 baris, masing-masing paling panjang 100 karakter.';
  }
  if (s.labelBs.any((l) => l.length > 50)) return 'Label kolom terlalu panjang (maksimal 50 karakter).';
  final st = b.stimulus;
  if (st != null) {
    if (st.judul.length > 200) return 'Judul bacaan terlalu panjang (maksimal 200 karakter).';
    if (st.teks.length > Kontrak.batasBankTeksMaks) return 'Isi bacaan terlalu panjang (maksimal ${Kontrak.batasBankTeksMaks} karakter).';
  }
  if (b.kelompok.length > 100) return 'Nama kelompok terlalu panjang (maksimal 100 karakter).';
  if (b.tingkat.length > 50) return 'Tingkat kesulitan terlalu panjang (maksimal 50 karakter).';
  return null;
}

/// Pemeriksaan sebelum simpan. [lengkap] true (ajukan, setujui, atau ubah isi oleh admin) mewajibkan soal lengkap; false (draf) hanya
/// mewajibkan teks soal, supaya penulis bisa menyimpan pekerjaan setengah jadi.
String? periksaSebelumSimpanBank(SoalBank b, {required bool lengkap}) {
  if (lengkap) {
    final m = b.periksa();
    if (m != null) return m;
  } else if (b.soal.teks.trim().isEmpty) {
    return 'Teks soal masih kosong.';
  }
  return periksaBatasBank(b);
}

/// Kunci jawaban untuk dokumen. Pilihan ganda tanpa kunci disimpan sebagai teks kosong (rules mewajibkan `kunci` bertipe teks).
Object? _kunciDokumen(SoalBank b) => b.soal.tipe == TipeSoal.pg ? (b.soal.kunciPg ?? '') : b.soal.kunci;

/// Kolom isi (kontrak bagian 4.14) tanpa kolom khusus pengelola.
Json _isi(SoalBank b) {
  final s = b.soal;
  return {
    'tipe': s.tipe.name,
    'teks': s.teks,
    'opsi': s.tipe == TipeSoal.pg || s.tipe == TipeSoal.pgk ? [for (final o in s.opsi) o.keMap()] : <Json>[],
    'pernyataan': s.tipe == TipeSoal.bs ? [for (final o in s.pernyataan) o.keMap()] : <Json>[],
    'labelBs': s.tipe == TipeSoal.bs ? s.labelBs : <String>[],
    'kunci': _kunciDokumen(b),
    'pembahasan': s.pembahasan,
    'stimulus': b.stimulus?.keMap(),
    'kelompok': b.kelompok,
    'tingkat': b.tingkat,
  };
}

/// Nama dan isi butir yang dikirim: payload murni untuk tiap tulisan. Nilai waktu server berupa [FieldValue].
abstract final class PayloadBank {
  /// `create`. Tentor: persis [kunciBuatBank], tanpa `catatanAdmin`, `ditinjauOleh`, `ditinjauPada`, `dipakaiDi`. Admin:
  /// [programId] null, dan boleh langsung `disetujui`; jejak peninjau ([setujui]) ikut dalam tulisan yang sama.
  static Json buat({
    required String uid,
    required String nama,
    required String? programId,
    required String mapel,
    required SoalBank isi,
    required StatusBank status,
  }) => {
    'mapel': mapel,
    'programId': programId,
    'penulisUid': uid,
    'penulisNama': nama.length > 100 ? nama.substring(0, 100) : nama,
    ..._isi(isi),
    'status': status.nilai,
    'dibuat': FieldValue.serverTimestamp(),
    'diperbarui': FieldValue.serverTimestamp(),
    if (status == StatusBank.disetujui) ...setujui(uid),
  };

  /// `update` oleh tentor: persis [kunciUbahBank]; `mapel` dan `programId` tidak dikirim.
  static Json ubahPenulis(SoalBank isi, StatusBank status) => {..._isi(isi), 'status': status.nilai, 'diperbarui': FieldValue.serverTimestamp()};

  /// Admin mengubah isi tanpa mengubah status, atau sekaligus menyetujui bila [disetujuiOleh] (uid admin) diberikan.
  static Json ubahAdmin(SoalBank isi, {String? disetujuiOleh}) => {
    ..._isi(isi),
    'diperbarui': FieldValue.serverTimestamp(),
    if (disetujuiOleh != null) ...setujui(disetujuiOleh),
  };

  /// Admin menyetujui; catatan revisi lama dikosongkan supaya tidak menempel pada butir yang sudah disetujui.
  static Json setujui(String uidAdmin) => {
    'status': StatusBank.disetujui.nilai,
    'catatanAdmin': '',
    'ditinjauOleh': uidAdmin,
    'ditinjauPada': FieldValue.serverTimestamp(),
    'diperbarui': FieldValue.serverTimestamp(),
  };

  /// Admin meminta revisi dengan [catatan] (wajib, maksimal `Kontrak.batasCatatanAdminMaks`).
  static Json mintaRevisi(String uidAdmin, String catatan) => {
    'status': StatusBank.perluRevisi.nilai,
    'catatanAdmin': catatan,
    'ditinjauOleh': uidAdmin,
    'ditinjauPada': FieldValue.serverTimestamp(),
    'diperbarui': FieldValue.serverTimestamp(),
  };

  /// Admin menarik butir kembali ke antrean.
  static Json kembalikanKeDiajukan() => {'status': StatusBank.diajukan.nilai, 'diperbarui': FieldValue.serverTimestamp()};
}

/// Penulis `bank_soal` dan pengunggah gambar `bank/{uid}/`. Galat dibungkus [GalatBimbel] supaya layar menampilkan pesan Indonesia.
class TulisBank {
  TulisBank(FirebaseFirestore db, this._storage) : _kueri = PelaksanaKueri(db);

  final PelaksanaKueri _kueri;
  final FirebaseStorage _storage;

  DocumentReference<Json> _dok(String id) => _kueri.dokumen(Kontrak.koleksiBankSoal, id);

  Future<T> _bungkus<T>(Future<T> Function() kerja) async {
    try {
      return await kerja();
    } catch (e, st) {
      Error.throwWithStackTrace(GalatBimbel.dari(e), st);
    }
  }

  /// Buat butir baru oleh tentor atau admin ([PayloadBank.buat]); mengembalikan id dokumennya.
  Future<String> buat({
    required String uid,
    required String nama,
    required String? programId,
    required String mapel,
    required SoalBank isi,
    required StatusBank status,
  }) => _bungkus(() {
    final ref = _kueri.koleksi(Kontrak.koleksiBankSoal).doc();
    final data = PayloadBank.buat(uid: uid, nama: nama, programId: programId, mapel: mapel, isi: isi, status: status);
    return batasiTulis(ref.set(data).then((_) => ref.id));
  });

  /// Tentor menyimpan isi butir miliknya (draf atau perlu revisi) sebagai [status] `draf` atau `diajukan`.
  Future<void> ubahPenulis(String id, SoalBank isi, StatusBank status) =>
      _bungkus(() => batasiTulis(_dok(id).update(PayloadBank.ubahPenulis(isi, status))));

  /// Tentor menghapus butir miliknya (draf atau perlu revisi); admin menghapus draf buatan admin.
  Future<void> hapus(String id) => _bungkus(() => batasiTulis(_dok(id).delete()));

  /// Unggah gambar soal ke `bank/{uid}/` ([namaGambarSoal]) dan kembalikan URL unduhannya. Tipe konten diambil dari byte awal.
  Future<String> unggahGambar(String uid, Uint8List data) => _bungkus(() async {
    final jenis = jenisGambarBank(data);
    if (jenis == null || data.length >= batasGambarBankByte) {
      throw const GalatBimbel(kode: 'invalid-argument', pesan: 'Gambar harus JPEG, PNG, atau WebP dan kurang dari 2 MB.');
    }
    final ref = _storage.ref('$awalanStorageBank/$uid/${namaGambarSoal(jenis)}');
    try {
      await ref.putData(data, SettableMetadata(contentType: jenis));
    } on FirebaseException catch (e, jejak) {
      if (e.code != 'unauthorized') rethrow;
      // Gambar yang sampai tetapi jawabannya hilang di jalan dikirim ulang oleh SDK, lalu ditolak karena namanya sudah terisi
      // (rules, A-222). Folder ini milik pengunggah dan namanya acak, jadi berkas yang ada di sana pasti kiriman ini.
      try {
        return await ref.getDownloadURL();
      } catch (_) {
        Error.throwWithStackTrace(e, jejak);
      }
    }
    return ref.getDownloadURL();
  });

  /// Admin menyimpan perubahan isi; [disetujuiOleh] sekaligus menyetujui.
  Future<void> ubahAdmin(String id, SoalBank isi, {String? disetujuiOleh}) =>
      _bungkus(() => batasiTulis(_dok(id).update(PayloadBank.ubahAdmin(isi, disetujuiOleh: disetujuiOleh))));

  Future<void> setujui(String id, String uidAdmin) => _bungkus(() => batasiTulis(_dok(id).update(PayloadBank.setujui(uidAdmin))));

  Future<void> mintaRevisi(String id, String uidAdmin, String catatan) {
    final c = catatan.trim();
    if (c.isEmpty) {
      return Future.error(const GalatBimbel(kode: 'invalid-argument', pesan: 'Catatan revisi wajib diisi.'));
    }
    if (c.length > Kontrak.batasCatatanAdminMaks) {
      return Future.error(GalatBimbel(kode: 'invalid-argument', pesan: 'Catatan terlalu panjang (maksimal ${Kontrak.batasCatatanAdminMaks} karakter).'));
    }
    return _bungkus(() => batasiTulis(_dok(id).update(PayloadBank.mintaRevisi(uidAdmin, c))));
  }

  Future<void> kembalikanKeDiajukan(String id) => _bungkus(() => batasiTulis(_dok(id).update(PayloadBank.kembalikanKeDiajukan())));
}

/// Penulis bank soal. Di-override di tes dengan fake dari test/bimbel/banksoal.
final tulisBankProvider = Provider<TulisBank>((ref) => TulisBank(FirebaseFirestore.instance, FirebaseStorage.instance));
