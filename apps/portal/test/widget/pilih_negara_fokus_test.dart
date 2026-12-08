import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/widget/pilih_negara.dart';

void main() {
  testWidgets('kolom negara menandai fokus keyboard dan mendapat fokusnya lagi setelah memilih', (tester) async {
    String? dipilih;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: KolomNegara(nilai: null, daftar: const ['Jepang', 'Malaysia'], onChanged: (v) => dipilih = v, pesanKosong: 'Pilih negara.'),
        ),
      ),
    );
    bool terfokus() => tester.widget<InputDecorator>(find.byType(InputDecorator).first).isFocused;
    expect(terfokus(), isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(terfokus(), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Malaysia'));
    await tester.pumpAndSettle();

    expect(dipilih, 'Malaysia');
    expect(terfokus(), isTrue);
  });
}
