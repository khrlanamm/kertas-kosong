import 'package:cloud_firestore/cloud_firestore.dart';

import '../../data/bimbel/kontrak.dart';
import '../../data/bimbel/model_sertifikat.dart';
import 'pelaksana_kueri.dart';

/// Bacaan Firestore sertifikat (kontrak 4.20 dan 4.22, A-153): daftar sertifikat milik sendiri (kueri `sertifikatSaya`,
/// paling banyak 50) dan satu dokumen publik `verifikasi/{kode}` yang boleh dibaca tanpa login. Berdiri sendiri, tidak di
/// `RepoBimbel`, supaya halaman verifikasi tidak memerlukan apa pun selain Firestore dan pengganti repo bimbel di tes tetap
/// sah; tes mengganti `repoSertifikatProvider`.
class RepoSertifikat {
  RepoSertifikat(FirebaseFirestore db) : _kueri = PelaksanaKueri(db);

  final PelaksanaKueri _kueri;

  /// Sertifikat milik [uid], terbaru dulu (menurut waktu dibuat, lalu kode supaya urutannya stabil).
  Stream<List<Sertifikat>> pantauSertifikatSaya(String uid) =>
      _kueri.pantau(Kontrak.kueriSertifikatSaya, Sertifikat.dariDok, nilai: [uid]).map(urutSertifikatTerbaru);

  /// Data verifikasi publik [kode] (bentuk tersimpan 12 karakter); null bila tidak ada.
  Future<Verifikasi?> ambilVerifikasi(String kode) async {
    final d = await _kueri.dokumen(Kontrak.koleksiVerifikasi, kode).get();
    return d.exists ? Verifikasi.dariDok(d) : null;
  }
}

/// Urutkan sertifikat terbaru dulu: tanggal terbit, waktu dibuat, lalu kode.
List<Sertifikat> urutSertifikatTerbaru(List<Sertifikat> daftar) => [...daftar]..sort((a, b) {
  var c = b.terbit.compareTo(a.terbit);
  if (c != 0) return c;
  c = (b.dibuat?.millisecondsSinceEpoch ?? 0).compareTo(a.dibuat?.millisecondsSinceEpoch ?? 0);
  return c != 0 ? c : a.kode.compareTo(b.kode);
});
