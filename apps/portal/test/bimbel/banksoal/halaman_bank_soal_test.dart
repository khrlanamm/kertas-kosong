import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../rute/bantu_rute.dart';
import 'bantu_bank.dart';
import '../bantu/bantu_telusur.dart';

SoalBank _b(String id, StatusBank status, String teks, int menit, {String mapel = 'pk', String penulis = 'Budi Contoh', List<Map<String, String>> dipakai = const []}) => butirLengkap(
  id,
  status,
  teks: teks,
  penulisNama: penulis,
  timpa: {'mapel': mapel, 'diperbarui': Timestamp.fromDate(DateTime.utc(2027, 3, 10, 1, menit)), 'dipakaiDi': dipakai},
);

final _diajukan = [
  _b('d1', StatusBank.diajukan, 'Soal diajukan tentang pecahan', 9, penulis: 'Budi Contoh'),
  _b('d2', StatusBank.diajukan, 'Soal diajukan tentang peluang', 8, mapel: 'pm', penulis: 'Sari Contoh'),
];
final _revisi = [_b('r1', StatusBank.perluRevisi, 'Soal perlu revisi tentang grafik', 7)];
final _disetujui = [
  _b('a1', StatusBank.disetujui, 'Soal disetujui tentang statistika', 6),
  _b('a2', StatusBank.disetujui, 'Soal disetujui tentang barisan', 5, mapel: 'pm'),
  _b('a3', StatusBank.disetujui, 'Soal disetujui tentang logaritma', 4, dipakai: [
    {'ujianId': 'ujian-1', 'soalId': 'b-a3'},
  ]),
];

void _isiSemua(FakeRepoBimbel r) {
  r.isiBankSoalStatus(StatusBank.diajukan, _diajukan);
  r.isiBankSoalStatus(StatusBank.perluRevisi, _revisi);
  r.isiBankSoalStatus(StatusBank.disetujui, _disetujui);
  r.isiBankSoalSemua([_b('x1', StatusBank.draf, 'Soal draf tentang vektor', 10), ..._diajukan, ..._revisi, ..._disetujui]);
  r.isiBankSoalMapelStatus('pm', StatusBank.perluRevisi, const []);
  r.isiBankSoalMapelStatus('pm', StatusBank.diajukan, [_diajukan[1]]);
  r.isiBankSoalMapelStatus('pm', StatusBank.disetujui, [_disetujui[1]]);
}

Future<HasilPasang> _pasang(
  WidgetTester tester, {
  void Function(FakeRepoBimbel)? isi,
  bool semua = true,
  FakeFungsiBimbel? fungsi,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
}) => pasangBank(
  tester,
  awal: '/admin/bank-soal',
  admin: true,
  fungsi: fungsi,
  lebar: lebar,
  tinggi: tinggi,
  skala: skala,
  tunggu: tunggu,
  isi: (r) {
    if (semua) _isiSemua(r);
    isi?.call(r);
  },
);

