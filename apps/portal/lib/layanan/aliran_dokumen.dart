import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/model.dart' show Json;

/// Pantau satu dokumen tanpa mengira "belum tersambung" sebagai "tidak ada".
///
/// SDK web tidak menyimpan cache antar kunjungan. Bila sambungan putus saat portal dibuka, setelah sekitar sepuluh detik ia
/// mengirim snapshot kosong bertanda `isFromCache`, walau dokumennya ada di server. Tanpa saringan ini profil lama terbaca
/// sebagai akun baru dan peserta yang sudah diterima terbaca belum terdaftar.
Stream<DocumentSnapshot<Json>> pantauDokumen(DocumentReference<Json> ref) =>
    // includeMetadataChanges: bila dokumennya memang tidak ada, kepastian dari server hanya datang sebagai perubahan metadata.
    // Dengan pilihan bawaan snapshot itu tidak pernah dikirim, dan layar akan memuat selamanya.
    buangKosongDariCache(ref.snapshots(includeMetadataChanges: true));

/// Bagian murni [pantauDokumen]: buang snapshot kosong dari cache, dan ulangan yang isinya sama (perubahan metadata saja).
Stream<DocumentSnapshot<Json>> buangKosongDariCache(Stream<DocumentSnapshot<Json>> sumber) {
  DocumentSnapshot<Json>? lalu;
  return sumber.where((d) {
    if (!d.exists && d.metadata.isFromCache) return false;
    final sebelumnya = lalu;
    lalu = d;
    return sebelumnya == null || sebelumnya.exists != d.exists || !samaIsi(sebelumnya.data(), d.data());
  });
}

/// Pantau satu kueri dengan alasan yang sama seperti [pantauDokumen]: daftar kosong dari cache saat luring bukan "belum ada data".
Stream<QuerySnapshot<Json>> pantauKueri(Query<Json> kueri) => buangDaftarKosongDariCache(kueri.snapshots(includeMetadataChanges: true));

/// Bagian murni [pantauKueri]: buang daftar kosong dari cache, dan ulangan yang isi dan urutannya sama.
Stream<QuerySnapshot<Json>> buangDaftarKosongDariCache(Stream<QuerySnapshot<Json>> sumber) {
  List<QueryDocumentSnapshot<Json>>? lalu;
  return sumber.where((s) {
    final dok = s.docs;
    if (dok.isEmpty && s.metadata.isFromCache) return false;
    final sebelumnya = lalu;
    lalu = dok;
    if (sebelumnya == null || sebelumnya.length != dok.length) return true;
    for (var i = 0; i < dok.length; i++) {
      if (sebelumnya[i].reference.path != dok[i].reference.path || !samaIsi(sebelumnya[i].data(), dok[i].data())) return true;
    }
    return false;
  });
}

/// Dokumen hasil `get()` sebuah kueri. Saat luring SDK web menjawab daftar kosong dari cache, bukan galat; tanpa pemeriksaan
/// ini papan peringkat yang disegarkan di sinyal lemah berubah menjadi "Belum ada peringkat".
List<QueryDocumentSnapshot<Json>> dokumenServer(QuerySnapshot<Json> s) {
  if (s.docs.isEmpty && s.metadata.isFromCache) throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
  return s.docs;
}

/// Kesamaan isi dua nilai Firestore, sampai ke dalam peta dan daftar.
bool samaIsi(Object? a, Object? b) {
  if (a is Map && b is Map) return a.length == b.length && a.keys.every((k) => b.containsKey(k) && samaIsi(a[k], b[k]));
  if (a is List && b is List) return a.length == b.length && Iterable<int>.generate(a.length).every((i) => samaIsi(a[i], b[i]));
  return a == b;
}
