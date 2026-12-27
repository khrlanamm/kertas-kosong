import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:gpt_markdown/gpt_markdown.dart' show CustomTableColumnWidth;
import 'package:gpt_markdown/plusparse/html_tags.dart' show MarkdownHtml;
import 'package:gpt_markdown/plusparse/stream_splitter.dart' show splitStreamSegments;
import 'package:material_ui/material_ui.dart';

// Tabel di `Konten`: semua kolomnya terlihat, dan kata serta angkanya tidak terbelah. "2.480" yang terbelah sesudah "2.48" terbaca
// sebagai angka lain.
//
// Kalimat di dalam sel dilipat. Tabel yang kata terpanjangnya tetap tidak muat berjajar mengecil seluruhnya, seperti rumus yang lebar,
// paling kecil sampai [MuatTabel.palingKecil].
//
// Bergantung pada cara gpt_markdown memotong isi menjadi blok: periksa berkas ini setiap kali versinya dinaikkan.

/// Satu bagian isi: tabel dengan [kolom] kolom, atau selain tabel (null).
typedef BagianIsi = ({String teks, int? kolom});

final RegExp _pemisah = RegExp(r'^\s*\|?\s*:?-+:?\s*(?:\|\s*:?-+:?\s*)*\|?\s*$');
final RegExp _definisi = RegExp(r'^ {0,3}\[[^\]\n]+\]:', multiLine: true);

/// Pisahkan tabel di [isi] dari bagian lainnya, supaya tiap tabel bisa dibungkus [MuatTabel]. Tabel di dalam daftar atau kutipan tidak
/// dipisah, begitu juga semua tabel di isi yang menaruh alamat tautannya di baris sendiri: tautannya hanya dikenali di bagian yang sama.
List<BagianIsi> pisahkanTabel(String isi) {
  if (!isi.contains('|') || _definisi.hasMatch(isi)) return [(teks: isi, kolom: null)];
  final hasil = <BagianIsi>[];
  final lain = <String>[];
  void tutup() {
    if (lain.isNotEmpty) hasil.add((teks: lain.join('\n\n'), kolom: null));
    lain.clear();
  }

  for (final blok in splitStreamSegments(isi, html: MarkdownHtml.none)) {
    final baris = blok.split('\n');
    if (baris.length < 2 || !baris[0].contains('|') || !baris[1].contains('|') || !_pemisah.hasMatch(baris[1])) {
      lain.add(blok);
      continue;
    }
    tutup();
    final akhir = baris.indexWhere((b) => !b.contains('|'));
    hasil.add((teks: baris.take(akhir < 0 ? baris.length : akhir).join('\n'), kolom: RegExp('-+').allMatches(baris[1]).length));
    // Baris tepat di bawah tabel, misalnya sumber datanya.
    if (akhir > 0) lain.add(baris.skip(akhir).join('\n'));
  }
  tutup();
  return hasil.isEmpty ? [(teks: isi, kolom: null)] : hasil;
}

/// Lebar terbesar satu kolom supaya kolom yang kata terpanjangnya selebar [kata] muat di [tempat]. Kolom yang katanya pendek tetap utuh;
/// sisanya berbagi sama rata.
double batasKolom(Iterable<double> kata, double tempat) {
  final urut = kata.toList()..sort();
  var sisa = tempat;
  for (final (i, lebar) in urut.indexed) {
    final bagian = sisa / (urut.length - i);
    if (lebar > bagian) return bagian;
    sisa -= lebar;
  }
  return double.infinity;
}

/// Seperti lebar kolom bawaan paketnya untuk `TableOverflow.wrap`, tetapi kolom hanya menjadi lebih sempit daripada kata terpanjangnya
/// bila semua kolom bersama-sama tidak muat. Bawaannya membatasi tiap kolom selebar bagian yang sama, juga bila kolom lain masih longgar.
class KolomTabel extends TableColumnWidth {
  const KolomTabel();

  static double _kata(Iterable<RenderBox> sel) => sel.fold(0, (lebar, s) => math.max(lebar, s.getMinIntrinsicWidth(double.infinity)));

  @override
  double maxIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) =>
      const CustomTableColumnWidth().maxIntrinsicWidth(cells, containerWidth);

  @override
  double minIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) {
    final kata = _kata(cells);
    final tabel = cells.firstOrNull?.parent;
    if (!containerWidth.isFinite || tabel is! RenderTable) return kata;
    return math.min(kata, batasKolom([for (var i = 0; i < tabel.columns; i++) _kata(tabel.column(i))], containerWidth));
  }
}

/// Mengecilkan tabel yang kata terpanjang di tiap kolomnya tidak muat berjajar. Tanpa LayoutBuilder, karena `Konten` juga tampil di dalam
/// dialog, yang menanyakan lebar isinya lebih dulu.
class MuatTabel extends SingleChildRenderObjectWidget {
  const MuatTabel({super.key, required Widget super.child});

  /// Tulisan yang lebih kecil daripada ini sulit dibaca, jadi sesudahnya kata terpanjang (misalnya alamat web) yang dipotong. Dihitung
  /// terhadap huruf biasa: huruf yang diperbesar pembacanya boleh mengecil sampai ukuran yang sama.
  static const double palingKecil = 0.6;

  static double _batasSkala(BuildContext context) => palingKecil / math.max(1, MediaQuery.textScalerOf(context).scale(16) / 16);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMuatTabel(_batasSkala(context));

  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) => (renderObject as _RenderMuatTabel).palingKecil = _batasSkala(context);
}

class _RenderMuatTabel extends RenderProxyBox {
  _RenderMuatTabel(this._palingKecil);

  double _palingKecil;
  set palingKecil(double nilai) {
    if (nilai == _palingKecil) return;
    _palingKecil = nilai;
    markNeedsLayout();
  }

  double _skala = 1;

  Matrix4 get _ubah => Matrix4.diagonal3Values(_skala, _skala, 1);

  /// Batas untuk tabelnya sebelum dikecilkan.
  BoxConstraints _batas(BoxConstraints c) {
    if (!c.hasBoundedWidth) return c.loosen();
    final perlu = child!.getMinIntrinsicWidth(double.infinity);
    return BoxConstraints(maxWidth: perlu.clamp(c.maxWidth, c.maxWidth / _palingKecil));
  }

  static double _skalaUntuk(double lebar, BoxConstraints c) => lebar > c.maxWidth ? c.maxWidth / lebar : 1;

  @override
  void performLayout() {
    final tabel = child!..layout(_batas(constraints), parentUsesSize: true);
    _skala = _skalaUntuk(tabel.size.width, constraints);
    size = constraints.constrain(tabel.size * _skala);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final tabel = child!.getDryLayout(_batas(constraints));
    return constraints.constrain(tabel * _skalaUntuk(tabel.width, constraints));
  }

  @override
  double computeMinIntrinsicHeight(double width) => _tinggi(width, child!.getMinIntrinsicHeight);

  @override
  double computeMaxIntrinsicHeight(double width) => _tinggi(width, child!.getMaxIntrinsicHeight);

  double _tinggi(double lebar, double Function(double) tabel) {
    final batas = _batas(BoxConstraints(maxWidth: lebar)).maxWidth;
    return tabel(batas) * _skalaUntuk(batas, BoxConstraints(maxWidth: lebar));
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) => transform.multiply(_ubah);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(transform: _ubah, position: position, hitTest: (hasil, posisi) => child!.hitTest(hasil, position: posisi));

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_skala == 1) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    layer = context.pushTransform(needsCompositing, offset, _ubah, super.paint, oldLayer: layer as TransformLayer?);
  }
}
