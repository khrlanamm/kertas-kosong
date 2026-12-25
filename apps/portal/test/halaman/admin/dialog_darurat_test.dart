import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/dialog_darurat.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/fungsi.dart';
import 'package:portal/widget/spanduk.dart';

import '../../bimbel/bantu/bantu_telusur.dart';
import '../../bimbel/rute/bantu_rute.dart';
import 'bantu_tryout.dart';

// Dialog "Bantu ...": pesan menyebut waktu yang benar-benar didapat peserta, tryout yang sudah ditutup tidak menawarkan tindakan,
// penolakan server tampil di dalam dialog, dan riwayat memuat nama admin yang menolong.

/// 3 Mei 2027 pukul 10.00 WIB; tryoutnya ditutup pukul 11.00 WIB.
final _sekarang = DateTime.utc(2027, 5, 3, 3);
final _tutup = DateTime.utc(2027, 5, 3, 4);

Ujian _ujian({DateTime? tutup}) => Ujian(
  id: 'u1',
  judul: 'Tryout Contoh',
  terbit: true,
  buka: DateTime.utc(2027, 5, 3),
  tutup: tutup ?? _tutup,
  subtes: const [
    Subtes(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU', durasiDetik: 1800),
    Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200),
  ],
);

Sesi _sesi({String? aktif, List<String> selesai = const [], List<RiwayatAdmin> riwayat = const []}) =>
    Sesi(id: 's1', uid: 'uid-1', ujianId: 'u1', nama: 'Ani', subtesAktif: aktif, subtesSelesai: selesai, riwayatAdmin: riwayat);

class _Fungsi implements LayananFungsi {
  final List<({String subtesId, AksiPengerjaan aksi, int menit})> panggilan = [];
  ({DateTime? batas, int menit}) hasil = (batas: null, menit: 0);
  Object? galat;

  /// Bila diisi, jawabannya menunggu ini dulu.
  Future<void>? tahan;

