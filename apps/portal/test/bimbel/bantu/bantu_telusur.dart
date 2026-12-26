import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Material, ScaffoldMessenger, ScaffoldMessengerState, SnackBar;

// Penelusuran bertahap untuk tes ukuran layar dan skala teks. Tes yang hanya memasang layar lalu menegaskan
// `takeException` null tetap hijau pada layar kosong, dan satu lompatan gulir tidak pernah membangun baris tengah dari
// ListView malas. Pembantu ini menggeser sedikit demi sedikit sampai ujung, memeriksa galat (overflow) di tiap langkah, dan
// mengumpulkan semua teks yang sempat dibangun supaya tes bisa menegaskan elemen pertama, tengah, dan terakhir.

/// Yang terlihat selama [telusuriSemua].
class HasilTelusur {
  const HasilTelusur({required this.langkah, required this.teks, required this.posisiAkhir, required this.maksimum});

  /// Jumlah langkah gulir. 0 berarti seluruh isi muat tanpa menggulir.
  final int langkah;

  /// Semua teks yang pernah dibangun: sebelum menggulir, sesudah tiap langkah, dan di ujung. ListView malas hanya membangun
  /// baris di dekat layar, jadi himpunan ini membuktikan baris tengah benar-benar dibangun dan diukur. Teks gabungan
  /// (`Text.rich`) dicatat utuh.
  final Set<String> teks;

  /// Posisi gulir di akhir dan batas gulir Scrollable dengan isi terpanjang (sama bila penelusuran sampai ujung).
  final double posisiAkhir;
  final double maksimum;

  /// Ada teks yang persis sama dengan [persis].
  bool ada(String persis) => teks.contains(persis);

  /// Ada teks yang memuat [sebagian].
  bool memuat(String sebagian) => teks.any((t) => t.contains(sebagian));

  /// Teks yang memuat [sebagian], untuk pesan galat tes.
  List<String> yangMemuat(String sebagian) => [for (final t in teks) if (t.contains(sebagian)) t];

  @override
  String toString() => 'HasilTelusur(langkah: $langkah, posisi: $posisiAkhir/$maksimum, ${teks.length} teks)';
}

/// Teks semua widget [Text] dan [RichText] yang sedang dibangun (termasuk yang di luar layar tetapi masih di cache gulir).
/// Turunan keduanya ikut dihitung (mis. teks dua arah dari penampil Markdown), jadi dicocokkan dengan `is`, bukan tipe persis.
Set<String> teksDibangun(WidgetTester tester) => {
  for (final w in tester.widgetList(find.byWidgetPredicate((w) => w is Text || w is RichText)))
    if (w is Text) w.data ?? w.textSpan?.toPlainText() ?? '' else (w as RichText).text.toPlainText(),
}..remove('');

/// Posisi gulir yang ditelusuri. Dengan [gulir]: hanya Scrollable terluar di dalamnya (boleh ListView, SingleChildScrollView,
/// atau Scrollable itu sendiri). Tanpa [gulir]: SEMUA Scrollable vertikal yang sedang dibangun, kecuali kolom teks, menurut
/// urutan pohon. Layar lebar sering punya dua panel bergulir berdampingan (mis. daftar langkah dan isi langkah), dan daftar di
/// dalam halaman bergulir; semuanya harus ikut diukur.
List<ScrollPosition> _posisi(WidgetTester tester, Finder? gulir) {
  if (gulir != null) {
    final dalam = find.descendant(of: gulir, matching: find.byType(Scrollable), matchRoot: true);
    expect(dalam, findsWidgets, reason: 'Finder gulir ($gulir) tidak memuat Scrollable');
    return [tester.state<ScrollableState>(dalam.first).position];
  }
  return [
    for (final e in find.byType(Scrollable).evaluate())
      if (((e as StatefulElement).state as ScrollableState).position case final p
          when p.axis == Axis.vertical && p.hasContentDimensions && e.findAncestorWidgetOfExactType<EditableText>() == null)
        p,
  ];
}

