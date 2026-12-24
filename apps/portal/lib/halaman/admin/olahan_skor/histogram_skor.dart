import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../data/olahan_skor.dart';
import '../../../tema.dart';

/// Rentang skor kotak ke-[i]: "200-249", dan kotak terakhir "950-1000".
String rentangKotak(int i, {String pemisah = '-'}) {
  final awal = RingkasanSkor.skalaMin + i * RingkasanSkor.lebarKotak;
  final akhir = i == RingkasanSkor.jumlahKotak - 1 ? RingkasanSkor.skalaMaks : awal + RingkasanSkor.lebarKotak - 1;
  return '$awal$pemisah$akhir';
}

/// Grafik batang sebaran skor: 16 kotak selebar 50 poin. Jumlah tiap kotak muncul saat batangnya diketuk atau ditunjuk; pembaca
/// layar mendapat semua jumlahnya sekaligus.
class HistogramSkor extends StatefulWidget {
  const HistogramSkor({super.key, required this.judul, required this.kotak});

  /// Awal teks untuk pembaca layar, mis. "Sebaran skor rata-rata".
  final String judul;
  final List<int> kotak;

  @override
  State<HistogramSkor> createState() => _HistogramSkorState();
}

class _HistogramSkorState extends State<HistogramSkor> {
  static const double _lebarMaks = 480;

  int? _pilih;

  void _ubah(int? i) {
    if (i != _pilih) setState(() => _pilih = i);
  }

  String get _alternatif {
    final isi = [
      for (final (i, n) in widget.kotak.indexed)
        if (n > 0) 'skor ${rentangKotak(i, pemisah: ' sampai ')}: $n peserta',
    ];
    return '${widget.judul}. ${isi.isEmpty ? 'Belum ada peserta.' : '${isi.join(', ')}.'}';
  }

