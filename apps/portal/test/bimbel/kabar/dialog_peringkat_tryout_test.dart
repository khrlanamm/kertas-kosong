import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart' show Sesi, Ujian;
import 'package:portal/data/providers.dart' show semuaUjianProvider, sesiUjianProvider;
import 'package:portal/halaman/bimbel/admin/kabar/dialog_peringkat_tryout.dart';

import '../admin/bantu_langkah.dart' show isi, ketuk;
import '../bantu/fixture_bimbel.dart' show idProgramContoh;
import '../bersama/bantu_bersama.dart' show aturLayar;

// Dialog "Sisipkan peringkat tryout" di editor kabar: peserta yang seri di batas jumlah teratas ikut.

final _tryout = Ujian(id: 'u1', judul: 'Tryout Akbar 1', terbit: true, buka: DateTime.utc(2027, 3, 1), tutup: DateTime.utc(2027, 3, 2), programId: idProgramContoh);

const _sesi = [
  Sesi(id: 's1', uid: 'a', ujianId: 'u1', nama: 'Alya', skorRata: 700, totalBenar: 45),
  Sesi(id: 's2', uid: 'b', ujianId: 'u1', nama: 'Bagas', skorRata: 650, totalBenar: 40),
  Sesi(id: 's3', uid: 'c', ujianId: 'u1', nama: 'Citra', skorRata: 650, totalBenar: 40),
];

Future<void> _buka(WidgetTester tester) async {
  aturLayar(tester, 800, 1000);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        semuaUjianProvider.overrideWith((ref) => Stream.value([_tryout])),
        sesiUjianProvider.overrideWith((ref, id) => Stream.value(_sesi)),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(onPressed: () => tampilkanDialogPeringkatTryout(context, programId: idProgramContoh), child: const Text('Buka')),
          ),
        ),
      ),
    ),
  );
  await ketuk(tester, find.text('Buka'));
}

Future<void> _pilih(WidgetTester tester) async {
  await ketuk(tester, find.byType(DropdownButtonFormField<String>));
  await ketuk(tester, find.text('Tryout Akbar 1').last);
}

void main() {
  testWidgets('yang skornya sama dengan orang terakhir ikut di tabel, dan dialognya memberi tahu (A-225)', (tester) async {
    await _buka(tester);
    await _pilih(tester);
    expect(find.text('Termasuk peserta lain yang skornya sama.'), findsNothing);
    await isi(tester, find.widgetWithText(TextField, 'Jumlah teratas'), '2');
    expect(find.text('Citra'), findsOneWidget);
    expect(find.text('Termasuk peserta lain yang skornya sama.'), findsOneWidget);
    await isi(tester, find.widgetWithText(TextField, 'Jumlah teratas'), '1');
    expect(find.text('Bagas'), findsNothing);
    expect(find.text('Termasuk peserta lain yang skornya sama.'), findsNothing);
  });
}
