import 'dart:io';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/halaman/bimbel/admin/jadwal/pemilih_waktu.dart' show pilihJamBawaan;
import 'package:portal/halaman/bimbel/admin/widget_program.dart' show pilihTanggalWib;
import 'package:portal/tema.dart';

import '../bimbel/bantu/fixture_bimbel.dart' show muatFontPortal;

// Pemilih tanggal bawaan memperbesar angkanya sampai dua kali, sedangkan lebar selnya mengikuti layar: di ponsel dengan teks
// besar tanggal 20 sampai 31 terpotong menjadi "2" atau "3". Muka jam 24 jam sama: angka lingkar dalam dan luarnya bertumpuk.

void main() {
  setUpAll(muatFontPortal);

  for (final (lebar, tinggi) in const [(360.0, 740.0), (320.0, 640.0)]) {
    testWidgets('$lebar x $tinggi dengan teks dua kali: tanggal dua angka utuh dalam satu baris', (tester) async {
      tester.view.physicalSize = Size(lebar, tinggi);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buatTema(),
          builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)), child: child!),
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(onPressed: () => pilihTanggalWib(c, awal: '2026-12-24'), child: const Text('buka')),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      for (var hari = 20; hari <= 31; hari++) {
        final angka = tester.renderObject<RenderParagraph>(find.descendant(of: find.text('$hari'), matching: find.byType(RichText)));
        expect(angka.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(angka.size.width + 0.5), reason: 'tanggal $hari terpotong');
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('pemilih jam: 24 jam, dan angkanya diperbesar paling banyak 1,3 kali', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buatTema(),
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)), child: child!),
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(onPressed: () => pilihJamBawaan(c, awal: const TimeOfDay(hour: 19, minute: 0)), child: const Text('buka')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
    final data = MediaQuery.of(tester.element(find.byType(TimePickerDialog)));
    expect(data.textScaler.scale(10), 13);
    expect(data.alwaysUse24HourFormat, isTrue);
    expect(tester.takeException(), isNull);
  });

  test('setiap pemilih tanggal dan jam di lib membatasi skala teksnya', () {
    final pemakaian = RegExp(r'(?<![A-Za-z0-9_])show(Date(?:Range)?|Time)Picker\(');
    var jumlah = 0;
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final isi = f.readAsLinesSync().where((b) => !b.trimLeft().startsWith('//')).join('\n');
      for (final m in pemakaian.allMatches(isi)) {
        jumlah++;
        // Argumen panggilan ini: sampai tanda kurung penutupnya.
        var dalam = 1;
        var i = m.end;
        while (dalam > 0 && i < isi.length) {
          if (isi[i] == '(') dalam++;
          if (isi[i] == ')') dalam--;
          i++;
        }
        expect(isi.substring(m.end, i), contains(m[1] == 'Time' ? 'builder: pembungkusJam' : 'builder: pembungkusTanggal'), reason: f.path);
      }
    }
    expect(jumlah, greaterThanOrEqualTo(8));
  });
}
