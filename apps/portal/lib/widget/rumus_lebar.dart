import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:gpt_markdown/gpt_markdown.dart' show BlockLatexBuildDetails, GptMarkdownConfig, InlineLatexBuildDetails;
import 'package:material_ui/material_ui.dart';
import 'package:val_latex_flutter/val_latex_flutter.dart'
    show
        Box,
        LayoutOptions,
        MathFont,
        MathLayout,
        MathLayoutView,
        MathPainter,
        MathTextFonts,
        ParseResult,
        RectItem,
        layoutFormulaSegments,
        mathShaperFor,
        parseLatex;

import '../util/teks_rumus.dart';

// Rumus di `Konten`: selalu muat di kolomnya dan dibacakan dalam bahasa Indonesia.
//
// Rumus yang panjang dilipat di tempat yang memang boleh dilipat (sesudah "=", "<", "+", "-"), seperti kata di dalam kalimat. Satu
// potongan yang masih lebih lebar dari kolomnya (pecahan panjang, deret angka) mengecil sampai muat. Hanya rumus di baris sendiri
// yang tidak bisa dilipat (matriks, beberapa baris) yang digeser ke samping, dengan batang gulir yang selalu tampak.
//
// Bergantung pada cara val_latex memotong rumus: periksa berkas ini setiap kali versi gpt_markdown dinaikkan.

/// Lebar kolom pilihan jawaban di layar 320 px, dalam em rumus: 206 px, sedangkan rumus digambar 1,2 x 16 px per em.
const double _kolomSempit = 10.7;

/// Rumus sampai selebar ini dibiarkan utuh, supaya "x = 5" tidak terpisah di dua baris.
const double _lebarUtuh = 8;

/// Bacaan (null bila rumusnya gagal diurai) dan potongan satu rumus (null bila tampil utuh).
typedef _Olahan = ({String? ucapan, List<MathLayout>? potongan});

/// Hasil olahan per rumus. Halaman soal dibangun ulang setiap kali jawaban berubah, sedangkan rumusnya tetap sama.
final Map<String, _Olahan> _olahan = {};

_Olahan _olah(String sumber) {
  final tex = amankanRumus(sumber);
  final ada = _olahan[tex];
  if (ada != null) return ada;
  if (_olahan.length >= 200) _olahan.remove(_olahan.keys.first);
  final rumus = parseLatex(tex, options: opsiUrai);
  return _olahan[tex] = (ucapan: rumus.hasErrors ? null : ucapanRumus(rumus), potongan: _potong(rumus, tex));
}

/// Potongan [tex] yang boleh dilipat di antara satu sama lain, atau null bila rumusnya tampil utuh: pendek, tidak punya tempat
/// melipat, gagal diurai, bernomor, atau terdiri dari beberapa baris.
List<MathLayout>? potonganRumus(String tex) => _olah(tex).potongan;

List<MathLayout>? _potong(ParseResult rumus, String tex) {
  // Pemotongnya membuang "\\", jadi rumus beberapa baris tidak dipotong.
  if (rumus.hasErrors || rumus.tag != null || tex.contains(r'\\')) return null;
  final potongan = layoutFormulaSegments(
    rumus,
    options: const LayoutOptions(displayMode: true),
    shaper: mathShaperFor(MathTextFonts.latinModern),
    maxWidth: _kolomSempit,
  );
  if (potongan.length < 2 || potongan.fold(0.0, (jumlah, p) => jumlah + p.width) <= _lebarUtuh) return null;
  return [
    for (final p in potongan)
      // Garis berukuran nol supaya potongan yang hanya satu goresan tetap tampil di browser; lihat KontenTampil.rumusSelaluTampil.
      MathLayout(Box(p.width, p.height, p.depth, [...p.items, const RectItem(0, 0, 0, 0)])),
  ];
}

/// Rumus di dalam kalimat, `$...$`.
InlineSpan rumusSebaris(InlineLatexBuildDetails d) {
  final (:ucapan, :potongan) = _olah(d.source);
  // Gagal diurai: paketnya menampilkan teks aslinya, yang melipat dan terbaca seperti kalimat biasa.
  if (ucapan == null) return d.defaultSpan();
  if (potongan == null || _tebal(d.config)) return d.asWidgetSpan(_dibacakan(ucapan, MuatLebar(child: d.defaultWidget())));
  final gaya = _gayaRumus(d.context, d.config, d.style);
  return TextSpan(
    children: [
      // Seluruh rumus dibacakan satu kali, di potongan pertamanya.
      for (final (i, p) in potongan.indexed)
        d.asWidgetSpan(i == 0 ? _dibacakan(ucapan, _gambar(p, gaya)) : ExcludeSemantics(child: _gambar(p, gaya))),
    ],
  );
}