  @override
  Widget build(BuildContext context) {
    final gaya = (Theme.of(context).textTheme.bodySmall ?? const TextStyle()).copyWith(
      color: Warna.teksRedup,
      fontFeatures: const [FontFeature.tabularFigures(), ...fiturTeks],
    );
    final skala = MediaQuery.textScalerOf(context);
    final pilih = _pilih;
    return Semantics(
      container: true,
      image: true,
      label: _alternatif,
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _lebarMaks),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pilih == null ? 'Ketuk satu batang untuk melihat jumlahnya.' : 'Skor ${rentangKotak(pilih)}: ${widget.kotak[pilih]} peserta',
                style: pilih == null ? gaya : gaya.copyWith(color: Warna.tinta950, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: Jarak.s2),
              Text('Jumlah peserta', style: gaya),
              LayoutBuilder(
                builder: (context, batas) {
                  final tata = _TataGrafik(lebar: batas.maxWidth, kotak: widget.kotak, gaya: gaya, skala: skala);
                  return MouseRegion(
                    onHover: (e) => _ubah(tata.kotakDi(e.localPosition.dx)),
                    onExit: (_) => _ubah(null),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (e) => _ubah(tata.kotakDi(e.localPosition.dx)),
                      child: CustomPaint(size: Size(batas.maxWidth, tata.tinggi), painter: _PelukisHistogram(tata, pilih)),
                    ),
                  );
                },
              ),
              Center(child: Text('Skor', style: gaya)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ukuran bagian-bagian grafik untuk satu lebar dan skala teks. Dipakai pelukis dan pembaca ketukan, supaya keduanya sepakat.
class _TataGrafik {
  _TataGrafik({required this.lebar, required this.kotak, required this.gaya, required this.skala}) {
    final terbanyak = kotak.fold(0, math.max);
    langkah = _langkahBulat(terbanyak);
    puncak = math.max(1, (terbanyak / langkah).ceil()) * langkah;
    final angkaY = ukur('$puncak');
    final angkaX = ukur('${RingkasanSkor.skalaMaks}');
    kiri = math.max(angkaY.width + Jarak.s2, angkaX.width / 2);
    kanan = lebar - angkaX.width / 2;
    // Ruang untuk angka di atas batang tertinggi.
    atas = angkaX.height + 2;
    bawah = atas + _tinggiBatang;
    tinggi = bawah + Jarak.s1 + angkaX.height;
    // Angka di sumbu skor dijarangkan sampai tidak saling menempel (layar sempit, teks besar).
    jarakAngkaX = const [2, 4, 8].firstWhere((n) => n * lebarKotak >= angkaX.width + Jarak.s2, orElse: () => RingkasanSkor.jumlahKotak);
  }

  static const double _tinggiBatang = 120;

  final double lebar;
  final List<int> kotak;
  final TextStyle gaya;
  final TextScaler skala;

  /// Jarak garis bantu dan nilai teratas sumbu jumlah.
  late final int langkah;
  late final int puncak;
  late final double kiri;
  late final double kanan;
  late final double atas;
  late final double bawah;
  late final double tinggi;
  late final int jarakAngkaX;

  double get lebarKotak => math.max(0, kanan - kiri) / RingkasanSkor.jumlahKotak;

  int kotakDi(double x) => lebarKotak == 0 ? 0 : ((x - kiri) / lebarKotak).floor().clamp(0, RingkasanSkor.jumlahKotak - 1);

  double y(num jumlah) => bawah - _tinggiBatang * jumlah / puncak;

  /// Langkah bulat (1, 2, 5, 10, ...) yang memberi paling banyak tiga garis bantu.
  static int _langkahBulat(int terbanyak) {
    for (var puluh = 1; ; puluh *= 10) {
      for (final n in [1, 2, 5]) {
        if (n * puluh * 3 >= terbanyak) return n * puluh;
      }
    }
  }

  Size ukur(String teks) {
    final p = _pelukisTeks(teks);
    final ukuran = p.size;
    p.dispose();
    return ukuran;
  }

  TextPainter _pelukisTeks(String teks, [TextStyle? lain]) =>
      TextPainter(text: TextSpan(text: teks, style: lain ?? gaya), textDirection: TextDirection.ltr, textScaler: skala, maxLines: 1)..layout();

  /// Tulis [teks]; [jangkar] menentukan bagian teks yang menempel di [titik].
  void tulis(Canvas kanvas, String teks, Offset titik, Alignment jangkar, [TextStyle? lain]) {
    final p = _pelukisTeks(teks, lain);
    p.paint(kanvas, titik - jangkar.alongSize(p.size));
    p.dispose();
  }
}

class _PelukisHistogram extends CustomPainter {
  _PelukisHistogram(this.tata, this.pilih);

  final _TataGrafik tata;
  final int? pilih;

  @override
  void paint(Canvas canvas, Size size) {
    final t = tata;
    final garis = Paint()
      ..color = Warna.garis
      ..strokeWidth = 1;
    for (var n = 0; n <= t.puncak; n += t.langkah) {
      if (n > 0) canvas.drawLine(Offset(t.kiri, t.y(n)), Offset(t.kanan, t.y(n)), garis);
      t.tulis(canvas, '$n', Offset(t.kiri - Jarak.s1, t.y(n)), Alignment.centerRight);
    }
    for (final (i, n) in t.kotak.indexed) {
      if (n == 0) continue;
      final x = t.kiri + i * t.lebarKotak;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          // Celah 2 dp memisahkan batang yang bersebelahan.
          Rect.fromLTRB(x + 1, t.y(n), x + t.lebarKotak - 1, t.bawah),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
        Paint()..color = pilih == null ? Warna.tinta600 : (i == pilih ? Warna.tinta800 : Warna.tinta400),
      );
    }
    canvas.drawLine(Offset(t.kiri, t.bawah), Offset(t.kanan, t.bawah), garis..color = Warna.garisTegas);
    for (var i = 0; i <= RingkasanSkor.jumlahKotak; i += t.jarakAngkaX) {
      t.tulis(
        canvas,
        '${RingkasanSkor.skalaMin + i * RingkasanSkor.lebarKotak}',
        Offset(t.kiri + i * t.lebarKotak, t.bawah + Jarak.s1),
        Alignment.topCenter,
      );
    }
    // Satu angka langsung di grafik: batang yang dipilih, atau yang tertinggi.
    final terbanyak = t.kotak.fold(0, math.max);
    if (terbanyak == 0) return;
    final sorot = pilih ?? t.kotak.indexOf(terbanyak);
    t.tulis(
      canvas,
      '${t.kotak[sorot]}',
      Offset(t.kiri + (sorot + 0.5) * t.lebarKotak, t.y(t.kotak[sorot]) - 1),
      Alignment.bottomCenter,
      t.gaya.copyWith(color: Warna.tinta950, fontWeight: FontWeight.w700),
    );
  }

  @override
  bool shouldRepaint(_PelukisHistogram lama) =>
      lama.pilih != pilih || lama.tata.kotak != tata.kotak || lama.tata.lebar != tata.lebar || lama.tata.skala != tata.skala || lama.tata.gaya != tata.gaya;
}
