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

/// [sesi] menurut [urutkanSesiTryout] beserta peringkatnya: 1 ditambah banyaknya yang lebih baik. Yang skor rata-rata dan jumlah
/// benarnya sama berbagi peringkat (1, 2, 2, 4), seperti papan peringkat poin. Dipakai halaman Hasil tryout, bantuan isi
/// kampanye poin, dan tabel peringkat di kabar, supaya ketiganya memberi peringkat yang sama.
List<({int peringkat, Sesi sesi})> peringkatSesiTryout(Iterable<Sesi> sesi) {
  final hasil = <({int peringkat, Sesi sesi})>[];
  for (final (i, s) in urutkanSesiTryout(sesi).indexed) {
    final lalu = hasil.lastOrNull;
    final seri = lalu != null && lalu.sesi.skorRata == s.skorRata && lalu.sesi.totalBenar == s.totalBenar;
    hasil.add((peringkat: seri ? lalu.peringkat : i + 1, sesi: s));
  }
  return hasil;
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
