import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Huruf "G" Google empat warna untuk tombol "Masuk dengan Google", digambar dengan busur supaya tanpa gambar dan tanpa
/// paket tambahan. Hanya hiasan: nama tombolnya sudah dibacakan dari labelnya.
class IkonGoogle extends StatelessWidget {
  const IkonGoogle({super.key, this.ukuran = 18});

  final double ukuran;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: ukuran,
      child: const CustomPaint(painter: _PelukisG()),
    ),
  );
}

class _PelukisG extends CustomPainter {
  const _PelukisG();

  static const _biru = Color(0xFF4285F4);
  static const _merah = Color(0xFFEA4335);
  static const _kuning = Color(0xFFFBBC05);
  static const _hijau = Color(0xFF34A853);

  /// Derajat ke radian. Sudut 0 di arah jam 3 dan bertambah searah jarum jam (sumbu y layar mengarah ke bawah).
  static double _rad(double derajat) => derajat * math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final sisi = math.min(size.width, size.height);
    final tebal = sisi * 0.2;
    final pusat = size.center(Offset.zero);
    final jari = (sisi - tebal) / 2;
    final kotak = Rect.fromCircle(center: pusat, radius: jari);
    Paint kuas(Color warna) => Paint()
      ..color = warna
      ..style = PaintingStyle.stroke
      ..strokeWidth = tebal;

    // Lingkaran terbuka di kanan atas: biru di kanan bawah, hijau di bawah, kuning di kiri, merah di atas.
    canvas
      ..drawArc(kotak, _rad(0), _rad(45), false, kuas(_biru))
      ..drawArc(kotak, _rad(45), _rad(100), false, kuas(_hijau))
      ..drawArc(kotak, _rad(145), _rad(70), false, kuas(_kuning))
      ..drawArc(kotak, _rad(215), _rad(103), false, kuas(_merah))
      // Palang biru dari tengah ke tepi kanan.
      ..drawRect(Rect.fromLTRB(pusat.dx, pusat.dy - tebal / 2, pusat.dx + jari + tebal / 2, pusat.dy + tebal / 2), Paint()..color = _biru);
  }

  @override
  bool shouldRepaint(_PelukisG lama) => false;
}
