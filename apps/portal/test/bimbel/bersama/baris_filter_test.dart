import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/widget/bimbel/bersama/komponen_umum.dart';

import '../rute/bantu_rute.dart';

// Filter Perpustakaan dan Jadwal di ponsel: empat dropdown bertumpuk selebar layar memakan separuh layar Safari (temuan audit
// iOS 2026-12-05). Mode `rapat` menaruh dua filter sebaris di bawah lebar 600, kecuali teks diperbesar.

const _label = ['Kelompokkan', 'Mapel', 'Kelas', 'Fase'];

Future<void> _pasang(WidgetTester tester, {required double lebar, double skala = 1.0, bool rapat = true}) async {
  aturLayar(tester, lebar, 844);
  await tester.pumpWidget(
    MaterialApp(
      builder: skalaBuilder(skala),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: BarisFilter(
            rapat: rapat,
            anak: [
              for (final l in _label)
                DropdownFilter<String>(label: l, nilai: '', opsi: [('', 'Semua ${l.toLowerCase()}'), ('x', 'Pengetahuan Kuantitatif dan Penalaran')], padaUbah: (_) {}),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

double _atas(WidgetTester tester, String label) => tester.getTopLeft(find.widgetWithText(DropdownFilter<String>, label)).dy;

void main() {
  testWidgets('ponsel 390: dua filter sebaris', (tester) async {
    await _pasang(tester, lebar: 390);
    expect(_atas(tester, 'Mapel'), _atas(tester, 'Kelompokkan'));
    expect(_atas(tester, 'Fase'), _atas(tester, 'Kelas'));
    expect(_atas(tester, 'Kelas'), greaterThan(_atas(tester, 'Kelompokkan')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('ponsel 360 dengan pilihan panjang: tanpa overflow', (tester) async {
    await _pasang(tester, lebar: 360);
    expect(_atas(tester, 'Mapel'), _atas(tester, 'Kelompokkan'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('teks diperbesar 2x: tetap bertumpuk', (tester) async {
    await _pasang(tester, lebar: 390, skala: 2);
    expect(_atas(tester, 'Mapel'), greaterThan(_atas(tester, 'Kelompokkan')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('tanpa rapat: ponsel tetap bertumpuk seperti sebelumnya', (tester) async {
    await _pasang(tester, lebar: 390, rapat: false);
    expect(_atas(tester, 'Mapel'), greaterThan(_atas(tester, 'Kelompokkan')));
  });

  testWidgets('layar lebar tidak berubah: semua sebaris', (tester) async {
    await _pasang(tester, lebar: 1280);
    for (final l in _label) {
      expect(_atas(tester, l), _atas(tester, 'Kelompokkan'), reason: l);
    }
  });
}
