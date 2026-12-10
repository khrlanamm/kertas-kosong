import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/tab_hasil.dart';

import '../../bimbel/rute/bantu_rute.dart';
import 'bantu_tryout.dart';

// Tab Hasil tryout: kolom "#" tetap peringkat walau tabel diurutkan ulang, cari nama atau sekolah, chip "Belum selesai" dan
// "Ada pelanggaran" berhitungan, penjelasan skor di balik ikon info, dan galat ramah dengan Coba lagi.

final _ujian = ujianContoh();

Sesi _sesi(String id, String nama, String sekolah, {required bool selesai, double? skor, int benar = 0, int pelanggaran = 0}) => Sesi(
  id: id,
  uid: 'uid-$id',
  ujianId: _ujian.id,
  nama: nama,
  sekolah: sekolah,
  selesai: selesai,
  hasil: {'pk': HasilSubtes(benar: benar, jumlah: 20, skor: skor)},
  totalBenar: benar,
  skorRata: skor,
  pelanggaran: pelanggaran,
);

// Peringkat: Ani (700), Budi (650), Citra (belum berskor).
final _tiga = [
  _sesi('s-citra', 'Citra', 'SMA Satu', selesai: false, benar: 5, pelanggaran: 1),
  _sesi('s-budi', 'Budi', 'SMA Dua', selesai: true, skor: 650, benar: 18, pelanggaran: 2),
  _sesi('s-ani', 'Ani', 'SMA Satu', selesai: true, skor: 700, benar: 15),
];

Future<void> _pasang(WidgetTester tester, {List<Override>? sumber, double lebar = 1280, double tinggi = 900, double skala = 1.0}) async {
  aturLayar(tester, lebar, tinggi);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        detakProvider.overrideWith((ref) => Stream.value(DateTime.utc(2027, 5, 3))),
        ...(sumber ?? [sesiUjianProvider.overrideWith((ref, id) => Stream.value(_tiga))]),
      ],
      child: MaterialApp(builder: skalaBuilder(skala), home: Scaffold(body: TabHasil(ujian: _ujian))),
    ),
  );
  await tester.pumpAndSettle();
}

/// Nama peserta menurut urutan baris tabel, beserta angka di kolom "#".
List<(String, String)> _baris(WidgetTester tester) {
  final tabel = tester.widget<DataTable>(find.byType(DataTable));
  return [
    for (final r in tabel.rows)
      (
        ((r.cells[1].child as Row).children.first as Text).data!,
        (r.cells[0].child as Text).data!,
      ),
  ];
}

Finder _chip(String kunci) => find.byKey(ValueKey('saring-hasil-$kunci'));

String _label(WidgetTester tester, String kunci) => (tester.widget<ChoiceChip>(_chip(kunci)).label as Text).data!;

Future<void> _ketuk(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  testWidgets('awal: urutan peringkat; urut kolom mengubah baris tetapi # tetap peringkat', (tester) async {
    await _pasang(tester);
    expect(_baris(tester), [('Ani', '1'), ('Budi', '2'), ('Citra', '3')]);

    await _ketuk(tester, find.text('Nama'));
    expect(_baris(tester), [('Ani', '1'), ('Budi', '2'), ('Citra', '3')]);
    await _ketuk(tester, find.text('Nama'));
    expect(_baris(tester), [('Citra', '3'), ('Budi', '2'), ('Ani', '1')], reason: 'ketuk kedua: menurun');

    await _ketuk(tester, find.text('Benar'));
    expect(_baris(tester), [('Citra', '3'), ('Ani', '1'), ('Budi', '2')]);

    await _ketuk(tester, find.text('Pelanggaran'));
    expect(_baris(tester), [('Ani', '1'), ('Citra', '3'), ('Budi', '2')]);

    await _ketuk(tester, find.text('Skor'));
    expect(_baris(tester), [('Citra', '3'), ('Budi', '2'), ('Ani', '1')]);

    // Indeks kolom urut bergeser sebanyak jumlah subtes (satu subtes: Skor di indeks 4 + 1).
    expect(tester.widget<DataTable>(find.byType(DataTable)).sortColumnIndex, 5);
  });

  testWidgets('cari nama atau sekolah; chip berhitungan; tidak cocok lalu Tampilkan semua', (tester) async {
    await _pasang(tester);
    expect(_label(tester, 'semua'), 'Semua (3)');
    expect(_label(tester, 'belum-selesai'), 'Belum selesai (1)');
    expect(_label(tester, 'pelanggaran'), 'Ada pelanggaran (2)');
    expect(find.text('Menampilkan 3 dari 3 peserta.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('cari-hasil')), 'sma satu');
    await tester.pumpAndSettle();
    expect(_baris(tester), [('Ani', '1'), ('Citra', '3')]);
    expect(_label(tester, 'pelanggaran'), 'Ada pelanggaran (1)');

    await _ketuk(tester, _chip('pelanggaran'));
    expect(_baris(tester), [('Citra', '3')]);
    expect(find.text('Menampilkan 1 dari 3 peserta.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('cari-hasil')), 'ani');
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada yang cocok'), findsOneWidget);
    expect(find.byType(DataTable), findsNothing);
    await _ketuk(tester, find.text('Tampilkan semua'));
    expect(_baris(tester), [('Ani', '1'), ('Budi', '2'), ('Citra', '3')]);
  });

  testWidgets('penjelasan skor di balik ikon info', (tester) async {
    await _pasang(tester);
    expect(find.textContaining('Skor berbobot memberi nilai lebih'), findsNothing);
    await _ketuk(tester, find.byTooltip('Cara skor dihitung'));
    expect(find.text('Cara skor dihitung'), findsWidgets);
    expect(find.textContaining('Skor berbobot memberi nilai lebih pada soal yang jarang dijawab benar'), findsOneWidget);
    expect(find.textContaining('Ini perkiraan, bukan IRT resmi.'), findsOneWidget);
    await _ketuk(tester, find.widgetWithText(FilledButton, 'Tutup'));
    expect(find.textContaining('Skor berbobot'), findsNothing);
  });

  testWidgets('belum ada peserta: tanpa kolom cari', (tester) async {
    await _pasang(tester, sumber: [sesiUjianProvider.overrideWith((ref, id) => Stream.value(const <Sesi>[]))]);
    expect(find.text('Belum ada peserta'), findsOneWidget);
    expect(find.byKey(const ValueKey('cari-hasil')), findsNothing);
  });

  testWidgets('galat memuat: pesan ramah dan Coba lagi', (tester) async {
    var gagal = true;
    await _pasang(tester, sumber: [
      sesiUjianProvider.overrideWith((ref, id) => gagal ? Stream<List<Sesi>>.error(Exception('permission-denied')) : Stream.value(_tiga)),
    ]);
    expect(find.textContaining('Exception'), findsNothing);
    gagal = false;
    await _ketuk(tester, find.text('Coba lagi'));
    expect(_baris(tester), hasLength(3));
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        await _pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
