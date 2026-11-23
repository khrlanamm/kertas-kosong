import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/widget/bimbel/kode_qr.dart';

const _url = 'https://portal.contoh.id/absen?p=bimbel-uji&s=bimbel-uji-1&k=AbCdEfGhIjKlMnOp';

Widget _bungkus(Widget anak) => MaterialApp(home: Scaffold(body: Center(child: SingleChildScrollView(child: anak))));

Future<void> _atur(WidgetTester tester, double lebar, double tinggi) async {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  group('matriks', () {
    test('deterministik: data sama menghasilkan matriks sama, data beda berbeda', () {
      final a = KodeQr.matriks(_url);
      final b = KodeQr.matriks(_url);
      final c = KodeQr.matriks('$_url-lain');
      expect(a, isNotNull);
      expect(a, equals(b));
      expect(c, isNotNull);
      expect(c, isNot(equals(a)));
    });

    test('persegi dan ukurannya sah (4 * versi + 17)', () {
      final m = KodeQr.matriks(_url)!;
      expect(m.every((baris) => baris.length == m.length), isTrue);
      expect((m.length - 17) % 4, 0);
    });

    test('data kosong atau terlalu panjang menghasilkan null tanpa melempar', () {
      expect(KodeQr.matriks(''), isNull);
      expect(KodeQr.matriks('a' * (KodeQr.batasKarakter + 1)), isNull);
      expect(KodeQr.matriks('a' * KodeQr.batasKarakter), isNotNull);
    });
  });

  for (final (lebar, ukuran) in [(360.0, 300.0), (360.0, 360.0), (1280.0, 480.0), (1280.0, 1000.0)]) {
    testWidgets('tampil pada layar $lebar dengan ukuran $ukuran tanpa galat layout', (tester) async {
      await _atur(tester, lebar, 800);
      await tester.pumpWidget(_bungkus(KodeQr(data: _url, ukuran: ukuran)));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(KodeQr)), Size.square(ukuran));
      expect(find.byType(CustomPaint), findsWidgets);
    });
  }

  testWidgets('label semantik tersedia sebagai gambar dan bisa diganti', (tester) async {
    final semantik = tester.ensureSemantics();
    await tester.pumpWidget(_bungkus(const KodeQr(data: _url, ukuran: 300)));
    expect(find.bySemanticsLabel('Kode QR absen'), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('Kode QR absen')), matchesSemantics(label: 'Kode QR absen', isImage: true));

    await tester.pumpWidget(_bungkus(const KodeQr(data: _url, ukuran: 300, labelSemantik: 'Kode QR pertemuan 3')));
    expect(find.bySemanticsLabel('Kode QR pertemuan 3'), findsOneWidget);
    expect(find.bySemanticsLabel('Kode QR absen'), findsNothing);
    semantik.dispose();
  });

  testWidgets('data kosong menampilkan pesan dan tidak melempar', (tester) async {
    await tester.pumpWidget(_bungkus(const KodeQr(data: '', ukuran: 200)));
    expect(tester.takeException(), isNull);
    expect(find.text('Kode QR belum tersedia.'), findsOneWidget);
  });

  testWidgets('data terlalu panjang menampilkan pesan dan tidak melempar', (tester) async {
    await tester.pumpWidget(_bungkus(KodeQr(data: 'a' * 5000, ukuran: 200)));
    expect(tester.takeException(), isNull);
    expect(find.text('Data kode QR terlalu panjang.'), findsOneWidget);
  });

  testWidgets('ukuran sangat kecil tidak melempar', (tester) async {
    await tester.pumpWidget(_bungkus(const KodeQr(data: _url, ukuran: 40)));
    expect(tester.takeException(), isNull);
  });

  testWidgets('mengganti data membangun ulang matriks', (tester) async {
    await tester.pumpWidget(_bungkus(const KodeQr(data: _url, ukuran: 300)));
    await tester.pumpWidget(_bungkus(const KodeQr(data: '', ukuran: 300)));
    expect(find.text('Kode QR belum tersedia.'), findsOneWidget);
    await tester.pumpWidget(_bungkus(const KodeQr(data: _url, ukuran: 300)));
    expect(find.text('Kode QR belum tersedia.'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
