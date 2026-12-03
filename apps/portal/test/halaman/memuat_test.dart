import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/halaman/memuat.dart';
import 'package:portal/tema.dart';
import 'package:portal/widget/merek.dart';

void main() {
  testWidgets('HalamanMemuat meneruskan tahap "Memeriksa akunmu" dari layar muat HTML', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HalamanMemuat()));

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
}