/// Telusuri isi yang bisa digulir sedikit demi sedikit, sebesar [bagian] kali tinggi viewport per langkah, sampai ujung bawah.
/// Tanpa [gulir], semua daftar dan halaman vertikal di layar ditelusuri (yang paling dalam lebih dulu, supaya daftar di dalam
/// halaman selesai sebelum halamannya bergeser); dengan [gulir], hanya yang itu (mis. isi dialog). Di awal dan di tiap langkah:
/// tidak boleh ada galat yang tertangkap (overflow, dll.), dan semua teks yang terbangun dicatat. Gagal bila gulir macet
/// sebelum ujung. Mengembalikan [HasilTelusur] untuk ditegaskan:
///
/// ```dart
/// final h = await telusuriSemua(tester);
/// expect(h.teks, containsAll(['Peserta pertama', 'Peserta terakhir']));
/// ```
///
/// Posisi digeser langsung (bukan lewat gestur): gestur seret menelan jarak di bawah ambang sentuh sehingga sisa kecil di ujung
/// tidak pernah tercapai, dan dialog yang menutupi daftar ikut menangkap sentuhan. Tiap langkah tetap membangun dan mengukur
/// baris yang masuk ke layar.
///
/// [tiapLangkah] dipanggil setelah posisi awal dan setelah tiap langkah, untuk mencatat hal lain (mis. keberadaan widget).
/// [batasLangkah] melindungi dari daftar tanpa ujung.
Future<HasilTelusur> telusuriSemua(
  WidgetTester tester, {
  Finder? gulir,
  double bagian = 0.6,
  int batasLangkah = 600,
  void Function()? tiapLangkah,
}) async {
  final teks = <String>{};
  void catat(String di) {
    expect(tester.takeException(), isNull, reason: 'galat atau overflow $di');
    teks.addAll(teksDibangun(tester));
    tiapLangkah?.call();
  }

  await tester.pump();
  catat('sebelum menggulir');
  var langkah = 0;
  while (true) {
    final belum = [for (final p in _posisi(tester, gulir)) if (p.maxScrollExtent - p.pixels > 0.5) p];
    if (belum.isEmpty) break;
    final p = belum.last;
    if (langkah >= batasLangkah) fail('Penelusuran melewati $batasLangkah langkah (posisi ${p.pixels} dari ${p.maxScrollExtent}).');
    final sebelum = p.pixels;
    final jarak = math.min(p.maxScrollExtent - sebelum, math.max(40.0, p.viewportDimension * bagian));
    p.jumpTo(sebelum + jarak);
    await tester.pump();
    langkah++;
    catat('pada langkah $langkah (posisi ${sebelum + jarak})');
    if (p.hasPixels && p.pixels <= sebelum + 0.01 && p.maxScrollExtent - p.pixels > 0.5) {
      fail('Gulir macet pada langkah $langkah di posisi ${p.pixels} dari ${p.maxScrollExtent}.');
    }
  }
  // Yang dilaporkan: Scrollable dengan isi terpanjang (halaman atau daftar utama).
  var akhir = 0.0, maksimum = 0.0;
  for (final p in _posisi(tester, gulir)) {
    if (p.maxScrollExtent >= maksimum) {
      maksimum = p.maxScrollExtent;
      akhir = p.pixels;
    }
  }
  return HasilTelusur(langkah: langkah, teks: teks, posisiAkhir: akhir, maksimum: maksimum);
}

/// Kembalikan [gulir] (bawaan: semua daftar dan halaman vertikal) ke awal, bertahap seperti [telusuriSemua].
Future<void> gulirKeAwal(WidgetTester tester, {Finder? gulir, double bagian = 0.6}) async {
  for (var i = 0; i < 600; i++) {
    final belum = [for (final p in _posisi(tester, gulir)) if (p.pixels > p.minScrollExtent + 0.5) p];
    if (belum.isEmpty) return;
    final p = belum.first;
    p.jumpTo(math.max(p.minScrollExtent, p.pixels - math.max(40.0, p.viewportDimension * bagian)));
    await tester.pump();
  }
  fail('Gulir ke awal tidak selesai.');
}