Future<void> _buka(WidgetTester tester, String tab) async {
  final f = find.widgetWithText(Tab, tab);
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _pilihDropdown(WidgetTester tester, Finder dropdown, String teks) async {
  await tester.ensureVisible(dropdown);
  await tester.tap(dropdown);
  await tester.pumpAndSettle();
  await tester.tap(find.text(teks).last);
  await tester.pumpAndSettle();
}

Future<void> pilihDuaDisetujui(WidgetTester tester) async {
  await _buka(tester, 'Disetujui');
  await tester.tap(find.byType(Checkbox).at(0));
  await tester.tap(find.byType(Checkbox).at(1));
  await tester.pumpAndSettle();
}

Future<void> isiTujuan(WidgetTester tester) async {
  await _pilihDropdown(tester, find.byType(DropdownButtonFormField<String>).first, 'Tryout UTBK 1');
  await _pilihDropdown(tester, find.byType(DropdownButtonFormField<String>).last, 'Pengetahuan Kuantitatif (PK)');
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('antrean', () {
    testWidgets('tab Diajukan terbuka lebih dulu dengan penulis, mapel, dan potongan soal', (tester) async {
      await _pasang(tester);
      for (final t in ['Diajukan', 'Perlu revisi', 'Disetujui', 'Semua']) {
        expect(find.widgetWithText(Tab, t), findsOneWidget);
      }
      expect(find.text('Soal diajukan tentang pecahan'), findsOneWidget);
      expect(find.text('Soal diajukan tentang peluang'), findsOneWidget);
      expect(find.textContaining('Budi Contoh'), findsOneWidget);
      expect(find.textContaining('Sari Contoh'), findsOneWidget);
      expect(find.text('Pengetahuan Kuantitatif'), findsWidgets);
      expect(find.text('Penalaran Matematika'), findsWidgets);
      expect(find.text('Soal perlu revisi tentang grafik'), findsNothing);
    });

    testWidgets('berpindah tab menampilkan antrean masing-masing', (tester) async {
      await _pasang(tester);
      await _buka(tester, 'Perlu revisi');
      expect(find.text('Soal perlu revisi tentang grafik'), findsOneWidget);
      expect(find.text('Soal diajukan tentang pecahan'), findsNothing);
      await _buka(tester, 'Disetujui');
      expect(find.text('Soal disetujui tentang statistika'), findsOneWidget);
      await _buka(tester, 'Semua');
      expect(find.text('Soal draf tentang vektor'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Soal disetujui tentang barisan'), 200, scrollable: find.descendant(of: find.byKey(const ValueKey('antrean-semua')), matching: find.byType(Scrollable)));
      expect(find.text('Soal disetujui tentang barisan'), findsOneWidget);
    });

    testWidgets('memuat, galat dengan Coba lagi, dan kosong', (tester) async {
      final h = await _pasang(tester, semua: false, tunggu: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Memuat soal'), findsOneWidget);
      h.repo.gagal(KunciRepo.bankSoalStatus(StatusBank.diajukan), FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await tester.pumpAndSettle();
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      h.repo.isiBankSoalStatus(StatusBank.diajukan, const []);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada soal yang menunggu'), findsOneWidget);
    });

    testWidgets('saringan mapel memakai kueri mapel dan status', (tester) async {
      await _pasang(tester);
      await _pilihDropdown(tester, find.byType(DropdownButtonFormField<String?>), 'Penalaran Matematika');
      expect(find.text('Soal diajukan tentang peluang'), findsOneWidget);
      expect(find.text('Soal diajukan tentang pecahan'), findsNothing);
      await _buka(tester, 'Semua');
      expect(find.text('Soal disetujui tentang barisan'), findsOneWidget);
      expect(find.text('Soal disetujui tentang statistika'), findsNothing, reason: 'Semua + mapel disaring di klien');
      await _buka(tester, 'Perlu revisi');
      expect(find.text('Soal perlu revisi tentang grafik'), findsNothing);
    });

    testWidgets('soal yang sudah dipakai ditandai', (tester) async {
      await _pasang(tester);
      await _buka(tester, 'Disetujui');
      expect(find.text('Dipakai di 1 tryout'), findsOneWidget);
    });

    testWidgets('mengetuk baris membuka halaman tinjau', (tester) async {
      final h = await _pasang(tester);
      await tester.tap(find.text('Soal diajukan tentang pecahan'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/d1');
      expect(find.text('Tinjau soal'), findsOneWidget);
    });

    testWidgets('saringan mapel ikut ke halaman tinjau (antrean Setujui & berikutnya)', (tester) async {
      final h = await _pasang(tester);
      await _pilihDropdown(tester, find.byType(DropdownButtonFormField<String?>), 'Penalaran Matematika');
      await tester.tap(find.text('Soal diajukan tentang peluang'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/d2?mapel=pm');
    });
  });

  group('tab Draf, hitungan tab, dan cari', () {
    // Draf admin tanpa programId; draf tentor (fixture) membawa programId.
    final drafAdmin = butirLengkap(
      'x-admin',
      StatusBank.draf,
      teks: 'Soal draf buatan admin',
      penulisNama: 'Admin Contoh',
      timpa: {'programId': null, 'diperbarui': Timestamp.fromDate(DateTime.utc(2027, 3, 10, 1, 3))},
    );
    final drafTentor = butirLengkap('x-tentor', StatusBank.draf, teks: 'Soal draf milik tentor', timpa: {'diperbarui': Timestamp.fromDate(DateTime.utc(2027, 3, 10, 1, 2))});

    void isiDraf(FakeRepoBimbel r) => r.isiBankSoalStatus(StatusBank.draf, [drafAdmin, drafTentor]);

    Finder hitungan(String tab, String n) => find.descendant(of: find.widgetWithText(Tab, tab), matching: find.text(n));
    int teksDiTab(String tab) => find.descendant(of: find.widgetWithText(Tab, tab), matching: find.byType(Text)).evaluate().length;

    testWidgets('tab Draf sebelum Semua; hitungan hanya di Diajukan, Perlu revisi, dan Draf', (tester) async {
      await _pasang(tester, isi: isiDraf);
      final urutan = [for (final t in ['Diajukan', 'Perlu revisi', 'Disetujui', 'Draf', 'Semua']) tester.getTopLeft(find.widgetWithText(Tab, t)).dx];
      expect(urutan, orderedEquals([...urutan]..sort()));
      expect(hitungan('Diajukan', '2'), findsOneWidget);
      expect(hitungan('Perlu revisi', '1'), findsOneWidget);
      expect(hitungan('Draf', '1'), findsOneWidget, reason: 'draf tentor tidak dihitung');
      expect(teksDiTab('Disetujui'), 1, reason: 'tanpa hitungan');
      expect(teksDiTab('Semua'), 1, reason: 'tanpa hitungan');
    });

    testWidgets('tab Draf hanya memuat draf buatan admin', (tester) async {
      await _pasang(tester, isi: isiDraf);
      await _buka(tester, 'Draf');
      expect(find.text('Soal draf buatan admin'), findsOneWidget);
      expect(find.text('Soal draf milik tentor'), findsNothing);
      expect(find.text('1 soal'), findsOneWidget);
    });

    testWidgets('tab Draf kosong: dijelaskan', (tester) async {
      await _pasang(tester, isi: (r) => r.isiBankSoalStatus(StatusBank.draf, [drafTentor]));
      expect(hitungan('Draf', '0'), findsOneWidget);
      await _buka(tester, 'Draf');
      expect(find.text('Belum ada draf'), findsOneWidget);
    });

    testWidgets('hitungan pada batas kueri tampil 300+', (tester) async {
      final banyak = [for (var i = 0; i < 300; i++) _b('q$i', StatusBank.diajukan, 'Soal antre $i', i % 50)];
      await _pasang(tester, isi: (r) => r.isiBankSoalStatus(StatusBank.diajukan, banyak));
      expect(hitungan('Diajukan', '300+'), findsOneWidget);
    });

    testWidgets('cari teks soal dan penulis; tidak cocok lalu Tampilkan semua', (tester) async {
      await _pasang(tester);
      final cari = find.byKey(const ValueKey('cari-bank'));
      await tester.enterText(cari, 'peluang');
      await tester.pumpAndSettle();
      expect(find.text('Soal diajukan tentang peluang'), findsOneWidget);
      expect(find.text('Soal diajukan tentang pecahan'), findsNothing);
      expect(find.text('Menampilkan 1 dari 2 soal.'), findsOneWidget);
      expect(find.text('2 soal'), findsNothing);

      await tester.enterText(cari, 'sari');
      await tester.pumpAndSettle();
      expect(find.text('Soal diajukan tentang peluang'), findsOneWidget, reason: 'penulis Sari Contoh');
      expect(find.text('Soal diajukan tentang pecahan'), findsNothing);

      await tester.enterText(cari, 'tidak ada kata ini');
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada yang cocok'), findsOneWidget);
      await tester.tap(find.text('Tampilkan semua'));
      await tester.pumpAndSettle();
      expect(find.text('2 soal'), findsOneWidget);
      expect(find.text('Soal diajukan tentang pecahan'), findsOneWidget);
    });

    testWidgets('Pilih yang disetujui hanya memilih butir hasil pencarian', (tester) async {
      await _pasang(tester);
      await _buka(tester, 'Disetujui');
      await tester.enterText(find.byKey(const ValueKey('cari-bank')), 'statistika');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih yang disetujui (1)'));
      await tester.pumpAndSettle();
      expect(find.text('1 soal dipilih'), findsOneWidget);
    });
  });

  group('soal baru', () {
    testWidgets('tombol Soal baru membuka editor admin', (tester) async {
      final h = await _pasang(tester);
      await tester.tap(find.text('Soal baru'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/baru');
      expect(find.text('Mapel soal'), findsOneWidget);
    });
  });

  group('salin ke tryout', () {
    testWidgets('hanya butir disetujui yang punya kotak centang; bilah pilihan muncul', (tester) async {
      await _pasang(tester);
      expect(find.byType(Checkbox), findsNothing, reason: 'tab Diajukan tidak punya kotak centang');
      await _buka(tester, 'Disetujui');
      expect(find.byType(Checkbox), findsNWidgets(3));
      expect(find.text('Salin ke tryout'), findsNothing);
      await pilihDuaDisetujui(tester);
      expect(find.text('2 soal dipilih'), findsOneWidget);
      expect(find.text('Salin ke tryout'), findsOneWidget);
      await tester.tap(find.text('Kosongkan'));
      await tester.pumpAndSettle();
      expect(find.text('2 soal dipilih'), findsNothing);
    });

    testWidgets('hasil campuran: jumlah disalin dan butir dilewati dengan alasan', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..atur(Kontrak.callableKelolaBankSoal, {
          'disalin': 1,
          'dilewati': [
            {'id': 'a2', 'alasan': 'Gambar harus diunggah ulang di editor tryout.'},
          ],
        }, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
      await _pasang(tester, fungsi: fungsi);
      await pilihDuaDisetujui(tester);
      await tester.tap(find.text('Salin ke tryout'));
      await tester.pumpAndSettle();

      expect(find.text('2 soal disetujui akan disalin.'), findsOneWidget);
      expect(find.textContaining('Gambar di soal disalin otomatis oleh server'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombolBank('Salin ke tryout').last).onPressed, isNull, reason: 'tujuan belum dipilih');
      await isiTujuan(tester);
      await tester.tap(tombolBank('Salin ke tryout').last);
      await tester.pumpAndSettle();

      final p = fungsi.panggilanUntuk(Kontrak.callableKelolaBankSoal, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout).single;
      expect(p.data['ujianId'], 'ujian-1');
      expect(p.data['subtesId'], 'pk');
      expect(p.data['soalIds'], unorderedEquals(['a1', 'a2']));
      expect(p.data.keys.toSet(), {'aksi', 'ujianId', 'subtesId', 'soalIds'});

      expect(find.text('1 soal disalin ke Tryout UTBK 1.'), findsOneWidget);
      expect(find.text('1 soal dilewati'), findsOneWidget);
      expect(find.text('Soal disetujui tentang barisan'), findsWidgets);
      expect(find.text('Gambar harus diunggah ulang di editor tryout.'), findsOneWidget);
      await tester.tap(find.text('Selesai'));
      await tester.pumpAndSettle();
      expect(find.text('2 soal dipilih'), findsNothing, reason: 'pilihan dikosongkan setelah disalin');
    });

    testWidgets('semua berhasil: tanpa daftar dilewati', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaBankSoal, {'disalin': 2, 'dilewati': []}, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
      await _pasang(tester, fungsi: fungsi);
      await pilihDuaDisetujui(tester);
      await tester.tap(find.text('Salin ke tryout'));
      await tester.pumpAndSettle();
      await isiTujuan(tester);
      await tester.tap(tombolBank('Salin ke tryout').last);
      await tester.pumpAndSettle();
      expect(find.text('2 soal disalin ke Tryout UTBK 1.'), findsOneWidget);
      expect(find.textContaining('dilewati'), findsNothing);
    });

    testWidgets('galat server: pesan di dialog, pilihan tetap, bisa dicoba lagi', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableKelolaBankSoal, const GalatBimbel(kode: 'failed-precondition', pesan: 'Semua soal harus berstatus disetujui.'), aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
      await _pasang(tester, fungsi: fungsi);
      await pilihDuaDisetujui(tester);
      await tester.tap(find.text('Salin ke tryout'));
      await tester.pumpAndSettle();
      await isiTujuan(tester);
      await tester.tap(tombolBank('Salin ke tryout').last);
      await tester.pumpAndSettle();
      expect(find.text('Semua soal harus berstatus disetujui.'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombolBank('Salin ke tryout').last).onPressed, isNotNull);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(find.text('2 soal dipilih'), findsOneWidget);
    });

    testWidgets('tombol dinonaktifkan selama proses', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableKelolaBankSoal, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
      await _pasang(tester, fungsi: fungsi);
      await pilihDuaDisetujui(tester);
      await tester.tap(find.text('Salin ke tryout'));
      await tester.pumpAndSettle();
      await isiTujuan(tester);
      await tester.tap(tombolBank('Salin ke tryout').last);
      await tester.pump();
      expect(tester.widget<ButtonStyleButton>(tombolBank('Salin ke tryout').last).onPressed, isNull);
      expect(tester.widget<ButtonStyleButton>(tombolBank('Batal')).onPressed, isNull);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      tahan.complete({'disalin': 2, 'dilewati': []});
      await tester.pumpAndSettle();
      expect(find.text('2 soal disalin ke Tryout UTBK 1.'), findsOneWidget);
    });

    testWidgets('pilih yang disetujui dibatasi 100 butir per salin', (tester) async {
      final banyak = [for (var i = 0; i < 120; i++) _b('m$i', StatusBank.disetujui, 'Soal massal $i', i % 50)];
      await _pasang(tester, isi: (r) => r.isiBankSoalStatus(StatusBank.disetujui, banyak));
      await _buka(tester, 'Disetujui');
      await tester.tap(find.text('Pilih yang disetujui (100)'));
      await tester.pumpAndSettle();
      expect(find.text('100 soal dipilih'), findsOneWidget);
    });

    testWidgets('belum ada tryout: dijelaskan', (tester) async {
      await pasangBank(tester, awal: '/admin/bank-soal', admin: true, ujian: const [], isi: _isiSemua);
      await pilihDuaDisetujui(tester);
      await tester.tap(find.text('Salin ke tryout'));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada tryout. Buat tryout dulu di menu Tryout.'), findsOneWidget);
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (l, t) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('antrean ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
          await _pasang(tester, lebar: l, tinggi: t, skala: skala);
          // Tiap tab ditelusuri bertahap: butir pertama dan terakhir antrean harus tampil.
          final a = await telusuriSemua(tester);
          expect(a.teks, containsAll([
            'Bank soal',
            '2 soal',
            'Soal diajukan tentang pecahan',
            'Soal diajukan tentang peluang',
          ]));
          await _buka(tester, 'Disetujui');
          final b = await telusuriSemua(tester);
          expect(b.teks, containsAll([
            '3 soal',
            'Pilih yang disetujui (3)',
            'Soal disetujui tentang statistika',
            'Soal disetujui tentang barisan',
            'Dipakai di 1 tryout',
            'Soal disetujui tentang logaritma',
          ]));
          await _buka(tester, 'Semua');
          final c = await telusuriSemua(tester);
          expect(c.teks, containsAll([
            '7 soal',
            'Soal draf tentang vektor',
            'Soal diajukan tentang pecahan',
            'Soal perlu revisi tentang grafik',
            'Soal disetujui tentang logaritma',
          ]));
        });
        testWidgets('dialog salin ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
          await _pasang(tester, lebar: l, tinggi: t, skala: skala);
          await _buka(tester, 'Disetujui');
          await tester.ensureVisible(find.byType(Checkbox).first);
          await tester.pumpAndSettle();
          await tester.tap(find.byType(Checkbox).first);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Salin ke tryout'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await isiTujuan(tester);
          // Isi dialog ditelusuri sampai tombolnya.
          final d = await telusuriSemua(tester, gulir: find.byType(Dialog));
          expect(d.teks, containsAll([
            'Salin ke tryout',
            '1 soal disetujui akan disalin.',
            'Tryout UTBK 1',
            'Tryout tujuan',
            'Pengetahuan Kuantitatif (PK)',
            'Subtes tujuan',
            'Batal',
          ]));
        });
        testWidgets('antrean kosong ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
          await _pasang(tester, semua: false, isi: (r) {
            for (final s in StatusBank.values) {
              r.isiBankSoalStatus(s, const []);
            }
            r.isiBankSoalSemua(const []);
          }, lebar: l, tinggi: t, skala: skala);
          final k = await telusuriSemua(tester);
          expect(k.teks, containsAll(['Bank soal', 'Tidak ada soal yang menunggu', 'Soal dari tentor dan admin muncul di sini.']));
          expect(find.text('Tidak ada soal yang menunggu'), findsOneWidget);
        });
      }
    }
  });
}
