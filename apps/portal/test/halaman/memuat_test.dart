import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/memuat.dart';
import 'package:portal/tema.dart';
import 'package:portal/widget/merek.dart';

Future<void> _pasang(WidgetTester tester, Stream<Pengguna?> Function() profil) => tester.pumpWidget(
  ProviderScope(
    retry: (_, _) => null,
    overrides: [penggunaProvider.overrideWith((ref) => profil())],
    child: MaterialApp(theme: buatTema(), home: const HalamanMemuat()),
  ),
);

void main() {
  testWidgets('HalamanMemuat meneruskan tahap "Memeriksa akunmu" dari layar muat HTML', (tester) async {
    await _pasang(tester, () => const Stream.empty());

    expect(find.byType(MerekPortal), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Memeriksa akunmu...'), findsOneWidget);

    final bilah = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bilah.value, isNull);
    expect(bilah.backgroundColor, Warna.tintaMuda);
    expect(tester.getSize(find.byType(LinearProgressIndicator)).width, 200);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor, Warna.kertas);
  });

  testWidgets('lebih dari sepuluh detik: koneksi disebut', (tester) async {
    await _pasang(tester, () => const Stream.empty());
    expect(find.textContaining('Belum tersambung'), findsNothing);
    await tester.pump(const Duration(seconds: 11));
    expect(find.textContaining('Belum tersambung ke server.'), findsOneWidget);
  });

  testWidgets('profil gagal dibaca: galat dengan Coba lagi yang membaca ulang', (tester) async {
    var baca = 0;
    await _pasang(tester, () {
      baca++;
      return Stream.error(FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
    });
    await tester.pump();
    expect(find.textContaining('Profilmu belum terbaca.'), findsOneWidget);
    expect(find.text('Keluar'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.tap(find.text('Coba lagi'));
    await tester.pump();
    expect(baca, 2);
  });
}
