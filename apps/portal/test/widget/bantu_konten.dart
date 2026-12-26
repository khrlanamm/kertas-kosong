import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/widget/konten.dart';
import 'package:val_latex_flutter/val_latex_flutter.dart' show Math, MathLayoutView;

// Pembantu tes tampilan `Konten`: kotak rumus, gaya teks, dan penggulung mendatar.

/// Rumus yang tergambar di dalam [di] (bawaan: seluruh layar): yang utuh, dan tiap potongan dari yang dilipat.
Finder rumusDi([Finder? di]) {
  final rumus = find.byWidgetPredicate((w) => w is Math || w is MathLayoutView, description: 'rumus');
  return di == null ? rumus : find.descendant(of: di, matching: rumus);
}

/// Kotak di layar untuk semua [rumusDi], sesudah dikecilkan.
List<Rect> kotakRumus(WidgetTester tester, [Finder? di]) => [
  for (var i = 0; i < rumusDi(di).evaluate().length; i++) tester.getRect(rumusDi(di).at(i)),
];

/// Gagal bila ada rumus yang melewati tepi [Konten]-nya, terpotong, atau tidak punya lebar.
void periksaRumusMuat(WidgetTester tester, {String reason = ''}) {
  final kotak = kotakRumus(tester);
  expect(kotak, isNotEmpty, reason: reason);
  for (var i = 0; i < kotak.length; i++) {
    final konten = tester.getRect(find.ancestor(of: rumusDi().at(i), matching: find.byType(Konten)).first);
    expect(kotak[i].width, greaterThan(0), reason: '$reason, rumus ke-$i');
    expect(kotak[i].left, greaterThanOrEqualTo(konten.left - 0.5), reason: '$reason, rumus ke-$i');
    expect(kotak[i].right, lessThanOrEqualTo(konten.right + 0.5), reason: '$reason, rumus ke-$i');
    // Kotak yang dipaksa selebar kolomnya tampak muat, padahal gambarnya terpotong.
    final rumus = tester.renderObject<RenderBox>(rumusDi().at(i));
    expect(rumus.size.width, closeTo(rumus.getDryLayout(const BoxConstraints()).width, 0.5), reason: '$reason, rumus ke-$i terpotong');
  }
}

/// Penggulung ke samping yang sedang terpasang.
Finder get geserMendatar => find.byWidgetPredicate((w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal, description: 'penggulung mendatar');

/// Semua potongan teks yang tergambar beserta gaya yang berlaku padanya.
List<(String, TextStyle)> potonganTeks(WidgetTester tester) {
  final hasil = <(String, TextStyle)>[];
  void telusuri(InlineSpan span, TextStyle induk) {
    final gaya = induk.merge(span.style);
    if (span is! TextSpan) return;
    if (span.text case final teks? when teks.isNotEmpty) hasil.add((teks, gaya));
    for (final anak in span.children ?? const <InlineSpan>[]) {
      telusuri(anak, gaya);
    }
  }

  for (final w in tester.widgetList<RichText>(find.byWidgetPredicate((w) => w is RichText))) {
    telusuri(w.text, const TextStyle());
  }
  return hasil;
}

/// Gaya potongan teks pertama yang memuat [bagian].
TextStyle gayaTeks(WidgetTester tester, String bagian) => potonganTeks(tester).firstWhere((p) => p.$1.contains(bagian)).$2;
