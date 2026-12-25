import '../data/model.dart' show Sesi;

/// Urutan tampil hasil tryout: skor rata-rata menurun (yang belum berskor di akhir), lalu jumlah benar menurun, lalu nama.
/// Nomor peringkatnya dari [peringkatSesiTryout], karena nama hanya mengatur urutan tampil.
List<Sesi> urutkanSesiTryout(Iterable<Sesi> sesi) => [...sesi]
  ..sort((a, b) {
    final skor = (b.skorRata ?? -1).compareTo(a.skorRata ?? -1);
    if (skor != 0) return skor;
    final benar = b.totalBenar.compareTo(a.totalBenar);
    return benar != 0 ? benar : a.nama.compareTo(b.nama);
  });

/// Nomor peringkat tiap butir [terurut]: 1 ditambah banyaknya yang lebih baik. Yang skor rata-rata dan jumlah benarnya sama berbagi
/// nomor (1, 2, 2, 4), seperti papan peringkat poin.
List<int> nomorPeringkat<T>(List<T> terurut, ({num? skorRata, int benar}) Function(T) nilai) {
  final hasil = <int>[];
  for (final (i, x) in terurut.indexed) {
    hasil.add(i > 0 && nilai(terurut[i - 1]) == nilai(x) ? hasil.last : i + 1);
  }
  return hasil;
}

/// [sesi] menurut [urutkanSesiTryout] beserta peringkatnya ([nomorPeringkat]). Dipakai halaman Hasil tryout, bantuan isi kampanye
/// poin, dan tabel peringkat di kabar, supaya ketiganya memberi peringkat yang sama.
List<({int peringkat, Sesi sesi})> peringkatSesiTryout(Iterable<Sesi> sesi) {
  final urut = urutkanSesiTryout(sesi);
  final nomor = nomorPeringkat(urut, (s) => (skorRata: s.skorRata, benar: s.totalBenar));
  return [for (final (i, s) in urut.indexed) (peringkat: nomor[i], sesi: s)];
}

/// [jumlah] teratas dari [terurut] (urut [peringkat]), ditambah semua yang seri dengan orang terakhir yang terambil: siapa yang
/// ikut tidak boleh diputus oleh abjad nama.
List<T> teratasDenganSeri<T>(List<T> terurut, int jumlah, int Function(T) peringkat) {
  if (jumlah < 1) return const [];
  if (terurut.length <= jumlah) return terurut;
  final batas = peringkat(terurut[jumlah - 1]);
  return [
    for (final x in terurut)
      if (peringkat(x) <= batas) x,
  ];
}
