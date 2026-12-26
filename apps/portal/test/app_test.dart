import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/widget/konten.dart';

import 'bimbel/bantu/bantu_portal.dart';

// Yang dikerjakan PortalApp sesudah halaman pertama tampil.

void main() {
  group('pembaca Markdown dan rumus diunduh diam-diam dua detik sesudah halaman pertama tampil (A-229)', () {
    late int diminta;

    setUp(() {
      diminta = 0;
      Konten.aturPemuat(() async {
        diminta++;
        throw StateError('DeferredLoadException');
      });
    });
    tearDown(() async {
      Konten.aturPemuat(() async {});
      await Konten.siapkan();
    });

    // Yang memindai QR absen sebelum masuk membuka halaman gerbangnya dulu; browser menulis tujuannya tanpa pengodean.
    for (final (alamat, jumlah) in const [
      ('/masuk', 1),
      ('/masuk?ke=/beranda', 1),
      ('/beranda', 1),
      ('/vokasi', 1),
      ('/absen', 0),
      ('/absen?p=X&s=Y', 0),
      ('/masuk?ke=/absen?p=X&s=Y', 0),
      ('/verifikasi-email?ke=%2Fabsen%3Fp%3DX', 0),
      ('/lengkapi-profil?ke=%2Fabsen%3Fp%3DX', 0),
      ('/v', 0),
      ('/v/KK-2027-ABCD', 0),
    ]) {
      testWidgets('halaman pertama $alamat: $jumlah kali', (tester) async {
        await pasangPortal(tester, [
          GoRoute(path: Uri.parse(alamat).path, builder: (_, _) => const Scaffold(body: Text('halaman'))),
        ], lokasi: alamat);
        await tester.pump(const Duration(milliseconds: 1500));
        expect(diminta, 0);
        await tester.pump(const Duration(seconds: 5));
        await tester.pump();
        expect(diminta, jumlah);
        // Yang gagal tidak mengganggu halaman yang terbuka.
        expect(find.text('halaman'), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('halaman pertama yang alamatnya tidak dikenal: sekali, tanpa galat', (tester) async {
      await pasangPortal(tester, [GoRoute(path: '/masuk', builder: (_, _) => const Scaffold(body: Text('halaman')))], lokasi: '/tidak-ada');
      expect(find.text('halaman'), findsNothing);
      await tester.pump(const Duration(seconds: 3));
      expect(diminta, 1);
      expect(tester.takeException(), isNull);
    });
  });
}
