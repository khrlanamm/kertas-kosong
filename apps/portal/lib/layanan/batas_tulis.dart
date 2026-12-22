import 'bimbel/galat_bimbel.dart';

/// Berapa lama layar menunggu satu tulisan Firestore.
const Duration batasTulis = Duration(seconds: 12);

/// Tulisan sudah diantre, tetapi server belum menjawab dalam [batasTulis].
const GalatBimbel galatTulisTertunda = GalatBimbel(
  kode: 'tertunda',
  pesan: 'Koneksi terputus. Perubahan ini terkirim sendiri setelah tersambung lagi. Jangan simpan ulang dan jangan tutup tab ini.',
);

/// Batasi lama menunggu [tulisan]. SDK web tidak pernah menggagalkan tulisan saat luring: `set()` dan `update()` menunggu
/// sampai tersambung, sehingga dialog yang mematikan tombolnya selama menyimpan terkunci tanpa jalan keluar. Tulisannya sendiri
/// tidak dibatalkan (tetap di antrean SDK), jadi pesannya melarang menyimpan ulang: itu membuat dokumen ganda.
Future<T> batasiTulis<T>(Future<T> tulisan) => tulisan.timeout(batasTulis, onTimeout: () => throw galatTulisTertunda);
