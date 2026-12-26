import 'dart:ui' show PointerDeviceKind;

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
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/repo.dart';
import 'package:portal/tema.dart' show Warna, buatTema;

import '../../bimbel/bantu/bantu_telusur.dart' show periksaNamaTombol;
import '../../bimbel/bantu/fixture_bimbel.dart' show muatFontPortal;
import '../../bimbel/rute/bantu_rute.dart';
import 'bantu_tryout.dart';
import 'olahan_contoh.dart';

// Tab Hasil tryout: kolom "#" tetap peringkat walau tabel diurutkan ulang, cari nama atau sekolah, chip "Belum selesai" dan
// "Ada pelanggaran" berhitungan, penjelasan skor di balik ikon info, dan galat ramah dengan Coba lagi. Tombol Bantu peserta, Skor,
// dan Pelanggaran ada di layar tanpa menggeser tabel; skor cara lama bisa ditarik.

final _ujian = ujianContoh();

Sesi _sesi(String id, String nama, String sekolah, {required bool selesai, double? skor, int benar = 0, int pelanggaran = 0}) => Sesi(
  id: id,
  uid: 'uid-$id',
  ujianId: _ujian.id,
  nama: nama,
  sekolah: sekolah,
  selesai: selesai,
  subtesSelesai: [if (selesai) 'pk'],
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

Future<void> _pasang(
  WidgetTester tester, {
  List<Override>? sumber,
  Ujian? ujian,
  double lebar = 1280,
  double tinggi = 900,
  double skala = 1.0,
  ThemeData? tema,
}) async {
  aturLayar(tester, lebar, tinggi);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        detakProvider.overrideWith((ref) => Stream.value(DateTime.utc(2027, 5, 3))),
        ...(sumber ?? [sesiUjianProvider.overrideWith((ref, id) => Stream.value(_tiga))]),
      ],
      child: MaterialApp(theme: tema, builder: skalaBuilder(skala), home: Scaffold(body: TabHasil(ujian: ujian ?? _ujian))),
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
        (r.cells[1].child as Row).children.whereType<Text>().first.data!,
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
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await muatFontPortal();
  });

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

    final tabel = tester.widget<DataTable>(find.byType(DataTable));
    expect((tabel.columns[tabel.sortColumnIndex!].label as Text).data, 'Skor');
  });

  testWidgets('skor dan jumlah benar yang sama berbagi nomor peringkat; peserta tanpa hasil tidak bernomor (A-225)', (tester) async {
    await _pasang(
      tester,
      sumber: [
        sesiUjianProvider.overrideWith(
          (ref, id) => Stream.value([
            _sesi('s-dimas', 'Dimas', 'SMA Dua', selesai: true, skor: 650, benar: 18),
            _sesi('s-ani', 'Ani', 'SMA Satu', selesai: true, skor: 700, benar: 20),
            _sesi('s-citra', 'Citra', 'SMA Satu', selesai: true, skor: 600, benar: 15),
            _sesi('s-budi', 'Budi', 'SMA Dua', selesai: true, skor: 650, benar: 18),
            const Sesi(id: 's-eka', uid: 'uid-eka', ujianId: 'u1', nama: 'Eka', subtesAktif: 'pk'),
          ]),
        ),
      ],
    );
    expect(_baris(tester), [('Ani', '1'), ('Budi', '2'), ('Dimas', '2'), ('Citra', '4'), ('Eka', '-')]);
    await _ketuk(tester, find.text('Skor'));
    await _ketuk(tester, find.text('Skor'));
    expect(_baris(tester), [('Ani', '1'), ('Dimas', '2'), ('Budi', '2'), ('Citra', '4'), ('Eka', '-')], reason: 'menurun: yang seri terbalik');
  });

  group('tryout tujuh subtes: yang paling sering dicari tampil tanpa menggeser tabel (A-224)', () {
    const singkatan = ['PU', 'PPU', 'PBM', 'PK', 'LIP', 'LBE', 'PM'];
    final ujian = Ujian(
      id: 'u1',
      judul: 'Tryout Contoh',
      terbit: true,
      buka: DateTime.utc(2027, 5, 1),
      tutup: DateTime.utc(2027, 5, 2),
      subtes: [for (final s in singkatan) Subtes(id: s, nama: 'Subtes $s', singkatan: s, durasiDetik: 1200)],
    );
    final sesi = [
      for (final (i, nama) in ['Muhammad Rizky Ramadhan', 'Siti Aminah', 'Budi'].indexed)
        Sesi(
          id: 's$i',
          uid: 'uid-$i',
          ujianId: 'u1',
          nama: nama,
          sekolah: 'SMA Negeri 1 Manyar Gresik',
          subtesAktif: i == 0 ? 'PM' : null,
          hasil: {for (final s in singkatan) s: HasilSubtes(benar: 12 - i, jumlah: 20, skor: 612)},
          totalBenar: 84 - i,
          skorRata: 700.0 - i,
          pelanggaran: i,
        ),
    ];
    final bantu = find.byTooltip(RegExp('^Bantu .+: tambah waktu, buka ulang, atau ulang subtes\$'));
    // Rel menu admin memakan tepi kiri layar lebar.
    const lebarRel = 100.0;

    Future<void> pasang(WidgetTester tester, double lebar, double tinggi) async {
      await _pasang(
        tester,
        lebar: lebar,
        tinggi: tinggi,
        ujian: ujian,
        tema: buatTema(),
        sumber: [sesiUjianProvider.overrideWith((ref, id) => Stream.value(sesi))],
      );
      // Hanya digulir ke bawah: `ensureVisible` ikut menggeser tabelnya mendatar.
      final gulir = tester.state<ScrollableState>(find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first).position;
      gulir.jumpTo(gulir.maxScrollExtent);
      await tester.pumpAndSettle();
    }

    for (final (lebar, tinggi) in const [(1440.0, 900.0), (1366.0, 650.0), (390.0, 844.0)]) {
      testWidgets('$lebar x $tinggi: tombol Bantu peserta ada di awal sel nama', (tester) async {
        await pasang(tester, lebar, tinggi);
        expect(find.text('Bantuan'), findsNothing);
        expect(tester.getRect(bantu.first).left, greaterThanOrEqualTo(0));
        expect(tester.getRect(bantu.first).right, lessThanOrEqualTo(lebar));
        expect(tester.getRect(bantu.first).right, lessThanOrEqualTo(tester.getRect(find.text('Muhammad Rizky Ramadhan')).left));
        await tester.tap(bantu.first);
        await tester.pumpAndSettle();
        expect(find.text('Bantu Muhammad Rizky Ramadhan'), findsOneWidget);
      });
    }

    testWidgets('pembaca layar: tombol Bantu menyebut pesertanya (A-205)', (tester) async {
      final semantik = tester.ensureSemantics();
      await pasang(tester, 1440, 900);
      periksaNamaTombol([for (final x in sesi) 'Bantu ${x.nama}: tambah waktu, buka ulang, atau ulang subtes']);
      semantik.dispose();
    });

    testWidgets('laptop 1366: Skor, Benar, dan Pelanggaran di sebelah nama; sekolah dan subtes sesudahnya', (tester) async {
      await pasang(tester, 1366, 650);
      final tabel = tester.widget<DataTable>(find.byType(DataTable));
      expect([for (final k in tabel.columns) (k.label as Text).data], ['#', 'Nama', 'Skor', 'Benar', 'Pelanggaran', 'Sekolah atau kampus', ...singkatan]);
      for (final kolom in ['Skor', 'Benar', 'Pelanggaran']) {
        expect(tester.getRect(find.text(kolom)).right, lessThanOrEqualTo(1366 - lebarRel), reason: kolom);
      }
    });

    testWidgets('batang gulirnya selalu tampil, dan tabelnya bisa ditarik dengan mouse', (tester) async {
      await pasang(tester, 1366, 650);
      final batang = tester.widget<Scrollbar>(find.ancestor(of: find.byType(DataTable), matching: find.byType(Scrollbar)));
      expect(batang.thumbVisibility, isTrue);
      final kolomAkhir = find.text('PM');
      expect(tester.getRect(kolomAkhir).left, greaterThan(1366), reason: 'tabelnya memang lebih lebar daripada layar');
      final mouse = await tester.startGesture(tester.getCenter(find.text('Siti Aminah')), kind: PointerDeviceKind.mouse);
      for (var i = 0; i < 20; i++) {
        await mouse.moveBy(const Offset(-60, 0));
        await tester.pump();
      }
      await mouse.up();
      await tester.pumpAndSettle();
      expect(tester.getRect(kolomAkhir).right, lessThanOrEqualTo(1366));
    });
  });

  group('kolom Pelanggaran selama tryout berjalan (A-224)', () {
    final keterangan = find.textContaining('Kolom Pelanggaran baru bertambah setelah subtes dikumpulkan.');
    Ujian ujian({required bool ditutup, bool pengawasan = true}) => Ujian(
      id: 'u1',
      judul: 'Tryout Contoh',
      terbit: true,
      buka: DateTime.utc(2027, 5, 1),
      tutup: DateTime.utc(2027, 5, ditutup ? 2 : 30),
      subtes: _ujian.subtes,
      pengaturan: PengaturanUjian(pengawasan: pengawasan),
    );
    const sesi = [
      Sesi(id: 's1', uid: 'uid-1', ujianId: 'u1', nama: 'Ani', subtesAktif: 'pk'),
      Sesi(id: 's2', uid: 'uid-2', ujianId: 'u1', nama: 'Budi', subtesSelesai: ['pk'], selesai: true),
      Sesi(id: 's3', uid: 'uid-3', ujianId: 'u1', nama: 'Citra', subtesSelesai: ['pk'], selesai: true, pelanggaran: 2),
    ];
    final sel = find.byTooltip('Lihat catatan pengawasan');

    testWidgets('catatan peserta yang masih mengerjakan bisa dibuka walau angkanya 0', (tester) async {
      await _pasang(
        tester,
        ujian: ujian(ditutup: false),
        sumber: [
          sesiUjianProvider.overrideWith((ref, id) => Stream.value(sesi)),
          repoProvider.overrideWithValue(_RepoJejak((catatan: [(subtesId: 'pk', jenis: 'salin', waktu: DateTime.utc(2027, 5, 3, 4))], penuh: false))),
        ],
      );
      expect(sel, findsNWidgets(2), reason: 'Budi sudah selesai tanpa pelanggaran');
      Color? warna(String angka) =>
          tester.widget<TextButton>(find.widgetWithText(TextButton, angka)).style?.foregroundColor?.resolve(const <WidgetState>{});
      expect(warna('2'), Warna.salah);
      expect(warna('0'), isNot(Warna.salah), reason: 'nol bukan tanda bahaya');
      await _ketuk(tester, find.widgetWithText(TextButton, '0'));
      expect(find.text('Catatan pengawasan: Ani'), findsOneWidget);
      expect(find.text('Mencoba menyalin'), findsOneWidget);
    });

    testWidgets('keterangannya tampil selama tryout belum ditutup dan pengawasannya menyala', (tester) async {
      for (final (u, tampil) in [(ujian(ditutup: false), true), (ujian(ditutup: true), false), (ujian(ditutup: false, pengawasan: false), false)]) {
        await _pasang(tester, ujian: u, sumber: [sesiUjianProvider.overrideWith((ref, id) => Stream.value(sesi))]);
        expect(keterangan, tampil ? findsOneWidget : findsNothing);
      }
    });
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

  testWidgets('subtes ditambah sesudah peserta selesai: ia dihitung belum selesai lagi (A-224)', (tester) async {
    final susulan = Ujian(
      id: 'u1',
      judul: 'Tryout Contoh',
      terbit: true,
      buka: DateTime.utc(2027, 5, 1),
      tutup: DateTime.utc(2027, 5, 30),
      subtes: [..._ujian.subtes, const Subtes(id: 'susulan', nama: 'Subtes Susulan', durasiDetik: 600)],
    );
    await _pasang(tester, ujian: susulan);
    expect(find.text('0 selesai'), findsOneWidget);
    expect(find.text('belum selesai'), findsNWidgets(3));
    expect(_label(tester, 'belum-selesai'), 'Belum selesai (3)');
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

  testWidgets('skor penuh ditulis tanpa titik ribuan, di kolom Skor dan di kolom subtes (A-224)', (tester) async {
    await _pasang(
      tester,
      sumber: [
        sesiUjianProvider.overrideWith((ref, id) => Stream.value([_sesi('s-ani', 'Ani', 'SMA Satu', selesai: true, skor: 1000, benar: 20)])),
      ],
    );
    expect(find.text('1000,00'), findsOneWidget);
    expect(find.text('1000 (20)'), findsOneWidget);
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
      subtesSelesai: ['pu', 'pk'],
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
      expect(find.widgetWithText(OutlinedButton, 'Tarik skor'), findsOneWidget, reason: 'hanya di kartu pratinjau');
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

  group('metode bobot: skornya langsung tampil ke peserta, dan bisa ditarik (A-224)', () {
    final tarik = find.widgetWithText(OutlinedButton, 'Tarik skor');
    Ujian ujian({DateTime? skorDihitung, MetodeSkor skorMetode = MetodeSkor.bobot}) => Ujian(
      id: 'u1',
      judul: 'Tryout Contoh',
      terbit: true,
      buka: DateTime.utc(2027, 5, 1),
      tutup: DateTime.utc(2027, 5, 2),
      subtes: _ujian.subtes,
      skorDihitung: skorDihitung,
      skorMetode: skorMetode,
    );

    Future<FungsiSkorPalsu> pasang(WidgetTester tester, Ujian u) async {
      final fungsi = FungsiSkorPalsu()..pratinjau = false;
      await _pasang(
        tester,
        ujian: u,
        sumber: [
          sesiUjianProvider.overrideWith((ref, id) => Stream.value(_tiga)),
          olahanSkorProvider.overrideWith((ref, id) => Stream.value(OlahanSkor.dariMap(olahanContoh()))),
          fungsiProvider.overrideWithValue(fungsi),
        ],
      );
      return fungsi;
    }

    testWidgets('dialog Hitung menyebut berapa peserta yang langsung melihatnya, dan skor yang diganti', (tester) async {
      await pasang(tester, ujian());
      expect(tarik, findsNothing);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Hitung skor'));
      expect(find.textContaining('Skor langsung tampil ke 3 peserta, tanpa pratinjau. Kamu bisa menghitung ulang'), findsOneWidget);
      expect(find.textContaining('akan diganti'), findsNothing);

      // Metodenya diganti sesudah skor IRT terbit.
      await pasang(tester, ujian(skorDihitung: DateTime.utc(2027, 5, 2, 4), skorMetode: MetodeSkor.irt));
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Hitung ulang skor'));
      expect(find.textContaining('Skor Estimasi skala UTBK (IRT) yang sekarang tampil akan diganti.'), findsOneWidget);
    });

    testWidgets('Tarik skor bertanya dulu; Batal tidak menarik apa pun', (tester) async {
      final fungsi = await pasang(tester, ujian(skorDihitung: DateTime.utc(2027, 5, 2, 4)));
      await _ketuk(tester, tarik);
      expect(find.text('Tarik skor?'), findsOneWidget);
      expect(find.textContaining('Skor dihapus dari halaman semua peserta, dan jumlah benarnya tetap ada.'), findsOneWidget);
      await _ketuk(tester, find.text('Batal'));
      expect(fungsi.panggilan, isEmpty);
      await _ketuk(tester, tarik);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Tarik'));
      expect(fungsi.panggilan, ['tarik u1']);
      expect(find.text('Skor 25 peserta ditarik.'), findsOneWidget);
    });

    testWidgets('gagal ditarik: alasannya tampil dan bisa dicoba lagi', (tester) async {
      final fungsi = await pasang(tester, ujian(skorDihitung: DateTime.utc(2027, 5, 2, 4)));
      fungsi.galat = const GalatBimbel(kode: 'failed-precondition', pesan: 'Skor sedang dihitung.');
      await _ketuk(tester, tarik);
      await _ketuk(tester, find.widgetWithText(FilledButton, 'Tarik'));
      expect(find.text('Skor sedang dihitung.'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(tarik).onPressed, isNotNull);
    });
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
