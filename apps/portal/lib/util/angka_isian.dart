// Isian angka: kembaran `bacaAngka` di functions/src/penilaian.ts (aturan isian 2, A-221). Dipakai untuk memeriksa kunci di editor
// dan memberi tahu peserta bagaimana jawabannya terbaca. Vektor uji kedua bahasa satu berkas:
// functions/test/fixtures/bimbel/vektor-isian.json.

const int _isianMaks = 200;
final RegExp _takTerlihat = RegExp('[\u00AD\u200B-\u200D\u2060\uFEFF]');
final RegExp _hubung = RegExp('[\u2010-\u2015\u2212\uFE58\uFE63\uFF0D]');
final RegExp _bertanda = RegExp(r'^([+-]?) ?(.+)$');
final RegExp _bulat = RegExp(r'^\d+$');
final RegExp _duaArti = RegExp(r'^[1-9]\d{0,2}\.\d{3}$');
final RegExp _ribuan = RegExp(r'^[1-9]\d{0,2}((\.\d{3})+|( \d{3})+)(,\d+)?$');
final RegExp _desimal = RegExp(r'^\d*[.,]\d+$');
final RegExp _campuran = RegExp(r'^([+-]?) ?(\d+) (\d+)/(\d+)$');

/// Satu bilangan tanpa garis miring.
List<double> _bacaBilangan(String s) {
  final m = _bertanda.firstMatch(s);
  if (m == null) return const [];
  final t = m[2]!;
  double nilai(String x) => (m[1] == '-' ? -1 : 1) * double.parse(x);
  if (_bulat.hasMatch(t)) return [nilai(t)];
  // Titik dengan tepat tiga angka di belakangnya bisa berarti ribuan atau desimal.
  if (_duaArti.hasMatch(t)) return [nilai(t.replaceFirst('.', '')), nilai(t)];
  if (_ribuan.hasMatch(t)) return [nilai(t.replaceAll(RegExp('[ .]'), '').replaceFirst(',', '.'))];
  if (_desimal.hasMatch(t)) return [nilai(t.replaceFirst(',', '.'))];
  return const [];
}

/// Semua angka yang mungkin dimaksud [s] saat dinilai: tidak ada bila tidak terbaca, dua untuk "1.250" (1250 atau 1,25), satu untuk
/// selebihnya.
List<double> bacaAngkaIsian(String s) {
  if (s.length > _isianMaks) return const [];
  final t = s
      .replaceAll(_takTerlihat, '')
      .replaceAll(_hubung, '-')
      // Papan ketik ponsel mengganti tiga titik dengan satu tanda.
      .replaceAll('\u2026', '...')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAllMapped(RegExp(r' ?([/.,]) ?'), (m) => m[1]!)
      // Desimal yang tidak berhenti biasa ditulis "0,333...".
      .replaceFirstMapped(RegExp(r'([.,]\d+)\.{2,}$'), (m) => m[1]!)
      .replaceFirst(RegExp(r'[.,]$'), '');
  final campuran = _campuran.firstMatch(t);
  if (campuran != null) {
    final [bulat, atas, bawah] = [for (var i = 2; i <= 4; i++) double.parse(campuran[i]!)];
    return bawah > 0 && atas < bawah ? [(campuran[1] == '-' ? -1 : 1) * (bulat + atas / bawah)] : const [];
  }
  final bagian = t.split('/');
  if (bagian.length > 2) return const [];
  final atas = _bacaBilangan(bagian[0]);
  if (bagian.length == 1) return atas;
  final bawah = _bacaBilangan(bagian[1]);
  if (atas.isEmpty || bawah.isEmpty) return const [];
  // "2.500/1.250" ditulis dengan satu cara: kedua sisinya ribuan, atau kedua sisinya desimal. Hasil baginya sama, jadi cukup dihitung
  // sekali; pembulatan membuat hasil keduanya bisa berbeda di angka terakhir.
  final cara = atas.length == bawah.length ? 1 : 2;
  double ambil(List<double> x, int i) => x[i < x.length ? i : 0];
  return {
    for (var i = 0; i < cara; i++)
      if (ambil(bawah, i) != 0) ambil(atas, i) / ambil(bawah, i),
  }.toList();
}

/// [s] terisi tetapi tidak terbaca sebagai angka, jadi pasti dinilai salah.
bool bukanAngka(String s) => s.trim().isNotEmpty && bacaAngkaIsian(s).isEmpty;

/// Angka dengan koma desimal seperlunya dan tanpa titik ribuan: 1,25 atau 1250. Paling banyak 10 desimal dan 15 angka penting;
/// selebihnya hanya sisa pembulatan.
String tulisAngkaRingkas(double x) {
  final digitBulat = x.abs().toStringAsFixed(0).length;
  final s = x.toStringAsFixed((15 - digitBulat).clamp(0, 10));
  return s.replaceFirstMapped(RegExp(r'\.(\d*?)0*$'), (m) => m[1]!.isEmpty ? '' : ',${m[1]}');
}

/// Bacaan [s] untuk layar: "3,5", "1250 atau 1,25", atau "sekitar 0,4286" untuk pecahan yang desimalnya panjang.
String tulisBacaan(String s) {
  final x = bacaAngkaIsian(s);
  final kira = s.contains('/') && x.any((v) => tulisAngkaRingkas(v).contains(RegExp(r',\d{7}')));
  double bulatkan(double v) => double.parse(v.abs() < 1 ? v.toStringAsPrecision(4) : v.toStringAsFixed(4));
  return '${kira ? 'sekitar ' : ''}${x.map((v) => tulisAngkaRingkas(kira ? bulatkan(v) : v)).join(' atau ')}';
}

/// Keterangan di bawah isian angka peserta, atau null bila tidak perlu (kosong atau bilangan bulat biasa).
String? keteranganAngka(String s) {
  final t = s.trim();
  if (t.isEmpty || RegExp(r'^[+-]?\d+$').hasMatch(t)) return null;
  return switch (bacaAngkaIsian(t).length) {
    0 => 'Belum terbaca sebagai angka. Tulis angkanya saja, misalnya 12, 2,5, 3/4, atau 3 1/2.',
    1 => 'Terbaca sebagai ${tulisBacaan(t)}.',
    _ => 'Terbaca sebagai ${tulisBacaan(t)}. Keduanya diperiksa saat dinilai.',
  };
}
