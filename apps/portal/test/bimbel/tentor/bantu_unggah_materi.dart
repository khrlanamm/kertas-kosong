import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:portal/layanan/bimbel/tulis_materi.dart';

import 'bantu_tentor.dart';

// Pembantu tes unggah materi: penyimpan palsu yang meniru aturan pemilik berkas di storage.rules. Dibuat sebagai turunan baru,
// bukan dengan mengubah PenyimpanPalsu yang dipakai bersama tes lain.

/// [PenyimpanPalsu] dengan aturan Storage materi: objek yang sudah ada hanya boleh ditimpa pemilik metadata `pemilik`;
/// penulis lain ditolak dengan galat `unauthorized` (menimpa berkas milik orang lain adalah `update` yang tidak diizinkan).
/// Tidak bisa memeriksa isi Storage sebelum unggah (bukan [PemeriksaBerkasMateri]): penulis hanya tahu dari penolakannya.
class PenyimpanBerpemilik extends PenyimpanPalsu {
  PenyimpanBerpemilik({super.repo});

  /// Dipanggil di awal setiap unggahan, sebelum aturan pemilik diperiksa: tempat tes menaruh berkas lawan di antara
  /// pemeriksaan jalur dan unggahan (balapan sungguhan).
  void Function(String path)? sebelumUnggah;

  /// Pasang berkas yang sudah ada di Storage tanpa dokumen Firestore: berkas sisa materi yang dihapus, atau berkas tab lain.
  void pasangBerkas(String path, {required String uid, List<int> isi = const [9, 9, 9], String tipe = 'application/pdf'}) {
    berkas[path] = Uint8List.fromList(isi);
    metaBerkas[path] = (tipe: tipe, uid: uid);
  }

  @override
  Future<void> unggah(String path, Uint8List data, {required String tipe, required String uid, void Function(double)? kemajuan, TokenBatal? batal}) async {
    sebelumUnggah?.call(path);
    final pemilik = metaBerkas[path]?.uid;
    if (pemilik != null && pemilik != uid) {
      log.add('unggah:$path');
      throw FirebaseException(plugin: 'firebase_storage', code: 'unauthorized');
    }
    return super.unggah(path, data, tipe: tipe, uid: uid, kemajuan: kemajuan, batal: batal);
  }
}

/// [PenyimpanBerpemilik] yang juga bisa memeriksa apakah objek sudah ada ([PemeriksaBerkasMateri], seperti `getMetadata`).
class PenyimpanBerpemilikPemeriksa extends PenyimpanBerpemilik implements PemeriksaBerkasMateri {
  PenyimpanBerpemilikPemeriksa({super.repo});

  /// Jalur yang diperiksa, berurutan.
  final List<String> diperiksa = [];

  /// Dilempar oleh pemeriksaan bila tidak null (mis. jaringan putus).
  Object? galatPeriksa;

  /// Bila diisi, pemeriksaan menunggu sampai selesai (koneksi yang terputus tanpa galat).
  Completer<void>? tahanPeriksa;

  @override
  Future<bool> berkasAda(String path) async {
    diperiksa.add(path);
    if (tahanPeriksa case final t?) await t.future;
    final g = galatPeriksa;
    if (g != null) throw g;
    return berkas.containsKey(path);
  }
}
