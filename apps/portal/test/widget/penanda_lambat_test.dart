import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/bimbel/admin/kabar/hasil_kabar.dart';
import 'package:portal/halaman/bimbel/admin/sertifikat/daftar_sertifikat.dart';
import 'package:portal/halaman/bimbel/admin/sertifikat/siapkan_sertifikat.dart';
import 'package:portal/halaman/siswa/pembahasan.dart';
import 'package:portal/layanan/bimbel/fungsi_bimbel.dart';
import 'package:portal/layanan/fungsi.dart';
import 'package:portal/layanan/panggilan_lambat.dart';
import 'package:portal/widget/bimbel/berkas_pendaftaran.dart';
import 'package:portal/widget/penanda_lambat.dart';
import 'package:portal/widget/umum.dart' show KeteranganLambat;

import '../bimbel/bantu/bantu_portal.dart';
import '../bimbel/bantu/fake_repo_bimbel.dart';
import '../bimbel/bantu/fixture_bimbel.dart';
import '../bimbel/bersama/bantu_bersama.dart' show aturLayar;
import '../bimbel/kabar/bantu_kabar.dart';

/// Pembahasan dipantau seperti panggilan aslinya, dan baru dijawab sesudah [_server] selesai.
class _FungsiTertahan implements LayananFungsi {
  _FungsiTertahan(this._server);

  final Future<void> _server;

  @override
  Future<({List<SoalPembahasan> soal, Map<String, StimulusPeserta> stimulus})> pembahasan(String ujianId) => pantauPanggilan(() async {
    await _server;
    return (soal: const <SoalPembahasan>[], stimulus: const <String, StimulusPeserta>{});
  });

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final kalimat = find.text('Server belum menjawab. Masih menunggu...');

