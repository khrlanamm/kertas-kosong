import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PathMetric;

import 'package:flutter/gestures.dart' show GestureBinding, PointerScrollEvent, PointerSignalEvent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../tema.dart';
import '../../util/bimbel/dimensi_gambar.dart' show bacaDimensiGambar;
import '../../util/bimbel/gambar.dart' show FotoSiap;
import '../../util/bimbel/potong_persegi.dart';
import '../umum.dart' show NamaDialog;

// Dialog "Potong foto" (Foto Profil dan foto alumni): pengguna menggeser dan memperbesar foto di kotak persegi. Dialog
// hanya mengembalikan potongan (pecahan); pemotongan sungguhan dari berkas asli dilakukan `siapkanFotoPersegiProvider`.

/// Membuka dialog potong untuk [pratinjau] (gambar yang sudah diperkecil). [sisiTerpendek] = sisi terpendek berkas ASLI
/// (piksel, dari header) untuk batas perbesaran dan info ukuran hasil; null berarti memakai ukuran pratinjau. Mengembalikan
/// null bila dibatalkan.
typedef PembukaPotongFoto = Future<Potongan?> Function(BuildContext context, {required FotoSiap pratinjau, int? sisiTerpendek});

/// Pembuka dialog potong. Diganti di tes formulir supaya tes itu tidak perlu menyetir dialognya.
final potongFotoProvider = Provider<PembukaPotongFoto>((ref) => tampilkanPotongFoto);

/// Pesan bila ukuran gambar pratinjau tidak diketahui.
const String pesanUkuranTakTerbaca = 'Ukuran gambar tidak terbaca. Coba foto lain.';

/// Lihat [PembukaPotongFoto]. Melempar [FormatException] bila ukuran pratinjau tidak diketahui.
Future<Potongan?> tampilkanPotongFoto(BuildContext context, {required FotoSiap pratinjau, int? sisiTerpendek}) {
  final dimensi = pratinjau.lebar > 0 && pratinjau.tinggi > 0 ? (lebar: pratinjau.lebar, tinggi: pratinjau.tinggi) : bacaDimensiGambar(pratinjau.bytes);
  if (dimensi == null) throw const FormatException(pesanUkuranTakTerbaca);
  return showDialog<Potongan>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PotongFoto(bytes: pratinjau.bytes, lebar: dimensi.lebar, tinggi: dimensi.tinggi, sisiTerpendek: sisiTerpendek),
  );
}

/// Isi dialog potong. [lebar] x [tinggi] = ukuran gambar [bytes].
class PotongFoto extends StatefulWidget {
  const PotongFoto({super.key, required this.bytes, required this.lebar, required this.tinggi, this.sisiTerpendek});

  final Uint8List bytes;
  final int lebar;
  final int tinggi;

  /// Sisi terpendek berkas asli (piksel); null berarti sama dengan gambar [bytes].
  final int? sisiTerpendek;

  @override
  State<PotongFoto> createState() => _PotongFotoState();
}

class _PotongFotoState extends State<PotongFoto> {
  late Potongan _p;
  late final double _perbesaranMaks;
  double _sisiMulai = 1;

  int get _sumberTerpendek => widget.sisiTerpendek ?? math.min(widget.lebar, widget.tinggi);

  @override
  void initState() {
    super.initState();
    _perbesaranMaks = perbesaranMaksUntuk(_sumberTerpendek);
    _p = persegiAwal(widget.lebar, widget.tinggi);
  }

  void _geser(Offset delta, double kotak) =>
      _p = geserPotongan(_p, delta.dx / kotak, delta.dy / kotak, widget.lebar, widget.tinggi, perbesaran: _perbesaranMaks);

  void _ubahSisi(double sisi, {Offset? fokus, double kotak = 1}) => _p = ubahSisiPotongan(
    _p,
    sisi,
    widget.lebar,
    widget.tinggi,
    fx: fokus == null ? 0.5 : (fokus.dx / kotak).clamp(0.0, 1.0),
    fy: fokus == null ? 0.5 : (fokus.dy / kotak).clamp(0.0, 1.0),
    perbesaran: _perbesaranMaks,
  );

