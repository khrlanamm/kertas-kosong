import '../data/model.dart' show Sesi;

/// Urutan peringkat hasil tryout: skor rata-rata menurun (yang belum berskor di akhir), lalu jumlah benar menurun, lalu
/// nama. Dipakai halaman Hasil tryout dan bantuan isi kampanye poin, supaya keduanya memberi peringkat yang sama.
List<Sesi> urutkanSesiTryout(Iterable<Sesi> sesi) => [...sesi]
  ..sort((a, b) {
    final skor = (b.skorRata ?? -1).compareTo(a.skorRata ?? -1);
    if (skor != 0) return skor;
    final benar = b.totalBenar.compareTo(a.totalBenar);
    return benar != 0 ? benar : a.nama.compareTo(b.nama);
  });
