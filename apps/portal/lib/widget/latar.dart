import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Latar bergaris seperti buku tulis, sama dengan bagian hero situs. Garis tipis tiap [jarak] dp di belakang [child].
class LatarGarisBuku extends StatelessWidget {
  const LatarGarisBuku({super.key, required this.child, this.jarak = 36, this.warna, this.tinggi});

  final Widget child;
  final double jarak;

  /// Warna garis; bawaannya tinta300 tembus 22% (lebih samar dari situs karena ada teks di atasnya). Di atas latar gelap, berikan warna terang yang tembus.
  final Color? warna;

  /// Tinggi pita bergaris dari atas; null = seluruh tinggi [child]. Isi pita supaya garis tidak menembus teks di bawahnya.
  final double? tinggi;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _PelukisGarisBuku(jarak: jarak, warna: warna ?? Warna.tinta300.withValues(alpha: 0.22), tinggi: tinggi),
    child: child,
  );
}

class _PelukisGarisBuku extends CustomPainter {
  _PelukisGarisBuku({required this.jarak, required this.warna, required this.tinggi});

  final double jarak;
  final Color warna;
  final double? tinggi;

  @override
  void paint(Canvas canvas, Size size) {
    final kuas = Paint()
      ..color = warna
      ..strokeWidth = 1;
    final batas = tinggi == null || tinggi! > size.height ? size.height : tinggi!;
    for (var y = jarak - 0.5; y < batas; y += jarak) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), kuas);
    }
  }

  @override
  bool shouldRepaint(_PelukisGarisBuku lama) => lama.jarak != jarak || lama.warna != warna || lama.tinggi != tinggi;
}

/// Teks dengan coretan stabilo di belakang bagian bawah tiap barisnya, seperti kata penting di situs. Teksnya tetap
/// `Text` biasa (pencarian teks dan pembaca layar tidak berubah). Jangan dipasang di dalam `IntrinsicHeight` atau
/// `IntrinsicWidth`: ukurannya dihitung dengan `LayoutBuilder`.
class TeksStabilo extends StatelessWidget {
  const TeksStabilo(this.teks, {super.key, this.style, this.textAlign = TextAlign.start, this.maxLines, this.warna = Warna.stabilo});

  final String teks;
  final TextStyle? style;
  final TextAlign textAlign;
  final int? maxLines;
  final Color warna;

  @override
  Widget build(BuildContext context) {
    final gaya = DefaultTextStyle.of(context).style.merge(style);
    final skala = MediaQuery.textScalerOf(context);
    final arah = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, batas) {
        final pelukis = TextPainter(
          text: TextSpan(text: teks, style: gaya),
          textDirection: arah,
          textScaler: skala,
          textAlign: textAlign,
          maxLines: maxLines,
          ellipsis: maxLines == null ? null : '…',
        )..layout(maxWidth: batas.maxWidth.isFinite ? batas.maxWidth : double.infinity);
        final baris = pelukis.computeLineMetrics();
        pelukis.dispose();
        return CustomPaint(
          painter: _PelukisStabilo(baris: baris, warna: warna),
          child: Text(
            teks,
            style: style,
            textAlign: textAlign,
            maxLines: maxLines,
            overflow: maxLines == null ? null : TextOverflow.ellipsis,
          ),
        );
      },
    );
  }
}

class _PelukisStabilo extends CustomPainter {
  _PelukisStabilo({required this.baris, required this.warna});

  final List<LineMetrics> baris;
  final Color warna;

  @override
  void paint(Canvas canvas, Size size) {
    final kuas = Paint()..color = warna;
    for (final b in baris) {
      if (b.width <= 0) continue;
      final atas = b.baseline - b.ascent;
      final tinggi = b.ascent + b.descent;
      // Sama dengan situs: coretan setinggi 42% baris, berada di 88% ke bawah, menjorok 3 dp ke kiri dan kanan.
      final rect = Rect.fromLTWH(b.left - 3, atas + tinggi * 0.51, b.width + 6, tinggi * 0.42);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(2)), kuas);
    }
  }

  @override
  bool shouldRepaint(_PelukisStabilo lama) => lama.warna != warna || lama.baris != baris;
}
