import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Pembantu tes tampilan `Konten`: potongan teks dan gayanya.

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
