import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/widget/bimbel/bersama/provider_bersama.dart' show pembukaTautanProvider;
import 'package:portal/widget/pertanyaan.dart';

/// Potongan teks yang bisa diketuk beserta alamat yang dibukanya.
Future<List<(String, String)>> _tautan(WidgetTester tester, String teks) async {
  final dibuka = <String>[];
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        pembukaTautanProvider.overrideWithValue((url) async {
          dibuka.add(url);
          return true;
        }),
      ],
      child: MaterialApp(home: Scaffold(body: TeksBertautan(teks))),
    ),
  );
  final hasil = <(String, String)>[];
  final tampil = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
  for (final s in tampil.children!.cast<TextSpan>()) {
    final pengenal = s.recognizer;
    if (pengenal == null) continue;
    (pengenal as dynamic).onTap();
    hasil.add((s.text!, dibuka.last));
  }
  // Teks yang tampil tetap persis seperti yang ditulis panitia.
  expect(tampil.toPlainText(), teks);
  return hasil;
}

void main() {
  testWidgets('https, http, dan www menjadi tautan; yang dibuka selalu https', (tester) async {
    expect(await _tautan(tester, 'Ikuti https://contoh.id/a.\nAtau http://contoh.id/b, atau www.instagram.com/akun!'), [
      ('https://contoh.id/a', 'https://contoh.id/a'),
      ('http://contoh.id/b', 'https://contoh.id/b'),
      ('www.instagram.com/akun', 'https://www.instagram.com/akun'),
    ]);
  });

  testWidgets('huruf besar, kurung, awal teks, dan www di dalam alamat https', (tester) async {
    expect(await _tautan(tester, 'WWW.Contoh.id (HTTP://Contoh.id/x) https://www.contoh.id'), [
      ('WWW.Contoh.id', 'https://WWW.Contoh.id'),
      ('HTTP://Contoh.id/x', 'https://Contoh.id/x'),
      ('https://www.contoh.id', 'https://www.contoh.id'),
    ]);
  });

  testWidgets('alamat IP, host tanpa titik, kredensial, punycode, email, dan www di dalam kata bukan tautan', (tester) async {
    expect(
      await _tautan(
        tester,
        'http://127.0.0.1/a https://localhost/x http://user@contoh.id www. '
        'https://xn--cntoh-bya.id awww.contoh.id nama@www.contoh.id ftp://www.contoh.id http://contoh.id:8080 javascript:alert(1)',
      ),
      isEmpty,
    );
  });
}