  @override
  Future<({DateTime? batas, int menit})> aturPengerjaan({
    required String ujianId,
    required String uid,
    required String subtesId,
    required AksiPengerjaan aksi,
    int menit = 0,
  }) async {
    panggilan.add((subtesId: subtesId, aksi: aksi, menit: menit));
    await tahan;
    if (galat != null) throw galat!;
    return hasil;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<_Fungsi> _buka(
  WidgetTester tester, {
  required Sesi sesi,
  Ujian? ujian,
  Stream<Ujian?>? aliran,
  Stream<DateTime>? detak,
  Map<String, Pengguna> pengguna = const {},
  double lebar = 1280,
  double tinggi = 900,
  double skala = 1.0,
}) async {
  aturLayar(tester, lebar, tinggi);
  final fungsi = _Fungsi();
  final u = ujian ?? _ujian();
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        detakProvider.overrideWith((ref) => detak ?? Stream.value(_sekarang)),
        ujianProvider.overrideWith((ref, id) => aliran ?? Stream.value(u)),
        repoProvider.overrideWithValue(RepoTryoutPalsu(const [])..pengguna = pengguna),
        fungsiProvider.overrideWithValue(fungsi),
      ],
      child: MaterialApp(
        builder: skalaBuilder(skala),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => bukaDialogDarurat(context, ujian: u, sesi: sesi),
              child: const Text('buka dialog'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('buka dialog'));
  await tester.pumpAndSettle();
  return fungsi;
}

Finder _tombol(AksiPengerjaan aksi) => find.widgetWithText(FilledButton, aksi.label);

Finder _diDialog(Finder f) => find.descendant(of: find.byType(AlertDialog), matching: f);

final _pilihan = find.byType(DropdownButtonFormField<String>);
const _pesanTutup = 'Tryout sudah ditutup, jadi peserta tidak bisa dibantu dari sini. Perpanjang waktu tutupnya di tab Pengaturan dulu.';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('pesan menyebut waktu yang benar-benar didapat', () {
    Future<void> tekan(WidgetTester tester, AksiPengerjaan aksi) async {
      await tester.tap(_tombol(aksi));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    }

    testWidgets('tambah waktu', (tester) async {
      final fungsi = await _buka(tester, sesi: _sesi(aktif: 'pu'));
      fungsi.hasil = (batas: DateTime.utc(2027, 5, 3, 3, 25), menit: 10);
      await tekan(tester, AksiPengerjaan.tambahWaktu);
      expect(fungsi.panggilan, [(subtesId: 'pu', aksi: AksiPengerjaan.tambahWaktu, menit: 10)]);
      expect(find.text('Waktu Ani ditambah 10 menit, sampai pukul 10.25 WIB.'), findsOneWidget);
    });

    testWidgets('tambah waktu yang terpotong waktu tutup', (tester) async {
      final fungsi = await _buka(tester, sesi: _sesi(aktif: 'pu'));
      fungsi.hasil = (batas: _tutup, menit: 3);
      await tekan(tester, AksiPengerjaan.tambahWaktu);
      expect(
        find.text(
          'Waktu Ani hanya bertambah 3 menit karena tryout ditutup pukul 11.00 WIB. '
          'Perpanjang waktu tutup di tab Pengaturan bila perlu lebih.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('buka ulang', (tester) async {
      final fungsi = await _buka(tester, sesi: _sesi(selesai: ['pu']));
      fungsi.hasil = (batas: DateTime.utc(2027, 5, 3, 3, 10), menit: 10);
      await tekan(tester, AksiPengerjaan.bukaUlang);
      expect(find.text('Subtes Ani dibuka lagi selama 10 menit, sampai pukul 10.10 WIB.'), findsOneWidget);
    });

    testWidgets('buka ulang yang terpotong waktu tutup', (tester) async {
      final fungsi = await _buka(tester, sesi: _sesi(selesai: ['pu']));
      fungsi.hasil = (batas: _tutup, menit: 4);
      await tekan(tester, AksiPengerjaan.bukaUlang);
      expect(
        find.text(
          'Subtes Ani hanya dibuka 4 menit karena tryout ditutup pukul 11.00 WIB. '
          'Perpanjang waktu tutup di tab Pengaturan bila perlu lebih.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('pilihan yang diganti selagi menunggu server tidak mengubah pesannya', (tester) async {
      final fungsi = await _buka(tester, sesi: _sesi(aktif: 'pu'));
      final jawab = Completer<void>();
      fungsi
        ..hasil = (batas: DateTime.utc(2027, 5, 3, 3, 25), menit: 10)
        ..tahan = jawab.future;
      await tester.tap(_tombol(AksiPengerjaan.tambahWaktu));
      await tester.pump();
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('30 menit').last, warnIfMissed: false);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text(AksiPengerjaan.bukaUlang.keterangan), warnIfMissed: false);
      await tester.pump();
      jawab.complete();
      await tester.pumpAndSettle();
      expect(fungsi.panggilan, [(subtesId: 'pu', aksi: AksiPengerjaan.tambahWaktu, menit: 10)]);
      expect(find.text('Waktu Ani ditambah 10 menit, sampai pukul 10.25 WIB.'), findsOneWidget);
    });

    testWidgets('ulang dari awal', (tester) async {
      final fungsi = await _buka(tester, sesi: _sesi(selesai: ['pu']));
      await tester.tap(find.text(AksiPengerjaan.ulangAwal.keterangan));
      await tester.pumpAndSettle();
      await tester.tap(_tombol(AksiPengerjaan.ulangAwal));
      await tester.pumpAndSettle();
      await tester.tap(_tombol(AksiPengerjaan.ulangAwal).last);
      await tester.pumpAndSettle();
      expect(fungsi.panggilan.single.aksi, AksiPengerjaan.ulangAwal);
      expect(find.text('Ulang dari awal berhasil untuk Ani.'), findsOneWidget);
    });
  });

  testWidgets('waktu tutup tryout disebut sebelum tombolnya ditekan, dengan tanggal bila harinya lain', (tester) async {
    await _buka(tester, sesi: _sesi(aktif: 'pu'));
    expect(find.text('Tryout ditutup pukul 11.00 WIB.'), findsOneWidget);
    await _buka(tester, sesi: _sesi(aktif: 'pu'), ujian: _ujian(tutup: DateTime.utc(2027, 5, 7, 16, 59)));
    expect(find.text('Tryout ditutup 7 Mei 2027, 23.59 WIB.'), findsOneWidget);
  });

  group('tryout sudah ditutup', () {
    final riwayat = [RiwayatAdmin.dariMap({'aksi': 'bukaUlang', 'subtesId': 'pu', 'menit': 10, 'oleh': 'Pak Budi'})];

    void tertutup(WidgetTester tester) {
      expect(_diDialog(find.widgetWithText(Spanduk, _pesanTutup)), findsOneWidget);
      expect(_pilihan, findsNothing);
      expect(find.byType(RadioListTile<AksiPengerjaan>), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.widgetWithText(TextButton, 'Tutup'), findsOneWidget);
    }

    void terbuka(WidgetTester tester) {
      expect(find.text(_pesanTutup), findsNothing);
      expect(_pilihan, findsOneWidget);
      expect(find.byType(RadioListTile<AksiPengerjaan>), findsNWidgets(3));
      expect(find.byType(FilledButton), findsOneWidget);
    }

    testWidgets('dijelaskan, tanpa tindakan; riwayat bantuan tetap terbaca; diperpanjang: tindakannya kembali', (tester) async {
      final aliran = StreamController<Ujian?>();
      addTearDown(aliran.close);
      final lama = _ujian(tutup: DateTime.utc(2027, 5, 3, 2));
      await _buka(tester, sesi: _sesi(selesai: ['pu'], riwayat: riwayat), ujian: lama, aliran: aliran.stream);
      tertutup(tester);
      expect(find.text('Riwayat bantuan'), findsOneWidget);
      expect(find.textContaining('Buka ulang Penalaran Umum (10 menit)'), findsOneWidget);

      aliran.add(_ujian());
      await tester.pumpAndSettle();
      terbuka(tester);
      expect(find.text('Riwayat bantuan'), findsOneWidget);
    });

    testWidgets('ditutup selagi dialog terbuka: tindakannya hilang', (tester) async {
      final detak = StreamController<DateTime>();
      addTearDown(detak.close);
      detak.add(_sekarang);
      await _buka(tester, sesi: _sesi(aktif: 'pu'), detak: detak.stream);
      terbuka(tester);
      detak.add(_tutup);
      await tester.pumpAndSettle();
      tertutup(tester);
    });
  });

  testWidgets('penolakan server tampil di dalam dialog, dan hilang saat dicoba lagi', (tester) async {
    final fungsi = await _buka(tester, sesi: _sesi(selesai: ['pu']));
    final galat = find.text('Peserta sedang mengerjakan subtes lain.');
    fungsi.galat = const GalatBimbel(kode: 'failed-precondition', pesan: 'Peserta sedang mengerjakan subtes lain.');
    await tester.tap(_tombol(AksiPengerjaan.bukaUlang));
    await tester.pumpAndSettle();
    expect(_diDialog(galat), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing, reason: 'pesan bawah tertutup tirai dialog');

    final jawab = Completer<void>();
    fungsi
      ..galat = null
      ..hasil = (batas: DateTime.utc(2027, 5, 3, 3, 10), menit: 10)
      ..tahan = jawab.future;
    await tester.tap(_tombol(AksiPengerjaan.bukaUlang));
    await tester.pump();
    expect(galat, findsNothing);
    jawab.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining('Subtes Ani dibuka lagi'), findsOneWidget);
    await tutupPesan(tester);
  });

  testWidgets('riwayat memuat nama admin dari akunnya; entri lama memakai nama yang tersimpan', (tester) async {
    Map<String, Object?> entri(String aksi, Map<String, Object?> oleh) =>
        {'aksi': aksi, 'subtesId': 'pu', 'menit': aksi == 'ulangAwal' ? 0 : 5, 'waktu': Timestamp.fromDate(DateTime.utc(2027, 5, 3, 2)), ...oleh};
    await _buka(
      tester,
      sesi: _sesi(
        aktif: 'pu',
        riwayat: [
          RiwayatAdmin.dariMap(entri('tambahWaktu', {'olehUid': 'admin-1'})),
          RiwayatAdmin.dariMap(entri('bukaUlang', {'oleh': 'Pak Budi'})),
          RiwayatAdmin.dariMap(entri('ulangAwal', {'olehUid': 'akun-terhapus'})),
        ],
      ),
      pengguna: {'admin-1': const Pengguna(uid: 'admin-1', nama: 'Bu Sari', email: 'sari@contoh.id', peran: Peran.admin)},
    );
    expect(find.text('Tambah waktu Penalaran Umum (5 menit) · Bu Sari · 3 Mei 2027, 09.00 WIB'), findsOneWidget);
    expect(find.text('Buka ulang Penalaran Umum (5 menit) · Pak Budi · 3 Mei 2027, 09.00 WIB'), findsOneWidget);
    expect(find.text('Ulang dari awal Penalaran Umum · Admin · 3 Mei 2027, 09.00 WIB'), findsOneWidget);
  });

  for (final (lebar, tinggi) in [...ukuranLayar, (844.0, 390.0)]) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        final riwayat = [for (var i = 0; i < 6; i++) RiwayatAdmin(aksi: 'tambahWaktu', subtesId: 'pk', menit: 5, waktu: _sekarang)];
        final fungsi = await _buka(tester, sesi: _sesi(aktif: 'pk', riwayat: riwayat), lebar: lebar, tinggi: tinggi, skala: skala);
        fungsi.galat = const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
        await tester.tap(_tombol(AksiPengerjaan.tambahWaktu));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(_diDialog(find.text(GalatBimbel.pesanTakTerjangkau)), findsOneWidget);
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -2000), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
