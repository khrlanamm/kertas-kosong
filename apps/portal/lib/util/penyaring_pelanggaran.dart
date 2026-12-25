/// Menyatukan kejadian pengawasan yang datang beruntun, supaya satu perbuatan dicatat satu kali. Pindah tab, kehilangan jendela, dan
/// keluar dari layar penuh sering tiba bersamaan, dan satu tekanan tombol bisa mengirim beberapa kejadian.
class PenyaringPelanggaran {
  PenyaringPelanggaran({this.jeda = const Duration(milliseconds: 1500)});

  final Duration jeda;

  /// Kapan tiap kelompok terakhir dicatat.
  final Map<String, DateTime> _terakhir = {};

  static const Set<String> _meninggalkanSoal = {'keluarTab', 'keluarJendela', 'keluarLayarPenuh'};

  /// Benar bila kejadian [jenis] pada [sekarang] perlu dicatat. Yang tidak dicatat tidak memperpanjang [jeda].
  bool catat(String jenis, DateTime sekarang) {
    final kelompok = _meninggalkanSoal.contains(jenis) ? 'fokus' : jenis;
    if (_terakhir[kelompok] case final lalu?) {
      final lewat = sekarang.difference(lalu);
      // Selisih negatif berarti jam perangkat dimundurkan, bukan kejadian yang beruntun.
      if (!lewat.isNegative && lewat < jeda) return false;
    }
    _terakhir[kelompok] = sekarang;
    return true;
  }
}
