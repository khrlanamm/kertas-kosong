import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/halaman/bimbel/peserta/kartu_info.dart';
import 'package:portal/widget/bimbel/bersama/papan_peringkat.dart';

// Nomor (peringkat di papan publik dan nomor langkah di "Cara absen") tidak boleh pecah per karakter pada skala teks besar:
// kotak lebar tetap yang terlalu sempit membuat '300+' menjadi '30' lalu '0+'.

Future<void> _pasang(WidgetTester tester, Widget isi, {double skala = 1.0, double lebar = 360, double tinggi = 640}) async {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      home: Scaffold(body: SingleChildScrollView(child: isi)),
    ),
  );
}

/// Jumlah baris yang dipakai teks [f] saat ditata (tinggi teks dibagi tinggi satu baris).
int _jumlahBaris(WidgetTester tester, Finder f) {
  final p = tester.renderObject<RenderParagraph>(f);
  return (p.textSize.height / p.preferredLineHeight).round();
}

Widget _baris(String peringkat, {bool saya = false}) => BarisPapan(tampilPeringkat: peringkat, nama: 'Rani Contoh', kelas: 'A', poin: 1250, hadir: 12, saya: saya);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('BarisPapan: peringkat tetap satu baris', () {
    for (final skala in [1.0, 1.5, 2.0]) {
      for (final peringkat in ['1', '12', '100', '300+', '-']) {
        testWidgets('skala $skala, peringkat "$peringkat"', (tester) async {
          await _pasang(tester, _baris(peringkat), skala: skala);
          expect(tester.takeException(), isNull);
          expect(_jumlahBaris(tester, find.text(peringkat)), 1, reason: 'peringkat "$peringkat" pecah menjadi beberapa baris pada skala teks $skala');
        });
      }
    }

    testWidgets('baris "kamu" yang disematkan juga utuh pada skala 2.0', (tester) async {
      await _pasang(tester, _baris('300+', saya: true), skala: 2.0);
      expect(tester.takeException(), isNull);
      expect(_jumlahBaris(tester, find.text('300+')), 1);
    });

    testWidgets('peringkat pendek tetap memakai lebar minimal 48 dp seperti semula', (tester) async {
      await _pasang(tester, _baris('1'));
      final kotak = find.ancestor(of: find.text('1'), matching: find.byType(ConstrainedBox)).first;
      expect(tester.getSize(kotak).width, greaterThanOrEqualTo(48));
    });
  });

  group('PanelCaraAbsen: nomor langkah tetap satu baris', () {
    for (final skala in [1.0, 2.0, 3.0]) {
      testWidgets('skala $skala', (tester) async {
        await _pasang(tester, const PanelCaraAbsen(), skala: skala);
        await tester.tap(find.text('Cara absen'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (var i = 1; i <= PanelCaraAbsen.langkah.length; i++) {
          expect(_jumlahBaris(tester, find.text('$i.')), 1, reason: 'nomor "$i." pecah pada skala teks $skala');
        }
      });
    }
  });
}
