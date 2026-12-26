import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/model.dart' show Subtes, Ujian;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/widget/kotak_nomor.dart';

import '../bantu/bantu_telusur.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../rute/bantu_rute.dart';
import 'bantu_bank.dart';

SoalBank _b(
  String id,
  StatusBank status,
  String teks,
  int menit, {
  String mapel = 'pk',
  String penulis = 'Budi Contoh',
  List<Map<String, String>> dipakai = const [],
  bool admin = false,
}) => butirLengkap(
  id,
  status,
  teks: teks,
  penulisNama: penulis,
  timpa: {
    'mapel': mapel,
    'dibuat': Timestamp.fromDate(DateTime.utc(2027, 3, 10, 1, menit)),
    'diperbarui': Timestamp.fromDate(DateTime.utc(2027, 3, 10, 2, 59 - menit)),
    'dipakaiDi': dipakai,
    if (admin) 'programId': null,
  },
);

/// PK: 1 k1 diajukan, 2 k2 disetujui, 3 k3 disetujui dan dipakai, 4 k4 draf admin, 5 k5 draf tentor. PM: 1 m1 disetujui,
/// 2 m2 perlu revisi.
final _soal = [
  _b('k1', StatusBank.diajukan, 'Soal tentang pecahan', 1),
  _b('k2', StatusBank.disetujui, 'Soal tentang statistika', 2),
  _b('k3', StatusBank.disetujui, 'Soal tentang logaritma', 3, dipakai: [
    {'ujianId': 'ujian-1', 'soalId': 'b-k3'},
  ]),
  _b('k4', StatusBank.draf, 'Soal draf tentang vektor', 4, admin: true, penulis: 'Admin Contoh'),
  _b('k5', StatusBank.draf, 'Soal draf milik tentor', 5),
  _b('m1', StatusBank.disetujui, 'Soal tentang barisan', 6, mapel: 'pm', penulis: 'Sari Contoh'),
  _b('m2', StatusBank.perluRevisi, 'Soal tentang grafik', 7, mapel: 'pm'),
];

Future<HasilPasang> _pasang(
  WidgetTester tester, {
  String? mapel,
  List<SoalBank>? soal,
  FakeFungsiBimbel? fungsi,
  List<Ujian>? ujian,
  double lebar = 1280,
  double tinggi = 800,
  double skala = 1.0,
  bool tunggu = true,
}) => pasangBank(
  tester,
  awal: '/admin/bank-soal${mapel == null ? '' : '?mapel=$mapel'}',
  admin: true,
  fungsi: fungsi,
  ujian: ujian,
  lebar: lebar,
  tinggi: tinggi,
  skala: skala,
  tunggu: tunggu,
  isi: tunggu ? (r) => r.isiBankSoalSemua(soal ?? _soal) : null,
);

Finder _nomor(String id) => find.byKey(ValueKey('nomor-$id'));
KotakNomor _kotak(WidgetTester tester, String id) => tester.widget<KotakNomor>(find.descendant(of: _nomor(id), matching: find.byType(KotakNomor)));