  testWidgets('di portal: tampil di atas dialog, tidak menghalangi tombol di bawahnya, hilang begitu dijawab', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ditekan = <String>[];
    Widget tombolAtas(String nama, VoidCallback saatTekan) => Align(
      alignment: Alignment.topCenter,
      child: SizedBox(width: 390, height: 60, child: TextButton(onPressed: saatTekan, child: Text(nama))),
    );
    await pasangPortal(tester, [
      GoRoute(
        path: '/satu',
        builder: (context, _) => Scaffold(
          body: tombolAtas(
            'halaman',
            () {
              ditekan.add('halaman');
              unawaited(showDialog<void>(context: context, builder: (_) => Dialog.fullscreen(child: tombolAtas('dialog', () => ditekan.add('dialog')))));
            },
          ),
        ),
      ),
    ]);

    final server = Completer<void>();
    unawaited(pantauPanggilan(() => server.future));
    await tester.pump(const Duration(seconds: 14));
    expect(kalimat, findsNothing);
    await tester.pump(const Duration(seconds: 2));
    expect(kalimat, findsOneWidget);
    expect(find.semantics.byPredicate((n) => n.label == 'Server belum menjawab. Masih menunggu...' && n.flagsCollection.isLiveRegion), findsOne);

    final kotak = tester.getRect(kalimat);
    expect(kotak.center.dx, closeTo(195, 1));
    expect(kotak.bottom, lessThan(60), reason: 'di atas layar, menutupi tombol tes ini');
    await tester.tapAt(kotak.center);
    await tester.pumpAndSettle();
    expect(kalimat, findsOneWidget, reason: 'dialog tidak menutupinya');
    expect(find.ancestor(of: kalimat, matching: find.byType(Navigator)), findsNothing);
    await tester.tapAt(kotak.center);
    expect(ditekan, ['halaman', 'dialog']);

    server.complete();
    await tester.pump();
    await tester.pump();
    expect(kalimat, findsNothing);
  });

  testWidgets('layar 320 dengan teks besar: kalimatnya membungkus, tidak meluap', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pasangPortal(tester, [GoRoute(path: '/satu', builder: (_, _) => const Scaffold(body: Text('halaman')))]);
    final server = Completer<void>();
    unawaited(pantauPanggilan(() => server.future));
    await tester.pump(const Duration(seconds: 16));
    await tester.pump();
    expect(kalimat, findsOneWidget);
    final kotak = tester.getRect(kalimat);
    expect(kotak.left, greaterThanOrEqualTo(0));
    expect(kotak.right, lessThanOrEqualTo(320));
    expect(tester.takeException(), isNull);
    server.complete();
    await tester.pump();
  });

  // Panggilan fungsi tidak diulang sendiri sesudah tersambung, jadi kalimat koneksi [Memuat] tidak berlaku untuk isi yang datang
  // dari sana: keterangannya cukup bilah ini.
  group('halaman yang isinya dimuat lewat panggilan fungsi: satu keterangan saja', () {
    // Tes yang gagal sebelum servernya dijawab tidak menularkan bilahnya ke tes berikutnya.
    tearDown(() => panggilanLambat.value = 0);

    /// Pasang [layar] dengan semua panggilan fungsi tertahan sampai completer yang dikembalikan selesai. Dokumen tryout tidak pernah
    /// datang.
    Future<Completer<void>> pasang(WidgetTester tester, Widget layar) async {
      aturLayar(tester, 390, 844);
      final repo = FakeRepoBimbel();
      addTearDown(repo.tutup);
      final server = Completer<void>();
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            ...overrideBimbel(repo: repo, uid: uidAdminContoh),
            fungsiBimbelProvider.overrideWithValue(
              FungsiBimbel((nama, data, {batas}) async {
                await server.future;
                return const {};
              }),
            ),
            fungsiProvider.overrideWithValue(_FungsiTertahan(server.future)),
            ujianProvider.overrideWith((ref, id) => const Stream<Ujian?>.empty()),
            sesiProvider.overrideWith((ref, id) => const AsyncData<Sesi?>(null)),
            detakProvider.overrideWith((ref) => Stream.value(sekarangKabar)),
          ],
          child: MaterialApp(
            builder: (_, child) => PenandaLambat(child: child!),
            home: Scaffold(body: layar),
          ),
        ),
      );
      await tester.pump();
      return server;
    }

    final kalimatMemuat = find.text(KeteranganLambat.kalimat);
    final program = programContoh();
    for (final (nama, memuat, layar) in <(String, String, Widget)>[
      ('pembahasan', 'Memuat pembahasan...', const HalamanPembahasan(ujianId: 'u1')),
      ('hasil formulir', 'Memuat hasil', ListView(children: [HasilKabarAdmin(programId: idProgramContoh, kabar: formulirKabar('f1'))])),
      ('berkas jawaban formulir', 'Memuat berkas', const DialogBerkasJawaban(programId: idProgramContoh, kabarId: 'f1', uid: 'u', qid: 'bukti', judul: 'Bukti')),
      ('berkas pendaftaran', 'Memuat berkas', const DialogBerkasPendaftaran(programId: idProgramContoh, qid: 'bukti', judul: 'Bukti')),
      ('calon penerima sertifikat', 'Memuat calon penerima', ListView(children: [PanelSiapkanSertifikat(program: program, templat: () => '')])),
      ('daftar sertifikat', 'Memuat sertifikat', ListView(children: [PanelDaftarSertifikat(program: program)])),
    ]) {
      testWidgets(nama, (tester) async {
        final server = await pasang(tester, layar);
        await tester.pump(const Duration(seconds: 16));
        expect(find.text(memuat), findsOneWidget);
        expect(kalimat, findsOneWidget);
        expect(kalimatMemuat, findsNothing);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
        server.complete();
        await tester.pump();
        expect(panggilanLambat.value, 0);
      });
    }

    testWidgets('pembahasan sudah dijawab, dokumen tryoutnya belum: kalimat koneksi, karena aliran itu lanjut sendiri', (tester) async {
      final server = await pasang(tester, const HalamanPembahasan(ujianId: 'u1'));
      server.complete();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 16));
      expect(find.text('Memuat pembahasan...'), findsOneWidget);
      expect(kalimatMemuat, findsOneWidget);
      expect(kalimat, findsNothing);
    });
  });
}
