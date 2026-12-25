import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/widget/kartu_bagian.dart';
import 'package:portal/widget/umum.dart';

import '../bimbel/bantu/bantu_telusur.dart' show kotakSimpul;
import '../bimbel/bersama/bantu_bersama.dart' show aturLayar;

void main() {
  // Satu-satunya baris yang bisa ditekan di dalam kartu dulu menyatu dengan kartunya: sasarannya sebesar kartu dan tautan di
  // bawahnya terbaca sebagai bagian tombol itu. Semua teks kartu juga menjadi satu kalimat yang dibacakan sebelum judulnya.
  for (final penekanan in [false, true]) {
    testWidgets('isi kartu dibacakan satu per satu menurut urutannya, penekanan $penekanan', (tester) async {
      aturLayar(tester, 390, 844);
      final semantik = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: KartuBagian(
              judul: 'Judul kartu',
              keterangan: 'Keterangan kartu',
              ikon: Icons.star,
              penekanan: penekanan,
              aksi: const Label('Terjadwal'),
              tautan: TextButton(onPressed: () {}, child: const Text('Tautan kartu')),
              child: Column(
                children: [
                  const Text('Teks satu'),
                  const Text('Teks dua'),
                  ListTile(title: const Text('Baris'), onTap: () {}),
                ],
              ),
            ),
          ),
        ),
      );
      final urutan = <String>[];
      bool kumpulkan(SemanticsNode n) {
        if (n.label.isNotEmpty) urutan.add(n.label);
        n.visitChildren(kumpulkan);
        return true;
      }

      kumpulkan(tester.binding.renderViews.single.owner!.semanticsOwner!.rootSemanticsNode!);
      expect(urutan, ['Judul kartu', 'Keterangan kartu', 'Terjadwal', 'Teks satu', 'Teks dua', 'Baris', 'Tautan kartu']);
      final baris = find.semantics.byLabel('Baris').evaluate().single;
      expect(kotakSimpul(baris), rectMoreOrLessEquals(tester.getRect(find.byType(ListTile))));
      semantik.dispose();
    });
  }
}
