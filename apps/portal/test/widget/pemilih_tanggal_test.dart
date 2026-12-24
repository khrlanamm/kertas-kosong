import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/halaman/bimbel/admin/widget_program.dart' show pilihTanggalWib;
import 'package:portal/tema.dart';

// Pemilih tanggal bawaan memperbesar angkanya sampai dua kali, sedangkan lebar selnya mengikuti layar: di ponsel dengan teks
// besar tanggal 20 sampai 31 terpotong menjadi "2" atau "3".

/// Font portal asli, supaya lebar angka terukur seperti di browser (font bawaan tes selebar 1 em per huruf).
Future<void> _muatFont() async {
  final pemuat = FontLoader(keluargaFont);
  for (final berkas in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    pemuat.addFont(File('assets/fonts/PlusJakartaSans-$berkas.ttf').readAsBytes().then(ByteData.sublistView));
  }
  await pemuat.load();
}

void main() {
  setUpAll(_muatFont);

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

  test('setiap pemilih tanggal di lib membatasi skala teksnya', () {
    final pemakaian = RegExp(r'(?<![A-Za-z0-9_])showDate(Range)?Picker\(');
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
        expect(isi.substring(m.end, i), contains('builder: pembungkusTanggal'), reason: f.path);
      }
    }
    expect(jumlah, greaterThanOrEqualTo(5));
  });
}