Future<void> _filter(WidgetTester tester, String kunci) async {
  final f = find.byKey(ValueKey(kunci));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _pilihTryout(WidgetTester tester, [String judul = 'Tryout UTBK 1']) async {
  await ketuk(tester, find.byKey(const ValueKey('tryout-tujuan')));
  await tester.tap(find.text(judul).last);
  await tester.pumpAndSettle();
}

Future<void> _bukaSalin(WidgetTester tester) async {
  await tester.tap(tombolBank('Salin ke tryout'));
  await tester.pumpAndSettle();
}

/// Centang k2 dan k3 (PK) lewat daftar mapel, lalu buka dialog salin.
Future<void> _centangDua(WidgetTester tester) async {
  await tester.tap(find.byType(Checkbox).at(0));
  await tester.tap(find.byType(Checkbox).at(1));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('kartu modul', () {
    testWidgets('satu kartu per mapel dengan jumlah per status dan nomor semua soal termasuk draf', (tester) async {
      await _pasang(tester);
      expect(find.text('7 soal · 1 sudah dipakai di tryout'), findsOneWidget);
      final pk = find.byKey(const ValueKey('modul-pk'));
      expect(find.descendant(of: pk, matching: find.text('Pengetahuan Kuantitatif')), findsOneWidget);
      expect(
        find.descendant(of: pk, matching: find.text('5 soal · 1 diajukan · 1 draf · 2 disetujui · 1 draf tentor · 1 sudah dipakai')),
        findsOneWidget,
      );
      expect(find.descendant(of: pk, matching: find.byType(KotakNomor)), findsNWidgets(5));
      expect([for (final id in ['k1', 'k2', 'k3', 'k4', 'k5']) _kotak(tester, id).nomor], [1, 2, 3, 4, 5]);
      expect(_kotak(tester, 'm1').nomor, 1, reason: 'nomor mulai dari 1 di tiap mapel');
      // Mapel bawaan tanpa soal tetap punya kartu.
      expect(find.descendant(of: find.byKey(const ValueKey('modul-pu')), matching: find.text('Belum ada soal')), findsOneWidget);
    });

    testWidgets('kepala kartu: simpul tombolnya hanya sebesar kepala, jadi titik tengahnya membuka daftar mapel, bukan sebuah soal', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester, lebar: 390, tinggi: 844);
      final pk = find.byKey(const ValueKey('modul-pk'));
      await tester.ensureVisible(pk);
      await tester.pumpAndSettle();
      final kepala = find.semantics.byPredicate((n) => n.flagsCollection.isButton && n.label.startsWith('Pengetahuan Kuantitatif'));
      expect(kepala, findsOne);
      expect(
        kotakSimpul(kepala.evaluate().single),
        rectMoreOrLessEquals(tester.getRect(find.ancestor(of: find.descendant(of: pk, matching: find.text('Pengetahuan Kuantitatif')), matching: find.byType(InkWell)).first)),
      );
      semantik.dispose();
    });

    testWidgets('kotak nomor: status dan pemakaian dibaca pembaca layar, titik hanya untuk yang dipakai', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester);
      expect(find.bySemanticsLabel('Soal 3, Disetujui, sudah dipakai'), findsOneWidget);
      expect(find.bySemanticsLabel('Soal 4, Draf, belum dipakai'), findsOneWidget);
      expect(find.bySemanticsLabel('Soal 5, Draf tentor, belum dipakai'), findsOneWidget);
      expect(_kotak(tester, 'k3').titik, isTrue);
      expect(_kotak(tester, 'k2').titik, isFalse);
      semantik.dispose();
    });

    testWidgets('daftar satu mapel, pembaca layar: tiap baris satu tombol dengan nomor dan isinya, terpisah dari kotak centang (A-205)', (tester) async {
      final semantik = tester.ensureSemantics();
      final h = await _pasang(tester, mapel: 'pk', tinggi: 1600);
      final baris = simpulTerbaca('Soal tentang logaritma');
      final data = baris.evaluate().single.getSemanticsData();
      expect(data.label, contains('Soal 3, Disetujui, sudah dipakai'), reason: 'kotak nomornya ikut dibacakan');
      expect((data.flagsCollection.isButton, data.hasAction(SemanticsAction.tap)), (true, true));
      expect(find.semantics.byLabel('Pilih soal 3'), findsOne);
      tester.semantics.tap(baris);
      await tester.pumpAndSettle();
      expect(h.lokasi, startsWith('/admin/bank-soal/k3'));
      semantik.dispose();
    });

    testWidgets('mengetuk nomor membuka soal itu dengan filter yang sama', (tester) async {
      final h = await _pasang(tester);
      await tester.tap(_nomor('k4'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/k4');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await _filter(tester, 'status-draf');
      await _filter(tester, 'pakai-belum');
      await tester.tap(_nomor('k4'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/k4?status=draf&pakai=belum');
    });

    testWidgets('judul kartu membuka daftar mapel; tombol kembali ke kartu', (tester) async {
      final h = await _pasang(tester);
      await tester.tap(find.text('Penalaran Matematika'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal?mapel=pm');
      expect(find.text('Soal tentang barisan'), findsOneWidget);
      expect(find.text('Soal tentang pecahan'), findsNothing);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal');
      expect(find.byKey(const ValueKey('modul-pk')), findsOneWidget);
    });

    testWidgets('memuat, galat dengan Coba lagi', (tester) async {
      final h = await _pasang(tester, tunggu: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Memuat soal'), findsOneWidget);
      h.repo.gagal(KunciRepo.bankSoalSemua, FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await tester.pumpAndSettle();
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      h.repo.isiBankSoalSemua(_soal);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('modul-pk')), findsOneWidget);
    });

    testWidgets('lebih dari batas muat: diberi tahu', (tester) async {
      final banyak = [for (var i = 0; i < Kontrak.batasLimitBankSoal; i++) _b('q$i', StatusBank.disetujui, 'Soal $i', 0)];
      await _pasang(tester, soal: banyak);
      expect(find.textContaining('Bank soal melewati 1000 soal'), findsOneWidget);
    });
  });

  group('filter dan cari', () {
    testWidgets('filter meredupkan nomor yang tidak cocok tanpa menggeser nomor', (tester) async {
      await _pasang(tester);
      await _filter(tester, 'status-draf');
      expect(find.text('1 dari 7 soal cocok dengan filter'), findsOneWidget);
      expect(_kotak(tester, 'k4').redup, isFalse);
      expect(_kotak(tester, 'k4').nomor, 4);
      for (final id in ['k1', 'k2', 'k3', 'k5', 'm1']) {
        expect(_kotak(tester, id).redup, isTrue, reason: id);
      }
      await _filter(tester, 'status-semua');
      await _filter(tester, 'pakai-sudah');
      expect(_kotak(tester, 'k3').redup, isFalse);
      expect(_kotak(tester, 'k2').redup, isTrue);
    });

    testWidgets('hitungan chip mengikuti pilihan di baris lain', (tester) async {
      await _pasang(tester);
      expect(find.text('Disetujui (3)'), findsOneWidget);
      expect(find.text('Draf tentor (1)'), findsOneWidget);
      await _filter(tester, 'pakai-belum');
      expect(find.text('Disetujui (2)'), findsOneWidget);
      await _filter(tester, 'status-disetujui');
      expect(find.text('Sudah dipakai (1)'), findsOneWidget);
    });

    testWidgets('pencarian menampilkan daftar lintas mapel; tidak cocok lalu Tampilkan semua', (tester) async {
      await _pasang(tester);
      final cari = find.byKey(const ValueKey('cari-bank'));
      await tester.enterText(cari, 'barisan');
      await tester.pumpAndSettle();
      expect(find.text('Soal tentang barisan'), findsOneWidget);
      expect(find.text('Penalaran Matematika'), findsOneWidget, reason: 'nama mapel di baris hasil');
      expect(find.text('Menampilkan 1 dari 7 soal.'), findsOneWidget);
      expect(find.byKey(const ValueKey('modul-pk')), findsNothing);

      await tester.enterText(cari, 'sari');
      await tester.pumpAndSettle();
      expect(find.text('Soal tentang barisan'), findsOneWidget, reason: 'penulis Sari Contoh');

      await tester.enterText(cari, 'tidak ada kata ini');
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada yang cocok'), findsOneWidget);
      await tester.tap(find.text('Tampilkan semua'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('modul-pk')), findsOneWidget);
    });
  });

  group('daftar mapel', () {
    testWidgets('urut nomor, dengan judul tryout yang memakai soal', (tester) async {
      await _pasang(tester, mapel: 'pk');
      expect(find.text('5 soal'), findsOneWidget);
      final y = [for (final t in ['pecahan', 'statistika', 'logaritma', 'vektor']) tester.getTopLeft(find.textContaining('tentang $t')).dy];
      expect(y, orderedEquals([...y]..sort()));
      expect(find.text('Dipakai di Tryout UTBK 1'), findsOneWidget);
    });

    testWidgets('filter menyembunyikan baris yang tidak cocok; mengetuk baris membuka soal', (tester) async {
      final h = await _pasang(tester, mapel: 'pk');
      await _filter(tester, 'status-diajukan');
      expect(find.text('Menampilkan 1 dari 5 soal.'), findsOneWidget);
      expect(find.text('Soal tentang statistika'), findsNothing);
      await tester.tap(find.text('Soal tentang pecahan'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/k1?status=diajukan');
    });

    testWidgets('mapel tanpa soal: dijelaskan', (tester) async {
      await _pasang(tester, mapel: 'pu');
      expect(find.text('Belum ada soal'), findsOneWidget);
    });

    testWidgets('Soal baru memilih mapel yang sedang dibuka', (tester) async {
      final h = await _pasang(tester, mapel: 'pm');
      await tester.tap(find.text('Soal baru'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/admin/bank-soal/baru?mapel=pm');
      expect(find.text('Penalaran Matematika'), findsOneWidget);
    });
  });

  testWidgets('ponsel: letak gulir halaman tidak tertukar dengan letak gulir chip filter', (tester) async {
    final h = await _pasang(tester, lebar: 390, tinggi: 500);
    ScrollPosition gulir(String kunci) =>
        tester.state<ScrollableState>(find.descendant(of: find.byKey(PageStorageKey(kunci)), matching: find.byType(Scrollable)).first).position;
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -120));
    await tester.pumpAndSettle();
    h.router.go('/admin/bank-soal?mapel=pk');
    await tester.pumpAndSettle();
    h.router.go('/admin/bank-soal');
    await tester.pumpAndSettle();
    expect(gulir('bank-modul').pixels, greaterThan(50));
    expect(gulir('chip-status').pixels, 0);
    expect(gulir('chip-pakai').pixels, 0);
  });

  group('salin ke tryout', () {
    testWidgets('hanya soal disetujui yang bisa dicentang; pilihan tetap saat pindah mapel', (tester) async {
      await _pasang(tester, mapel: 'pk');
      expect(find.byType(Checkbox), findsNWidgets(2));
      expect(find.text('Salin ke tryout'), findsNothing);
      await _centangDua(tester);
      expect(find.text('2 soal dipilih'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('2 soal dipilih'), findsOneWidget);
      await tester.tap(find.text('Penalaran Matematika'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih yang disetujui (1)'));
      await tester.pumpAndSettle();
      expect(find.text('3 soal dipilih'), findsOneWidget);
      await tester.tap(find.text('Kosongkan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('soal dipilih'), findsNothing);
    });

    testWidgets('Pilih yang disetujui hanya memilih hasil pencarian', (tester) async {
      await _pasang(tester, mapel: 'pk');
      await tester.enterText(find.byKey(const ValueKey('cari-bank')), 'statistika');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih yang disetujui (1)'));
      await tester.pumpAndSettle();
      expect(find.text('1 soal dipilih'), findsOneWidget);
    });

    testWidgets('soal yang statusnya berubah sesudah dicentang keluar dari pilihan', (tester) async {
      final h = await _pasang(tester, mapel: 'pk');
      await _centangDua(tester);
      h.repo.isiBankSoalSemua([for (final s in _soal) if (s.id == 'k2') _b('k2', StatusBank.diajukan, 'Soal tentang statistika', 2) else s]);
      await tester.pumpAndSettle();
      expect(find.text('1 soal dipilih'), findsOneWidget);
      h.repo.isiBankSoalSemua(_soal);
      await tester.pumpAndSettle();
      expect(find.text('1 soal dipilih'), findsOneWidget, reason: 'tidak tercentang lagi sendiri');
    });

    testWidgets('gagal di tengah: mencoba lagi hanya mengirim sisanya, dan hasilnya dijumlahkan', (tester) async {
      final banyak = [for (var i = 0; i < 120; i++) _b('p$i', StatusBank.disetujui, 'Soal nomor $i', i)];
      var ke = 0;
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableKelolaBankSoal, (data) {
          ke++;
          if (ke == 2) throw const GalatBimbel(kode: 'unavailable', pesan: 'Koneksi terputus.');
          return {'disalin': (data['soalIds'] as List).length, 'dilewati': <Object>[]};
        }, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
      final h = await _pasang(tester, mapel: 'pk', soal: banyak, fungsi: fungsi);
      await tester.tap(find.text('Pilih yang disetujui (120)'));
      await tester.pumpAndSettle();
      await _bukaSalin(tester);
      await _pilihTryout(tester);
      await _jalankanSalin(tester);
      expect(find.textContaining('100 soal sudah disalin, sisanya belum.'), findsOneWidget);
      expect(find.textContaining('menjadi 20 '), findsOneWidget, reason: 'tinggal 20 soal');
      // Satu soal sisa batal disetujui: dilewati, bukan menggagalkan seluruh kiriman.
      h.repo.isiBankSoalSemua([for (final s in banyak) if (s.id == 'p119') _b('p119', StatusBank.diajukan, 'Soal nomor 119', 119) else s]);
      await tester.pumpAndSettle();
      await _jalankanSalin(tester);
      final p = fungsi.panggilanUntuk(Kontrak.callableKelolaBankSoal, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
      expect([for (final x in p) (x.data['soalIds'] as List).length], [100, 20, 19]);
      expect(find.text('119 soal disalin ke Tryout UTBK 1.'), findsOneWidget);
      expect(find.text('1 soal dilewati'), findsOneWidget);
      expect(find.text('Soal ini sudah tidak berstatus disetujui.'), findsOneWidget);
    });

    testWidgets('beberapa mapel: subtes terisi otomatis, satu panggilan per subtes, hasil dijumlahkan', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..atur(Kontrak.callableKelolaBankSoal, {
          'disalin': 1,
          'dilewati': [
            {'id': 'k3', 'alasan': 'Sudah ada di tryout ini.'},
          ],
        }, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
      await _pasang(tester, fungsi: fungsi);
      await tester.enterText(find.byKey(const ValueKey('cari-bank')), 'soal tentang');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih yang disetujui (3)'));
      await tester.pumpAndSettle();
      await _bukaSalin(tester);
      expect(find.text('3 soal dipilih.'), findsOneWidget);
      expect(find.textContaining('akan disalin'), findsNothing, reason: 'tryoutnya belum dipilih');
      expect(tester.widget<ButtonStyleButton>(tombolBank('Salin ke tryout').last).onPressed, isNull, reason: 'tryout belum dipilih');
      await _pilihTryout(tester);
      expect(find.text('Pengetahuan Kuantitatif: 2 soal'), findsOneWidget);
      expect(find.text('Pengetahuan Kuantitatif (PK)'), findsOneWidget);
      expect(find.text('Penalaran Matematika (PM)'), findsOneWidget);
      expect(find.text('1 soal sudah ada di tryout ini dan akan dilewati.'), findsOneWidget);
      await _jalankanSalin(tester);

      final p = fungsi.panggilanUntuk(Kontrak.callableKelolaBankSoal, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
      expect([for (final x in p) (x.data['ujianId'], x.data['subtesId'], (x.data['soalIds'] as List).join(','))], [
        ('ujian-1', 'pk', 'k2,k3'),
        ('ujian-1', 'pm', 'm1'),
      ]);
      expect(find.text('2 soal disalin ke Tryout UTBK 1.'), findsOneWidget);
      expect(find.text('2 soal dilewati'), findsOneWidget);
      expect(find.text('PK 3. Soal tentang logaritma'), findsWidgets);
      await tester.tap(find.text('Selesai'));
      await tester.pumpAndSettle();
      expect(find.textContaining('soal dipilih'), findsNothing, reason: 'pilihan dikosongkan setelah disalin');
    });

    testWidgets('isi subtes dibandingkan dengan target; tryout terbit dan soal yang pernah dipakai diperingatkan', (tester) async {
      Ujian u(String id, String judul, {bool terbit = false}) => Ujian(
        id: id,
        judul: judul,
        terbit: terbit,
        buka: DateTime.utc(2027, 5, 1),
        tutup: DateTime.utc(2027, 5, 2),
        subtes: const [Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200, targetSoal: 4)],
        jumlahSoal: const {'pk': 3},
      );
      await _pasang(tester, mapel: 'pk', ujian: [u('ujian-1', 'Tryout UTBK 1'), u('ujian-2', 'Tryout UTBK 2', terbit: true)]);
      await _centangDua(tester);
      await _bukaSalin(tester);
      await _pilihTryout(tester, 'Tryout UTBK 2');
      expect(find.text('Isi subtes: 3 menjadi 5 dari target 4 soal, melebihi target.'), findsOneWidget);
      expect(find.textContaining('Tryout ini sudah terbit.'), findsOneWidget);
      expect(find.text('1 soal pernah dipakai di tryout lain: PK 3 (Tryout UTBK 1).'), findsOneWidget);
      // Ke tryout yang sudah memuat soal itu: dilewati, bukan "tryout lain".
      await _pilihTryout(tester);
      expect(find.text('Isi subtes: 3 menjadi 4 dari target 4 soal.'), findsOneWidget);
      expect(find.textContaining('pernah dipakai'), findsNothing);
      expect(find.textContaining('sudah terbit'), findsNothing);
    });

    testWidgets('mapel tanpa subtes yang sama harus dipilih atau dilewati', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaBankSoal, {'disalin': 2, 'dilewati': []}, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
      final u = Ujian(
        id: 'ujian-1',
        judul: 'Tryout UTBK 1',
        terbit: false,
        buka: DateTime.utc(2027, 5, 1),
        tutup: DateTime.utc(2027, 5, 2),
        subtes: const [Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200)],
      );
      await _pasang(tester, fungsi: fungsi, ujian: [u]);
      await tester.enterText(find.byKey(const ValueKey('cari-bank')), 'soal tentang');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih yang disetujui (3)'));
      await tester.pumpAndSettle();
      await _bukaSalin(tester);
      await _pilihTryout(tester);
      expect(find.text('Tryout ini tidak punya subtes yang sama. Pilih subtesnya.'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombolBank('Salin ke tryout').last).onPressed, isNull);
      await tester.tap(find.byKey(const ValueKey('subtes-ujian-1-pm')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Jangan salin mapel ini').last);
      await tester.pumpAndSettle();
      await _jalankanSalin(tester);
      final p = fungsi.panggilanUntuk(Kontrak.callableKelolaBankSoal, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout).single;
      expect(p.data['soalIds'], ['k2', 'k3']);
    });

    testWidgets('lebih dari 100 soal satu mapel dikirim beberapa kali', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaBankSoal, {'disalin': 50, 'dilewati': []}, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
      await _pasang(tester, mapel: 'pk', fungsi: fungsi, soal: [for (var i = 0; i < 120; i++) _b('m$i', StatusBank.disetujui, 'Soal massal $i', i % 50)]);
      await tester.tap(find.text('Pilih yang disetujui (120)'));
      await tester.pumpAndSettle();
      await _bukaSalin(tester);
      await _pilihTryout(tester);
      await _jalankanSalin(tester);
      final p = fungsi.panggilanUntuk(Kontrak.callableKelolaBankSoal, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
      expect([for (final x in p) (x.data['soalIds'] as List).length], [100, 20]);
      expect(find.text('100 soal disalin ke Tryout UTBK 1.'), findsOneWidget);
    });

    testWidgets('galat server: pesan di dialog, pilihan tetap, bisa dicoba lagi', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(
          Kontrak.callableKelolaBankSoal,
          const GalatBimbel(kode: 'failed-precondition', pesan: 'Semua soal harus berstatus disetujui.'),
          aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout,
        );
      await _pasang(tester, mapel: 'pk', fungsi: fungsi);
      await _centangDua(tester);
      await _bukaSalin(tester);
      await _pilihTryout(tester);
      await _jalankanSalin(tester);
      expect(find.text('Semua soal harus berstatus disetujui.'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombolBank('Salin ke tryout').last).onPressed, isNotNull);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(find.text('2 soal dipilih'), findsOneWidget);
    });

    testWidgets('tombol dinonaktifkan selama proses', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableKelolaBankSoal, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
      await _pasang(tester, mapel: 'pk', fungsi: fungsi);
      await _centangDua(tester);
      await _bukaSalin(tester);
      await _pilihTryout(tester);
      await tester.tap(tombolBank('Salin ke tryout').last);
      await tester.pump();
      expect(tester.widget<ButtonStyleButton>(tombolBank('Salin ke tryout').last).onPressed, isNull);
      expect(tester.widget<ButtonStyleButton>(tombolBank('Batal')).onPressed, isNull);
      tahan.complete({'disalin': 2, 'dilewati': []});
      await tester.pumpAndSettle();
      expect(find.text('2 soal disalin ke Tryout UTBK 1.'), findsOneWidget);
      expect(find.textContaining('dilewati'), findsNothing);
    });

    group('jumlah yang akan disalin (A-228)', () {
      Finder tombol() => tombolBank('Salin ke tryout').last;

      testWidgets('satu mapel tidak disalin: jumlahnya berkurang', (tester) async {
        final soal = [
          _b('k1', StatusBank.disetujui, 'Soal tentang pecahan', 1),
          _b('k2', StatusBank.disetujui, 'Soal tentang statistika', 2),
          _b('m1', StatusBank.disetujui, 'Soal tentang barisan', 3, mapel: 'pm'),
        ];
        await _pasang(tester, soal: soal);
        await tester.enterText(find.byKey(const ValueKey('cari-bank')), 'soal tentang');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pilih yang disetujui (3)'));
        await tester.pumpAndSettle();
        await _bukaSalin(tester);
        await _pilihTryout(tester);
        expect(find.text('3 soal akan disalin.').hitTestable(), findsOneWidget);
        Future<void> lewati(String mapel) async {
          await ketuk(tester, find.byKey(ValueKey('subtes-ujian-1-$mapel')));
          await tester.tap(find.text('Jangan salin mapel ini').last);
          await tester.pumpAndSettle();
        }

        await lewati('pm');
        expect(find.text('2 dari 3 soal akan disalin, 1 dilewati.').hitTestable(), findsOneWidget);
        await lewati('pk');
        expect(find.text('Tidak ada soal yang akan disalin.').hitTestable(), findsOneWidget);
        expect(tester.widget<ButtonStyleButton>(tombol()).onPressed, isNull);
      });

      testWidgets('yang sudah ada di tryout tidak dihitung; semuanya sudah ada: tombolnya mati', (tester) async {
        List<SoalBank> soal(int ada) => [
          for (var i = 0; i < 16; i++)
            _b('p$i', StatusBank.disetujui, 'Soal $i', i, dipakai: [
              if (i < ada) {'ujianId': 'ujian-1', 'soalId': 'b-p$i'},
            ]),
        ];
        final h = await _pasang(tester, mapel: 'pk', soal: soal(10));
        await tester.tap(find.text('Pilih yang disetujui (16)'));
        await tester.pumpAndSettle();
        await _bukaSalin(tester);
        await _pilihTryout(tester);
        expect(find.text('6 dari 16 soal akan disalin, 10 dilewati.'), findsOneWidget);
        expect(tester.widget<ButtonStyleButton>(tombol()).onPressed, isNotNull);
        h.repo.isiBankSoalSemua(soal(16));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();
        await _bukaSalin(tester);
        await _pilihTryout(tester);
        expect(find.text('Tidak ada soal yang akan disalin: semuanya sudah ada di tryout ini.'), findsOneWidget);
        expect(tester.widget<ButtonStyleButton>(tombol()).onPressed, isNull);
      });
    });

    for (final (l, t) in [(390.0, 844.0), (1440.0, 900.0)]) {
      testWidgets('koneksi putus di tengah, ${l.toInt()}x${t.toInt()}: proses dan pesannya terlihat tanpa menggulir, lalu hanya sisanya yang dikirim (A-228)', (tester) async {
        final soal = [
          for (final m in ['pu', 'pk', 'pm'])
            for (var i = 0; i < 2; i++) _b('$m$i', StatusBank.disetujui, 'Soal tentang $m $i', i, mapel: m),
        ];
        final tryout = Ujian(
          id: 'ujian-1',
          judul: 'Tryout UTBK 1',
          terbit: true,
          buka: DateTime.utc(2027, 5, 1),
          tutup: DateTime.utc(2027, 5, 2),
          subtes: const [
            Subtes(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU', durasiDetik: 1200, targetSoal: 30),
            Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200, targetSoal: 20),
            Subtes(id: 'pm', nama: 'Penalaran Matematika', singkatan: 'PM', durasiDetik: 1200, targetSoal: 20),
          ],
        );
        var ke = 0;
        final putus = Completer<Map<String, Object?>>();
        final fungsi = FakeFungsiBimbel()
          ..aturDengan(Kontrak.callableKelolaBankSoal, (data) {
            ke++;
            return ke == 2 ? putus.future : {'disalin': (data['soalIds'] as List).length, 'dilewati': <Object>[]};
          }, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
        await _pasang(tester, soal: soal, fungsi: fungsi, ujian: [tryout], lebar: l, tinggi: t);
        await tester.enterText(find.byKey(const ValueKey('cari-bank')), 'soal tentang');
        await tester.pumpAndSettle();
        await ketuk(tester, find.text('Pilih yang disetujui (6)'));
        await _bukaSalin(tester);
        await _pilihTryout(tester);
        await tester.tap(tombolBank('Salin ke tryout').last);
        await tester.pump();
        await tester.pump();
        expect(find.byType(LinearProgressIndicator).hitTestable(), findsOneWidget);
        putus.completeError(const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
        await tester.pumpAndSettle();
        expect(find.text('2 soal sudah disalin, sisanya belum. ${GalatBimbel.pesanTakTerjangkau}').hitTestable(), findsOneWidget);
        expect(find.text('4 soal akan disalin.').hitTestable(), findsOneWidget);
        await _jalankanSalin(tester);
        final p = fungsi.panggilanUntuk(Kontrak.callableKelolaBankSoal, aksi: Kontrak.aksiKelolaBankSoalSalinKeTryout);
        expect([for (final x in p) x.data['subtesId']], ['pu', 'pk', 'pk', 'pm']);
        expect(find.text('6 soal disalin ke Tryout UTBK 1.'), findsOneWidget);
      });
    }

    testWidgets('tryout berjudul sama dibedakan status dan tanggalnya; yang sudah ditutup paling bawah (A-228)', (tester) async {
      Ujian u(String id, int tahun, {required bool terbit}) => Ujian(
        id: id,
        judul: 'Tryout 1',
        terbit: terbit,
        buka: DateTime.utc(tahun, 4, 12, 1),
        tutup: DateTime.utc(tahun, 4, 13),
        subtes: const [Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200)],
      );
      for (final (l, t, skala) in [(1280.0, 800.0, 1.0), (360.0, 640.0, 2.0)]) {
        await _pasang(tester, mapel: 'pk', ujian: [u('tutup', 2026, terbit: true), u('draf', 2027, terbit: false), u('nanti', 2027, terbit: true)], lebar: l, tinggi: t, skala: skala);
        await ketuk(tester, find.text('Pilih yang disetujui (2)'));
        await _bukaSalin(tester);
        await ketuk(tester, find.byKey(const ValueKey('tryout-tujuan')));
        final baris = ['Draf · mulai 12 April 2027', 'Terbit · belum dibuka · mulai 12 April 2027', 'Ditutup · mulai 12 April 2026'];
        final y = [for (final b in baris) tester.getTopLeft(find.text(b).last).dy];
        expect(y, orderedEquals([...y]..sort()));
        expect(tester.takeException(), isNull);
        await tester.tap(find.text(baris.first).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(baris.first), findsNothing, reason: 'kolomnya hanya berisi judul');
        expect(find.descendant(of: find.byKey(const ValueKey('tryout-tujuan')), matching: find.text('Tryout 1')), findsOneWidget);
        expect(find.byKey(const ValueKey('subtes-draf-pk')), findsOneWidget);
      }
    });

    testWidgets('belum ada tryout: dijelaskan', (tester) async {
      await _pasang(tester, mapel: 'pk', ujian: const []);
      await _centangDua(tester);
      await _bukaSalin(tester);
      expect(find.text('Belum ada tryout. Buat tryout dulu di menu Tryout.'), findsOneWidget);
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (l, t) in ukuranLayar) {
      for (final skala in skalaTeks) {
        final nama = '${l.toInt()}x${t.toInt()} skala $skala tanpa overflow';
        testWidgets('kartu modul $nama', (tester) async {
          await _pasang(tester, lebar: l, tinggi: t, skala: skala);
          final a = await telusuriSemua(tester);
          expect(a.teks, containsAll(['Bank soal', '7 soal · 1 sudah dipakai di tryout', 'Penalaran Umum', 'Pengetahuan Kuantitatif', 'Penalaran Matematika']));
        });
        testWidgets('daftar mapel $nama', (tester) async {
          await _pasang(tester, mapel: 'pk', lebar: l, tinggi: t, skala: skala);
          final a = await telusuriSemua(tester);
          expect(a.teks, containsAll(['Pengetahuan Kuantitatif', '5 soal', 'Pilih yang disetujui (2)', 'Soal tentang pecahan', 'Dipakai di Tryout UTBK 1', 'Soal draf milik tentor']));
        });
        testWidgets('dialog salin $nama', (tester) async {
          await _pasang(tester, mapel: 'pk', lebar: l, tinggi: t, skala: skala);
          await ketuk(tester, find.text('Pilih yang disetujui (2)'));
          expect(tester.takeException(), isNull);
          await _bukaSalin(tester);
          await _pilihTryout(tester);
          final d = await telusuriSemua(tester, gulir: find.byType(Dialog));
          expect(d.teks, containsAll(['Salin ke tryout', '2 soal dipilih.', '1 dari 2 soal akan disalin, 1 dilewati.', 'Tryout tujuan', 'Subtes tujuan', 'Pengetahuan Kuantitatif (PK)', 'Batal']));
        });
      }
    }
  });
}

/// Tekan "Salin ke tryout" di dalam dialog.
Future<void> _jalankanSalin(WidgetTester tester) async {
  await tester.tap(tombolBank('Salin ke tryout').last);
  await tester.pumpAndSettle();
}