/// Rumus di baris sendiri, `$$...$$`.
Widget rumusBlok(BlockLatexBuildDetails d) {
  final (:ucapan, :potongan) = _olah(d.source);
  if (ucapan == null) return d.defaultWidget();
  if (potongan == null || _tebal(d.config)) return _dibacakan(ucapan, _GeserRumus(child: d.defaultWidget()));
  final gaya = _gayaRumus(d.context, d.config, d.style);
  return _dibacakan(
    ucapan,
    Text.rich(
      TextSpan(
        children: [
          for (final p in potongan)
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              // Paragrafnya sudah memperbesar isinya menurut ukuran huruf perangkat.
              child: MediaQuery.withNoTextScaling(child: _gambar(p, gaya)),
            ),
        ],
      ),
      style: d.style,
    ),
  );
}

/// Di teks tebal paketnya menebalkan seluruh rumus sebagai satu kelompok, yang tidak bisa dipotong.
bool _tebal(GptMarkdownConfig config) => (config.style?.fontWeight?.value ?? 400) >= 600;

/// Ukuran dan warna yang sama dengan rumus bawaan paketnya: seperlima lebih besar daripada teks di sekitarnya.
TextStyle _gayaRumus(BuildContext context, GptMarkdownConfig config, TextStyle gaya) {
  final tema = Theme.of(context);
  return gaya.copyWith(
    color: config.style?.color ?? tema.colorScheme.onSurface,
    fontSize: (gaya.fontSize ?? tema.textTheme.bodyMedium?.fontSize ?? 14) * 1.2,
  );
}

Widget _gambar(MathLayout potongan, TextStyle gaya) {
  // Seperti widget Math bawaan: hurufnya didaftarkan sebelum lukisan pertama.
  unawaited(MathPainter.preloadFont(MathFont.latinModern));
  return MuatLebar(
    child: Padding(
      // Pecahan di dua baris berurutan tidak saling menempel.
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: MathLayoutView(potongan, textStyle: gaya),
    ),
  );
}

/// [rumus] dengan bacaan Indonesia sebagai pengganti bacaan Inggris paketnya. Tanpa `container`, supaya bacaannya menyatu dengan
/// kalimat di sekitarnya dan ikut ke nama tombol pilihan.
Widget _dibacakan(String ucapan, Widget rumus) => Semantics(
  label: ucapan,
  child: ExcludeSemantics(child: rumus),
);

/// Mengecilkan [child] bila lebih lebar dari tempatnya, dengan garis dasar yang ikut mengecil supaya tetap sejajar dengan teks di
/// sebelahnya. Tanpa LayoutBuilder, karena `Konten` juga tampil di dalam tabel dan dialog, yang menanyakan lebar isinya lebih dulu.
class MuatLebar extends SingleChildRenderObjectWidget {
  const MuatLebar({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMuatLebar();
}

class _RenderMuatLebar extends RenderFittedBox {
  _RenderMuatLebar() : super(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft);

  /// RenderFittedBox melaporkan garis dasar anaknya tanpa memperhitungkan pengecilan.
  static double? _kecilkan(double? garis, double lebar, double lebarAnak) =>
      garis == null || lebarAnak == 0 ? garis : garis * math.min(1, lebar / lebarAnak);

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      _kecilkan(super.computeDistanceToActualBaseline(baseline), size.width, child?.size.width ?? 0);

  @override
  double? computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) => _kecilkan(
    super.computeDryBaseline(constraints, baseline),
    getDryLayout(constraints).width,
    child?.getDryLayout(const BoxConstraints()).width ?? 0,
  );
}

/// Rumus di baris sendiri yang tidak bisa dilipat: digeser ke samping. Batang gulirnya tampak selama rumusnya tidak muat, sebagai tanda
/// bahwa masih ada lanjutannya.
class _GeserRumus extends StatefulWidget {
  const _GeserRumus({required this.child});

  final Widget child;

  @override
  State<_GeserRumus> createState() => _GeserRumusState();
}

class _GeserRumusState extends State<_GeserRumus> {
  final ScrollController _geser = ScrollController();

  @override
  void dispose() {
    _geser.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: _geser,
    thumbVisibility: true,
    child: SingleChildScrollView(
      controller: _geser,
      scrollDirection: Axis.horizontal,
      // Jaraknya di dalam penggulung, yang memotong tepat di tepinya: goresan pangkat menonjol 2 sampai 3 px di atas kotak rumusnya, dan
      // batang gulir perlu tempat di bawah.
      child: Padding(padding: const EdgeInsets.fromLTRB(0, 6, 0, 10), child: widget.child),
    ),
  );
}