  void _gulir(PointerSignalEvent e, double kotak) {
    if (e is! PointerScrollEvent || _perbesaranMaks <= 1) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (e) {
      final dy = (e as PointerScrollEvent).scrollDelta.dy;
      setState(() => _ubahSisi(_p.sisi * math.exp(dy / 400), fokus: e.localPosition, kotak: kotak));
    });
  }

  Widget _area(double kotak) {
    final skala = kotak / (_p.sisi * math.min(widget.lebar, widget.tinggi));
    return Semantics(
      label: 'Area potong foto. Seret untuk menggeser, cubit atau gulir untuk memperbesar.',
      child: Listener(
        onPointerSignal: (e) => _gulir(e, kotak),
        child: GestureDetector(
          key: const ValueKey('area-potong-foto'),
          onScaleStart: (_) => _sisiMulai = _p.sisi,
          onScaleUpdate: (d) => setState(() {
            _geser(d.focalPointDelta, kotak);
            if (d.scale != 1) _ubahSisi(_sisiMulai / d.scale, fokus: d.localFocalPoint, kotak: kotak);
          }),
          child: ClipRRect(
            borderRadius: Sudut.rKecil,
            child: SizedBox.square(
              dimension: kotak,
              child: Stack(
                children: [
                  const Positioned.fill(child: ColoredBox(color: Colors.white)),
                  Positioned(
                    left: -_p.x * widget.lebar * skala,
                    top: -_p.y * widget.tinggi * skala,
                    width: widget.lebar * skala,
                    height: widget.tinggi * skala,
                    child: Image.memory(
                      widget.bytes,
                      key: const ValueKey('gambar-potong-foto'),
                      fit: BoxFit.fill,
                      gaplessPlayback: true,
                      filterQuality: FilterQuality.medium,
                      excludeFromSemantics: true,
                      errorBuilder: (context, error, stack) => const Center(child: Icon(Icons.image_not_supported_outlined)),
                    ),
                  ),
                  const Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _PanduanPotong()))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final hasil = sisiHasilPersegi((_p.sisi * _sumberTerpendek).round());
    final bisaPerbesar = _perbesaranMaks > 1.001;
    const judul = 'Potong foto';
    final petunjuk = Text(
      'Geser dan perbesar foto. Wajah kira-kira di dalam garis bulat; sisakan ruang di atas kepala dan bahu.',
      style: tema.bodySmall,
    );
    final kendali = <Widget>[
      Row(
        children: [
          const Icon(Icons.zoom_out, size: 20),
          Expanded(
            child: MergeSemantics(
              child: Semantics(
                label: 'Perbesaran foto',
                child: Slider(
                  key: const ValueKey('perbesar-potong-foto'),
                  value: (1 / _p.sisi).clamp(1.0, _perbesaranMaks),
                  min: 1,
                  max: bisaPerbesar ? _perbesaranMaks : 1.001,
                  // Mesin web hanya menulis nilainya di penggeser, bukan label di atas, jadi nilainya menyebut namanya juga.
                  semanticFormatterCallback: (v) => 'Perbesaran foto ${v.toStringAsFixed(1).replaceAll('.', ',')} kali',
                  onChanged: bisaPerbesar ? (v) => setState(() => _ubahSisi(1 / v)) : null,
                ),
              ),
            ),
          ),
          const Icon(Icons.zoom_in, size: 20),
        ],
      ),
      Text('Hasil: $hasil x $hasil piksel', key: const ValueKey('hasil-potong-foto'), style: tema.bodySmall),
      if (hasil < sisiHasilLayak) ...[
        const SizedBox(height: Jarak.s1),
        Text(
          'Foto ini kecil, hasilnya bisa kurang tajam untuk diposting. Pakai foto yang lebih besar bila ada.',
          key: const ValueKey('peringatan-foto-kecil'),
          style: tema.bodySmall?.copyWith(color: Warna.raguTeks),
        ),
      ],
    ];
    final tombol = Wrap(
      alignment: WrapAlignment.end,
      spacing: Jarak.s2,
      runSpacing: Jarak.s2,
      children: [
        TextButton(key: const ValueKey('batal-potong-foto'), onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(key: const ValueKey('pakai-potong-foto'), onPressed: () => Navigator.pop(context, _p), child: const Text('Pakai foto')),
      ],
    );
    final layar = MediaQuery.sizeOf(context);
    // Ponsel mendatar: area potong di kiri, kendali di kanan. Bersusun ke bawah, tombolnya berada di luar layar.
    final mendatar = layar.height < 520 && layar.width > layar.height;
    return Dialog(
      insetPadding: mendatar ? const EdgeInsets.all(Jarak.s3) : null,
      child: NamaDialog(
        judul: judul,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: mendatar ? 680 : 440),
          child: Padding(
            padding: EdgeInsets.all(mendatar ? Jarak.s4 : Jarak.s5),
            child: LayoutBuilder(
              builder: (context, batas) {
                if (mendatar) {
                  final kotak = math.max(160.0, math.min(batas.maxWidth / 2, batas.maxHeight)).floorToDouble();
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _area(kotak),
                      const SizedBox(width: Jarak.s4),
                      Expanded(
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Semantics(header: true, child: Text(judul, style: tema.titleLarge)),
                              const SizedBox(height: Jarak.s1),
                              petunjuk,
                              ...kendali,
                              const SizedBox(height: Jarak.s2),
                              tombol,
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                }
                // Kotak sebesar mungkin, tetapi seluruh dialog tetap muat di layar tanpa digulir (gulir bertabrakan dengan seret).
                final sisaTinggi = layar.height - 360;
                final kotak = math.max(160.0, math.min(batas.maxWidth, sisaTinggi)).floorToDouble();
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(header: true, child: Text(judul, style: tema.titleLarge)),
                    const SizedBox(height: Jarak.s2),
                    petunjuk,
                    const SizedBox(height: Jarak.s3),
                    Center(child: _area(kotak)),
                    const SizedBox(height: Jarak.s2),
                    ...kendali,
                    const SizedBox(height: Jarak.s4),
                    tombol,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Garis bantu di kotak potong: garis sepertiga dan oval putus-putus tempat wajah. Ukuran oval sengaja tidak memenuhi
/// kotak supaya foto tidak terpotong terlalu dekat dan masih ada ruang untuk diedit.
class _PanduanPotong extends CustomPainter {
  const _PanduanPotong();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final garis = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    for (final t in [1 / 3, 2 / 3]) {
      canvas.drawLine(Offset(w * t, 0), Offset(w * t, h), garis);
      canvas.drawLine(Offset(0, h * t), Offset(w, h * t), garis);
    }
    final oval = Rect.fromCenter(center: Offset(w * 0.5, h * 0.38), width: w * 0.3, height: h * 0.38);
    final jalur = Path()..addOval(oval);
    canvas.drawPath(
      jalur,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..color = Colors.black.withValues(alpha: 0.3),
    );
    final putus = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white;
    for (final PathMetric m in jalur.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 14) {
        canvas.drawPath(m.extractPath(d, math.min(d + 8, m.length)), putus);
      }
    }
  }

  @override
  bool shouldRepaint(_PanduanPotong oldDelegate) => false;
}