/// Kotak pesan bawah (SnackBar) yang terlihat, tanpa jarak di sekelilingnya.
Rect kotakPesan(WidgetTester tester) => tester.getRect(find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first);

/// Kotak simpul semantik di layar, sasaran ketukan pembaca layar dan kontrol suara. Untuk tes dengan devicePixelRatio 1.
Rect kotakSimpul(SemanticsNode simpul) {
  var kotak = simpul.rect;
  for (SemanticsNode? n = simpul; n != null; n = n.parent) {
    if (n.transform != null) kotak = MatrixUtils.transformRect(n.transform!, kotak);
  }
  return kotak;
}

/// Nama kolom isian [kolom] seperti dibacakan pembaca layar. Gagal bila tidak ada simpul yang kotaknya sama dengan kotak
/// kolomnya: kolom itu menyatu dengan teks di sekitarnya.
String namaKolomTerbaca(WidgetTester tester, Finder kolom) {
  final kotak = tester.getRect(kolom);
  final simpul = find.semantics.byPredicate((n) => n.flagsCollection.isTextField).evaluate();
  final cocok = [for (final n in simpul) if (rectMoreOrLessEquals(kotak).matches(kotakSimpul(n), {})) n.label];
  expect(cocok, hasLength(1), reason: 'kotak kolom $kotak; simpul kolom isian: ${[for (final n in simpul) '"${n.label}" ${kotakSimpul(n)}']}');
  return cocok.single;
}

/// Nama semua tombol di layar seperti dibacakan pembaca layar: labelnya, atau petunjuknya untuk tombol ikon.
List<String> namaTombolTerbaca() => [
  for (final n in find.semantics.byPredicate((n) => !n.isMergedIntoParent && n.getSemanticsData().flagsCollection.isButton).evaluate())
    if (n.getSemanticsData() case final d) d.label.isEmpty ? d.tooltip : d.label,
];

/// Simpul yang bacaannya memuat [teks], dengan isi yang dilebur `MergeSemantics` terhitung sebagai satu simpul seperti di browser.
SemanticsFinder simpulTerbaca(String teks) => find.semantics.byPredicate((n) => !n.isMergedIntoParent && n.getSemanticsData().label.contains(teks));

/// Tiap nama di [nama] dipakai tepat satu tombol, jadi daftar tombol pembaca layar membedakannya.
void periksaNamaTombol(Iterable<String> nama) {
  final semua = namaTombolTerbaca();
  for (final n in nama) {
    expect(semua.where((x) => x == n), hasLength(1), reason: '"$n" di antara $semua');
  }
}

/// Warna dan tebal garis tepi tombol ikon berpetunjuk [petunjuk] sesudah mendapat fokus lewat papan ketik.
Future<(Color, double)> garisFokusTombol(WidgetTester tester, String petunjuk) async {
  FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
  addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
  final ikon = find.descendant(of: find.byTooltip(petunjuk), matching: find.byType(Icon));
  Focus.of(tester.element(ikon)).requestFocus();
  await tester.pumpAndSettle();
  final bahan = tester.widget<Material>(find.ancestor(of: ikon, matching: find.byType(Material)).first);
  final garis = (bahan.shape! as OutlinedBorder).side;
  return (garis.color, garis.width);
}

/// Paragraf yang digambar untuk widget teks [teks], untuk memeriksa apakah tulisannya terpotong (`didExceedMaxLines`).
RenderParagraph paragraf(WidgetTester tester, Finder teks) => tester.renderObject<RenderParagraph>(find.descendant(of: teks, matching: find.byType(RichText)));

/// Tutup pesan bawah yang sedang tampil. Pesan galat menetap lebih lama daripada pesan biasa, jadi tes tidak menunggunya habis.
Future<void> tutupPesan(WidgetTester tester) async {
  for (final p in tester.stateList<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))) {
    p.removeCurrentSnackBar();
  }
  await tester.pumpAndSettle();
}
