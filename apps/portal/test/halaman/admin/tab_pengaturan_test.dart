import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/tab_pengaturan.dart';

import '../../bimbel/rute/bantu_rute.dart';

// Pengaturan tryout di ponsel: pilihan "Siapa yang boleh mengerjakan" memuat judul program yang panjang. Tanpa isExpanded,
// tombol dropdown selebar teks terpanjang dan meluap ke luar layar 390 px (temuan audit Safari iOS 2026-12-05).

final _ujian = Ujian(id: 'u1', judul: 'Tryout Contoh', terbit: false, buka: DateTime.utc(2027, 5, 1), tutup: DateTime.utc(2027, 5, 2), programId: 'p1');

final _program = [
  Program(
    id: 'p1',
    jenis: JenisProgram.bimbel,
    judul: 'Bimbel Intensif Ayo Kuliah Persiapan UTBK SNBT 2027 Gelombang Pertama',
    terbit: true,
    buka: DateTime.utc(2027, 1, 1),
    tutup: DateTime.utc(2027, 2, 1),
  ),
];

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('pengaturan tryout dengan judul program panjang tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        aturLayar(tester, lebar, tinggi);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [semuaProgramProvider.overrideWith((ref) => Stream.value(_program))],
            child: MaterialApp(
              builder: skalaBuilder(skala),
              home: Scaffold(body: TabPengaturan(ujian: _ujian)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final pilihan = find.text('Hanya peserta diterima: ${_program.first.judul}');
        await tester.scrollUntilVisible(pilihan, 200, scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.byType(DropdownButtonFormField<String?>)).right, lessThanOrEqualTo(lebar));
      });
    }
  }
}
