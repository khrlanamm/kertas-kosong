import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/olahan_skor.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/olahan_skor/kartu_olahan_skor.dart';
import 'package:portal/halaman/admin/tab_hasil.dart';
import 'package:portal/layanan/repo.dart';

import '../../bimbel/rute/bantu_rute.dart';
import 'bantu_tryout.dart';
import 'olahan_contoh.dart';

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

Future<void> _pasang(WidgetTester tester, {List<Override>? sumber, Ujian? ujian, double lebar = 1280, double tinggi = 900, double skala = 1.0}) async {
  aturLayar(tester, lebar, tinggi);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        detakProvider.overrideWith((ref) => Stream.value(DateTime.utc(2027, 5, 3))),
        ...(sumber ?? [sesiUjianProvider.overrideWith((ref, id) => Stream.value(_tiga))]),
      ],
      child: MaterialApp(builder: skalaBuilder(skala), home: Scaffold(body: TabHasil(ujian: ujian ?? _ujian))),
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

/// Hanya catatan pengawasan satu peserta.
class _RepoJejak implements Repo {
  _RepoJejak(this.jejak);

  final ({List<CatatanPengawasan> catatan, bool penuh}) jejak;

  @override
  Future<({List<CatatanPengawasan> catatan, bool penuh})> ambilJejak(String sesiId) async => jejak;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

  testWidgets('catatan pengawasan: kejadian dan waktunya, dan batas penyimpanannya disebut bila tercapai', (tester) async {
    for (final penuh in [false, true]) {
      await _pasang(
        tester,
        sumber: [
          sesiUjianProvider.overrideWith((ref, id) => Stream.value(_tiga)),
          repoProvider.overrideWithValue(_RepoJejak((catatan: [(subtesId: 'pk', jenis: 'salin', waktu: DateTime.utc(2027, 5, 3, 4))], penuh: penuh))),
        ],
      );
      await _ketuk(tester, find.widgetWithText(TextButton, '2'));
      expect(find.text('Catatan pengawasan: Budi'), findsOneWidget);
      expect(find.text('Mencoba menyalin'), findsOneWidget);
      expect(find.text('Hanya 300 catatan pertama tiap subtes yang disimpan.'), penuh ? findsOneWidget : findsNothing);
    }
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

  group('metode IRT', () {
    // Sebelum terbit, sesi hanya memuat jumlah benar.
    const sesiTanpaSkor = Sesi(
      id: 's1',
      uid: 'uid-1',
      ujianId: 'u1',
      nama: 'Ani',
      selesai: true,
      hasil: {'pu': HasilSubtes(benar: 21, jumlah: 30, kosong: 2), 'pk': HasilSubtes(benar: 9, jumlah: 20, kosong: 0)},
      totalBenar: 30,
    );

    Future<FungsiSkorPalsu> pasang(WidgetTester tester, {Map<String, Object?>? olahan, Ujian? ujian}) async {
      final fungsi = FungsiSkorPalsu();
      await _pasang(
        tester,
        tinggi: 4000,
        ujian: ujian ?? ujianIrt(),
        sumber: [
          sesiUjianProvider.overrideWith((ref, id) => Stream.value(const [sesiTanpaSkor])),
          olahanSkorProvider.overrideWith((ref, id) => Stream.value(olahan == null ? null : OlahanSkor.dariMap(olahan))),
          fungsiProvider.overrideWithValue(fungsi),
        ],
      );
      return fungsi;
    }

    testWidgets('Hitung skor membuat pratinjau dulu; tabel hanya memuat jumlah benar', (tester) async {
      final fungsi = await pasang(tester);
      expect(find.byType(KartuOlahanSkor), findsOneWidget);
      expect(find.text('21/30'), findsOneWidget);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Hitung skor'));
      expect(find.textContaining('Skor peserta tidak berubah sampai kamu menerbitkannya.'), findsOneWidget);
      expect(find.textContaining('skor berbobot'), findsNothing);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Hitung'));
      expect(fungsi.panggilan, ['hitung u1']);
      expect(find.text('Pratinjau skor 25 peserta siap. Periksa dulu, lalu terbitkan.'), findsOneWidget);
    });

    testWidgets('penjelasan skor menyebut perkiraan dan perbandingan antartryout', (tester) async {
      await pasang(tester);
      await _ketuk(tester, find.byTooltip('Cara skor dihitung'));
      expect(find.textContaining('bukan skor resmi SNPMB'), findsOneWidget);
      expect(find.textContaining('skor Tryout 1 dan Tryout 2 tidak bisa dibandingkan langsung'), findsOneWidget);
      expect(find.textContaining('Skor berbobot'), findsNothing);
    });

    testWidgets('hitung ulang memperingatkan bila mengganti pratinjau yang ditahan atau olahan developer', (tester) async {
      await pasang(tester, olahan: olahanContoh(lain: {'keadaan': 'ditahan', 'catatanTahan': 'x'}));
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Hitung ulang skor'));
      expect(find.textContaining('Pratinjau yang sedang ditahan akan diganti'), findsOneWidget);

      await pasang(tester, olahan: olahanContoh(lain: {'sumber': 'developer'}));
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Hitung ulang skor'));
      expect(find.textContaining('Hasil olahan developer akan diganti'), findsOneWidget);
    });

    testWidgets('sudah terbit: labelnya terbit, bukan dihitung', (tester) async {
      await pasang(
        tester,
        ujian: ujianIrt(skorDihitung: DateTime.utc(2027, 5, 2, 4)),
        olahan: olahanContoh(lain: {'keadaan': 'terbit', 'terbit': {'versi': 'v2'}}),
      );
      expect(find.textContaining('Skor terbit 2 Mei 2027'), findsOneWidget);
      expect(find.textContaining('Skor dihitung 2 Mei'), findsNothing);
    });
  });

  testWidgets('metode bobot: tanpa kartu pratinjau, Hitung skor langsung menulis skor', (tester) async {
    final fungsi = FungsiSkorPalsu()..pratinjau = false;
    await _pasang(
      tester,
      sumber: [
        sesiUjianProvider.overrideWith((ref, id) => Stream.value(_tiga)),
        fungsiProvider.overrideWithValue(fungsi),
      ],
    );
    expect(find.byType(KartuOlahanSkor), findsNothing);
    await _ketuk(tester, find.widgetWithText(FilledButton, 'Hitung skor'));
    expect(find.textContaining('skor berbobot (200-1000)'), findsOneWidget);
    await _ketuk(tester, find.widgetWithText(FilledButton, 'Hitung'));
    expect(find.text('Skor 25 peserta sudah dihitung.'), findsOneWidget);
  });

  testWidgets('merilis pembahasan menyebut peserta yang masih mengerjakan', (tester) async {
    const sesi = [
      Sesi(id: 's1', uid: 'uid-1', ujianId: 'u1', nama: 'Ani', subtesAktif: 'pk'),
      Sesi(id: 's2', uid: 'uid-2', ujianId: 'u1', nama: 'Budi', subtesSelesai: ['pk'], selesai: true),
    ];
    await _pasang(tester, sumber: [sesiUjianProvider.overrideWith((ref, id) => Stream.value(sesi))]);
    await _ketuk(tester, find.byKey(const ValueKey('rilis-pembahasan')));
    expect(find.textContaining('1 peserta masih tercatat mengerjakan.'), findsOneWidget);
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
