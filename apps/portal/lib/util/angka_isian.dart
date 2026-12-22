import 'waktu.dart' show formatAngka;

// Isian angka: cara server membacanya (functions/src/penilaian.ts, `keAngka`). Dipakai untuk memeriksa kunci di editor dan
// memberi tahu peserta bagaimana jawabannya terbaca. Aturan di dua tempat ini harus tetap sama.

final RegExp _pecahan = RegExp(r'^([+-]?[\d.,]+)/([+-]?[\d.,]+)$');
final RegExp _bilangan = RegExp(r'^[+-]?(\d+(\.\d*)?|\.\d+)$');
final RegExp _miripRibuan = RegExp(r'^[+-]?[1-9]\d{0,2}(\.\d{3})+$');

/// Angka yang dibaca server dari [s], atau null bila bukan angka. Menerima koma desimal ("2,5"), titik desimal ("2.5"),
/// titik ribuan bersama koma desimal ("1.250,5"), dan pecahan ("3/4").
double? keAngkaIsian(String s) {
  final t = s.trim().replaceAll(RegExp(r'\s+'), '');
  if (t.isEmpty) return null;
  final p = _pecahan.firstMatch(t);
  if (p != null) {
    final a = keAngkaIsian(p.group(1)!);
    final b = keAngkaIsian(p.group(2)!);
    return a == null || b == null || b == 0 ? null : a / b;
  }
  var angka = t;
  if (angka.contains('.') && angka.contains(',')) {
    angka = angka.replaceAll('.', '').replaceFirst(',', '.');
  } else if (angka.contains(',')) {
    angka = angka.replaceFirst(',', '.');
  }
  if (!_bilangan.hasMatch(angka)) return null;
  final hasil = double.tryParse(angka.startsWith('+') ? angka.substring(1) : angka);
  return hasil == null || !hasil.isFinite ? null : hasil;
}

/// "1.250" bisa berarti seribu dua ratus lima puluh, tetapi server membacanya 1,25.
bool miripRibuan(String s) => _miripRibuan.hasMatch(s.trim());

/// Angka dengan koma desimal seperlunya: 1,25 atau 1.250.
String tulisAngkaRingkas(double x) => formatAngka(x, desimal: 4).replaceFirst(RegExp(r',?0+$'), '');

/// Keterangan di bawah isian angka peserta, atau null bila tidak perlu (kosong atau bilangan bulat biasa).
String? keteranganAngka(String s) {
  final t = s.trim();
  if (t.isEmpty || RegExp(r'^[+-]?\d+$').hasMatch(t)) return null;
  final x = keAngkaIsian(t);
  if (x == null) return 'Belum terbaca sebagai angka.';
  if (miripRibuan(t)) return 'Terbaca sebagai ${tulisAngkaRingkas(x)}. Untuk ribuan, tulis tanpa titik: ${t.replaceAll('.', '')}.';
  return 'Terbaca sebagai ${tulisAngkaRingkas(x)}.';
}
