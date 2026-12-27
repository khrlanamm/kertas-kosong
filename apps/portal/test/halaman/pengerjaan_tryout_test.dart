import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/model.dart';
import 'package:portal/halaman/siswa/pengerjaan.dart' show nomorLanjut;
import 'package:portal/layanan/batas_tulis.dart' show lupakanTertunda, tulisanTertunda;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/repo.dart' show KeadaanPengerjaan, maksJejak;
import 'package:portal/util/pengawas.dart' show Pengawas;
import 'package:portal/util/tahan_tutup.dart';
import 'package:portal/widget/konten.dart';
import 'package:portal/widget/umum.dart' show KeteranganLambat;

import '../bimbel/bantu/bantu_telusur.dart' show teksDibangun;
import '../bimbel/bantu/fake_fungsi_bimbel.dart';
import '../bimbel/bantu/fixture_bimbel.dart' show muatFontPortal;
import '../bimbel/fasilitator/bantu_fasilitator.dart' show LayarNyalaPalsu;
import '../bimbel/rute/bantu_rute.dart' show RiwayatPeramban;
import '../widget/gambar_palsu.dart';
import 'bantu_tryout_siswa.dart';

// Halaman pengerjaan tryout: siapa yang boleh memulai waktunya, hitung mundur menurut jam server, dan akhir subtes yang tidak selalu
// berasal dari halaman ini. Penyimpanan jawaban dan daftar soal dasarnya ada di siswa_tryout_test.dart.

const _diulang = 'Panitia mengatur ulang subtes ini. Mulai lagi dari halaman tryout.';
const _ditambah = 'Panitia menambah waktu subtes ini.';
const _unduhanLambat = 'Bagian yang menampilkan soal masih diunduh, jadi jangan muat ulang halaman ini.';
const _masihAda = 'Waktu subtes ini masih ada. Lanjutkan mengerjakan.';
const _waktuHabis = 'Waktu habis. Jawabanmu sudah dikumpulkan otomatis.';
const _dariTempatLain = 'Subtes ini sudah dikumpulkan dari tab atau perangkat lain.';

/// Akhir pesan sesudah server menjawab: `ujianContoh` menyembunyikan hasilnya sampai ditutup (A-224).
const _hasilNanti = ' Hasil diproses setelah tryout ditutup.';

Future<void> _beberapaBingkai(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await muatFontPortal();
  });

  group('memulai hanya lewat tombol Mulai', () {
    testWidgets('alamat yang dibuka langsung: subtes berjalan dilanjutkan, yang belum dimulai membuka halaman tryout tanpa galat', (tester) async {
      final fungsi = FungsiTryoutPalsu(dataPengerjaan());
      var router = await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: fungsi);
      expect(fungsi.mulai.single.lanjutSaja, isTrue);
      expect(find.text('Soal nomor 1'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      final belum = FungsiTryoutPalsu(dataPengerjaan())..belumDimulai = true;
      router = await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: belum);
      expect(router.state.uri.path, alamatDetail);
      expect(belum.mulai, hasLength(1));
      expect(belum.belumDimulai, isTrue, reason: 'waktunya tidak berjalan');
      expect(find.text('Subtes ini belum dimulai.'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Mulai'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      for (final kode in ['permission-denied', 'not-found']) {
        final ditolak = FungsiTryoutPalsu(dataPengerjaan())..galat = GalatBimbel(kode: kode, pesan: 'Tidak bisa.');
        router = await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: ditolak);
        expect(router.state.uri.path, alamatDetail, reason: kode);
        expect(find.text('Tidak bisa.'), findsNothing, reason: kode);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('Batal tidak memulai; Mulai memulai, juga saat dicoba lagi sesudah koneksinya terganggu', (tester) async {
      final fungsi = FungsiTryoutPalsu(dataPengerjaan())
        ..belumDimulai = true
        ..galat = galatJaringan;
      final router = await pasangTryout(tester, lokasi: alamatDetail, fungsi: fungsi);
      await tekanMulai(tester, jawab: 'Batal');
      expect(fungsi.mulai, isEmpty);

      await tekanMulai(tester, tunggu: false);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 2));
      await _beberapaBingkai(tester);
      expect(router.state.uri.path, alamatKerjakan);
      expect(fungsi.mulai, hasLength(3));
      fungsi.galat = null;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Soal nomor 1'), findsOneWidget);
      expect([for (final m in fungsi.mulai) m.lanjutSaja], everyElement(isFalse));
    });

    testWidgets('ditolak sesudah menekan Mulai: pesan server dan tombol ke halaman tryout', (tester) async {
      for (final kode in ['failed-precondition', 'permission-denied', 'not-found']) {
        final fungsi = FungsiTryoutPalsu(dataPengerjaan())..galat = GalatBimbel(kode: kode, pesan: 'Tryout ini belum dibuka.');
        final router = await pasangTryout(tester, lokasi: alamatDetail, fungsi: fungsi);
        await tekanMulai(tester);
        expect(find.text('Tryout ini belum dibuka.'), findsOneWidget, reason: kode);
        expect(find.text('Coba lagi'), findsNothing, reason: kode);
        expect(fungsi.mulai, hasLength(1), reason: kode);
        await tester.tap(find.text('Ke halaman tryout'));
        await tester.pumpAndSettle();
        expect(router.state.uri.path, alamatDetail, reason: kode);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('waktu subtes baru dimulai sesudah pembaca rumusnya terunduh (A-229)', (tester) async {
      var gagal = true;
      Konten.aturPemuat(() async {
        if (gagal) throw StateError('DeferredLoadException');
      });
      addTearDown(() async {
        Konten.aturPemuat(() async {});
        await Konten.siapkan();
      });
      final fungsi = FungsiTryoutPalsu(dataPengerjaan())..belumDimulai = true;
      await pasangTryout(tester, lokasi: alamatDetail, fungsi: fungsi);
      await tekanMulai(tester);
      expect(find.text(Konten.pesanGagal), findsOneWidget);
      expect(fungsi.mulai, isEmpty);

      final unduhan = Completer<void>();
      Konten.aturPemuat(() => unduhan.future);
      await tester.tap(find.text('Coba lagi'));
      await _beberapaBingkai(tester);
      expect(find.text('Menyiapkan soal...'), findsOneWidget);
      expect(fungsi.mulai, isEmpty);

      // Unduhan yang lama tidak disebut putus koneksi, supaya halamannya tidak dimuat ulang.
      await tester.pump(KeteranganLambat.batas);
      expect(find.text('$_unduhanLambat Waktu subtes belum berjalan.'), findsOneWidget);
      expect(find.text(KeteranganLambat.kalimat), findsNothing);

      // Sesudah itu yang ditunggu jawaban server, dan keterangannya dihitung lagi dari awal.
      gagal = false;
      fungsi.tahanMulai = Completer();
      unduhan.complete();
      await _beberapaBingkai(tester);
      expect(find.text('Menyiapkan soal...'), findsOneWidget);
      expect(find.textContaining(_unduhanLambat), findsNothing);
      expect(find.text(KeteranganLambat.kalimat), findsNothing);
      await tester.pump(KeteranganLambat.batas);
      expect(find.text(KeteranganLambat.kalimat), findsOneWidget);
      fungsi.tahanMulai!.complete();
      await tester.pumpAndSettle();
      expect(fungsi.mulai.single.lanjutSaja, isFalse);
      expect(find.text('Soal nomor 1'), findsOneWidget);
    });

    testWidgets('Lanjutkan tidak membawa izin memulai', (tester) async {
      final fungsi = FungsiTryoutPalsu(dataPengerjaan());
      await pasangTryout(
        tester,
        lokasi: alamatDetail,
        fungsi: fungsi,
        sesi: Stream.value(const [Sesi(id: 'u1_x', uid: 'x', ujianId: 'u1', subtesAktif: 'pu')]),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Lanjutkan'));
      await tester.pumpAndSettle();
      expect(fungsi.mulai.single.lanjutSaja, isTrue);
      expect(find.text('Soal nomor 1'), findsOneWidget);
    });
  });

  group('jawaban server untuk Mulai tidak tiba', () {
    const hilang = GalatBimbel(kode: 'deadline-exceeded', pesan: GalatBimbel.pesanTakTerjangkau);
    const mencobaLagi = 'Waktu subtes mungkin sudah berjalan, jadi jangan tutup halaman ini.';

    testWidgets('dikirim ulang sendiri dengan batas tunggu yang membesar, dan selama itu waktunya disebut mungkin berjalan', (tester) async {
      final fungsi = FungsiTryoutPalsu(dataPengerjaan())..galatMulai.addAll([hilang, const GalatBimbel(kode: 'aborted', pesan: 'Sibuk.')]);
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: fungsi, tunggu: false);
      await _beberapaBingkai(tester);
      expect(find.text('Koneksi terganggu. Mencoba lagi (1 dari 2). $mencobaLagi'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await _beberapaBingkai(tester);
      expect(find.text('Koneksi terganggu. Mencoba lagi (2 dari 2). $mencobaLagi'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Soal nomor 1'), findsOneWidget);
      expect([for (final m in fungsi.mulai) m.batas.inSeconds], [15, 30, 60]);
    });

    testWidgets('tetap gagal: pesannya menyebut waktu, dan Coba lagi mulai dari batas tunggu terpendek', (tester) async {
      final fungsi = FungsiTryoutPalsu(dataPengerjaan())..galatMulai.addAll([hilang, hilang, hilang]);
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: fungsi, tunggu: false);
      await _beberapaBingkai(tester);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(
        find.text('Server belum menjawab. Waktu subtes ini mungkin sudah berjalan, jadi tekan Coba lagi begitu koneksimu kembali.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Soal nomor 1'), findsOneWidget);
      expect([for (final m in fungsi.mulai) m.batas.inSeconds], [15, 30, 60, 15]);
    });

    testWidgets('pembaca rumus yang gagal diunduh saat subtes dilanjutkan: diulang sendiri, dan pesannya menyebut waktu', (tester) async {
      var putus = true;
      var diminta = 0;
      Konten.aturPemuat(() async {
        diminta++;
        if (putus) throw StateError('DeferredLoadException');
      });
      addTearDown(() async {
        Konten.aturPemuat(() async {});
        await Konten.siapkan();
      });
      final fungsi = FungsiTryoutPalsu(dataPengerjaan());
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: fungsi, tunggu: false);
      await _beberapaBingkai(tester);
      expect(find.text('Koneksi terganggu. Mencoba lagi (1 dari 2). $mencobaLagi'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await _beberapaBingkai(tester);
      expect(find.text('Koneksi terganggu. Mencoba lagi (2 dari 2). $mencobaLagi'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Soalnya belum bisa dimuat. Waktu subtes ini mungkin sudah berjalan, jadi tekan Coba lagi begitu koneksimu kembali. '
          'Kalau tetap gagal, muat ulang halaman ini.',
        ),
        findsOneWidget,
      );
      expect((diminta, fungsi.mulai.length), (3, 0));

      // Tersambung lagi di tengah percobaan berikutnya: permintaan ke server mulai dari percobaan pertamanya.
      fungsi.tahanMulai = Completer();
      await tester.tap(find.text('Coba lagi'));
      await _beberapaBingkai(tester);
      putus = false;
      await tester.pump(const Duration(seconds: 1));
      await _beberapaBingkai(tester);
      expect(find.text('Menyiapkan soal...'), findsOneWidget);
      expect(fungsi.mulai.single.lanjutSaja, isTrue);
      fungsi.tahanMulai!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Soal nomor 1'), findsOneWidget);
      expect(diminta, 5);
    });

    testWidgets('unduhan pembaca rumus yang lama saat subtes dilanjutkan: keterangannya menyebut waktu', (tester) async {
      final unduhan = Completer<void>();
      Konten.aturPemuat(() => unduhan.future);
      addTearDown(() async {
        Konten.aturPemuat(() async {});
        await Konten.siapkan();
      });
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: FungsiTryoutPalsu(dataPengerjaan()), tunggu: false);
      await _beberapaBingkai(tester);
      await tester.pump(KeteranganLambat.batas);
      expect(find.text('$_unduhanLambat Waktu subtes ini mungkin sudah berjalan.'), findsOneWidget);
      unduhan.complete();
      await tester.pumpAndSettle();
      expect(find.text('Soal nomor 1'), findsOneWidget);
    });

    testWidgets('halaman ditinggalkan selama jeda: tidak dikirim lagi', (tester) async {
      final fungsi = FungsiTryoutPalsu(dataPengerjaan())..galatMulai.add(hilang);
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: fungsi, tunggu: false);
      await _beberapaBingkai(tester);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      expect(fungsi.mulai, hasLength(1));
    });
  });

  group('soal yang dibuka saat dilanjutkan', () {
    test('nomorLanjut: sesudah soal terakhir yang terjawab', () {
      final soal = [for (var i = 1; i <= 6; i++) soalPg(i)];
      int lanjut(Set<int> terjawab) => nomorLanjut(soal, (s) => terjawab.contains(soal.indexOf(s) + 1));
      expect(lanjut({}), 0);
      expect(lanjut({1, 2, 4}), 4, reason: 'soal 3 yang dilewati tidak dibuka lagi');
      expect(lanjut({1, 2, 3, 4, 5, 6}), 5);
      expect(nomorLanjut(const [], (_) => true), 0);
    });

    testWidgets('soal sesudah jawaban terakhir; benar/salah yang baru terisi sebagian dihitung belum terjawab', (tester) async {
      const bs = SoalPeserta(id: 'bs', tipe: TipeSoal.bs, teks: 'Soal benar salah', pernyataan: [Opsi('p1', 'Satu'), Opsi('p2', 'Dua')]);
      final soal = [soalPg(1), soalPg(2), bs, soalPg(4)];
      for (final (jawaban, dibuka) in [
        ({'s1': 'A', 's2': 'B'}, 'Soal benar salah'),
        ({
          's1': 'A',
          'bs': {'p1': true},
        }, 'Soal nomor 2'),
        (const <String, Object?>{}, 'Soal nomor 1'),
      ]) {
        await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: FungsiTryoutPalsu(dataPengerjaan(soal: soal, jawaban: jawaban)));
        expect(find.text(dibuka), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('hitung mundur memakai jam server', () {
    late JamUji jam;
    setUp(() => jam = JamUji());

    FakeFungsiBimbel waktuServer() =>
        FakeFungsiBimbel()..aturDengan(Kontrak.callableWaktuServer, (_) => {'sekarangMs': jam.server.millisecondsSinceEpoch});

    testWidgets('jam perangkat yang meloncat diukur ulang: sisa waktunya tetap, dan subtes tidak dikumpulkan', (tester) async {
      for (final loncatan in const [Duration(minutes: 62), Duration(minutes: -10)]) {
        final fungsi = FungsiTryoutPalsu(dataPengerjaan(sekarang: jam.server, sisa: const Duration(minutes: 30)));
        final layanan = waktuServer();
        await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: fungsi, fungsiBimbel: layanan, jam: jam);
        expect(find.text('30:00'), findsOneWidget);
        await jam.lewati(tester, const Duration(seconds: 5));
        expect(find.text('29:55'), findsOneWidget);
        final diukur = layanan.panggilanUntuk(Kontrak.callableWaktuServer).length;

        jam.meleset += loncatan;
        await jam.lewati(tester, const Duration(seconds: 1));
        await _beberapaBingkai(tester);
        expect(find.text('29:54'), findsOneWidget, reason: '$loncatan');
        await jam.lewati(tester, const Duration(seconds: 4));
        expect(find.text('29:50'), findsOneWidget, reason: '$loncatan');
        expect(layanan.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(diukur + 1), reason: 'satu loncatan, satu pengukuran');
        expect(fungsi.mintaKumpul, isEmpty);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('jam meloncat saat server tidak menjawab: ditunggu 5 detik, lalu server yang memastikan waktunya masih ada', (tester) async {
      final fungsi = FungsiTryoutPalsu(dataPengerjaan(sekarang: jam.server, sisa: const Duration(minutes: 30)));
      final layanan = waktuServer();
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: fungsi, fungsiBimbel: layanan, jam: jam);
      final batas = fungsi.data.batas;
      final tertahan = layanan.tahan(Kontrak.callableWaktuServer);
      jam.meleset += const Duration(minutes: 62);
      await jam.lewati(tester, const Duration(seconds: 5));
      expect(fungsi.mintaKumpul, isEmpty, reason: 'pengukurannya masih ditunggu');

      fungsi.belumHabis = (batas: batas, sekarang: jam.server.add(const Duration(seconds: 1)));
      await jam.lewati(tester, const Duration(seconds: 1));
      await _beberapaBingkai(tester);
      expect(fungsi.mintaKumpul, [true]);
      expect(find.text(_masihAda), findsOneWidget);
      expect(find.text('Soal nomor 1'), findsOneWidget);
      expect(find.text('29:54'), findsOneWidget);
      expect(fungsi.dikumpulkan, isEmpty);
      tertahan.complete({'sekarangMs': jam.server.millisecondsSinceEpoch});
      await tester.pump();
    });

    testWidgets('jawaban Mulai yang lama di jalan: hitung mundurnya tetap berakhir di batas server', (tester) async {
      final fungsi = FungsiTryoutPalsu(dataPengerjaan(sekarang: jam.server, sisa: const Duration(minutes: 30)))..tahanMulai = Completer();
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: fungsi, jam: jam, tunggu: false);
      await jam.lewati(tester, const Duration(seconds: 8));
      fungsi.tahanMulai!.complete();
      await _beberapaBingkai(tester);
      expect(find.text('Soal nomor 1'), findsOneWidget);
      await jam.lewati(tester, const Duration(seconds: 1));
      expect(find.text('29:51'), findsOneWidget);
    });

    testWidgets('jawaban ditolak: jam diukur ulang paling sering sekali per 10 detik, dan waktu yang sudah habis dikumpulkan', (tester) async {
      final fungsi = FungsiTryoutPalsu(dataPengerjaan(sekarang: jam.server, sisa: const Duration(minutes: 5)));
      final layanan = waktuServer();
      final repo = RepoTryoutPalsu();
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: fungsi, repo: repo, fungsiBimbel: layanan, jam: jam, lebar: 1280);
      final diukur = layanan.panggilanUntuk(Kontrak.callableWaktuServer).length;
      repo.galatSimpan = 'permission-denied';
      for (final pilihan in ['Pilihan A', 'Pilihan B', 'Pilihan A']) {
        await tester.tap(find.text(pilihan));
        await _beberapaBingkai(tester);
      }
      expect(layanan.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(diukur + 1));
      expect(fungsi.mintaKumpul, isEmpty, reason: 'waktunya masih ada: penolakan saja tidak mengumpulkan');
      await jam.lewati(tester, const Duration(seconds: 10));
      await tester.tap(find.text('Pilihan B'));
      await _beberapaBingkai(tester);
      expect(layanan.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(diukur + 2));

      // Jam server ternyata sudah melewati batas, tanpa loncatan di perangkat ini.
      jam.server = jam.server.add(const Duration(minutes: 10));
      jam.meleset -= const Duration(minutes: 10);
      await jam.lewati(tester, const Duration(seconds: 10));
      expect(fungsi.mintaKumpul, isEmpty);
      await tester.tap(find.text('Pilihan A'));
      await tester.pumpAndSettle();
      expect(fungsi.mintaKumpul, [true]);
      expect(find.text('$_waktuHabis 1 jawaban terakhir tidak diterima karena waktunya sudah habis.$_hasilNanti'), findsOneWidget);
    });

    testWidgets('waktu catatan pengawasan juga menurut jam server, walau jam perangkat meleset 2 jam', (tester) async {
      jam.meleset = const Duration(hours: 2);
      final repo = RepoTryoutPalsu();
      await pasangTryout(
        tester,
        lokasi: alamatKerjakan,
        fungsi: FungsiTryoutPalsu(dataDiawasi(pelanggaran: 0, batas: 0, sekarang: jam.server)),
        repo: repo,
        jam: jam,
      );
      Pengawas.terakhir!.onPelanggaran('salin');
      await tester.pumpAndSettle();
      expect(repo.catatan.single.jenis, 'salin');
      expect(repo.catatan.single.waktu, jam.server);
    });
  });

  testWidgets('banyaknya catatan pengawasan sebelumnya ikut dikirim, supaya yang ke-301 tidak ditolak bersama waktunya', (tester) async {
    final repo = RepoTryoutPalsu();
    await pasangTryout(
      tester,
      lokasi: alamatKerjakan,
      fungsi: FungsiTryoutPalsu(dataDiawasi(pelanggaran: maksJejak - 1, batas: 0)),
      repo: repo,
    );
    for (var i = 0; i < 2; i++) {
      Pengawas.terakhir!.onPelanggaran('salin');
      await tester.pumpAndSettle();
    }
    expect([for (final c in repo.catatan) c.tercatat], [maksJejak - 1, maksJejak]);
  });

  group('waktu tambahan selagi dikumpulkan otomatis', () {
    late JamUji jam;
    late RepoTryoutPalsu repo;
    late FungsiTryoutPalsu fungsi;

    /// Satu jawaban belum terkirim karena koneksinya putus, lalu waktunya habis.
    Future<void> sampaiHabis(WidgetTester tester) async {
      jam = JamUji();
      repo = RepoTryoutPalsu()..tahan = Completer<void>();
      fungsi = FungsiTryoutPalsu(dataPengerjaan(sekarang: jam.server, sisa: const Duration(seconds: 3)));
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: fungsi, repo: repo, jam: jam, lebar: 1280);
      await tester.tap(find.text('Pilihan A'));
      await jam.lewati(tester, const Duration(seconds: 4));
      expect(find.text('Mengumpulkan jawaban...'), findsOneWidget);
    }

    KeadaanPengerjaan keadaan(Duration sisa) => (batas: jam.server.add(sisa), selesai: false);

    testWidgets('tiba saat jawaban terakhir masih dikirim: kembali ke soal, dan pengumpulannya tidak diteruskan', (tester) async {
      await sampaiHabis(tester);
      repo.keadaan.add(keadaan(const Duration(minutes: 10)));
      await _beberapaBingkai(tester);
      expect(find.text(_ditambah), findsOneWidget);
      expect(find.text('Soal nomor 1'), findsOneWidget);
      repo.tahan!.complete();
      await jam.lewati(tester, const Duration(seconds: 12));
      expect(fungsi.mintaKumpul, isEmpty);
      expect(repo.nilai.last, 'A');
      await tester.tap(find.text('Pilihan B'));
      await _beberapaBingkai(tester);
      expect(repo.nilai.last, 'B');
    });

    testWidgets('tiba saat permintaan mengumpulkan sedang dikirim, yang lalu gagal: tidak dicoba lagi', (tester) async {
      await sampaiHabis(tester);
      fungsi
        ..tahanKumpul = Completer<void>()
        ..galatKumpul = galatJaringan;
      repo.tahan!.complete();
      await _beberapaBingkai(tester);
      expect(fungsi.mintaKumpul, [true]);
      repo.keadaan.add(keadaan(const Duration(minutes: 10)));
      await _beberapaBingkai(tester);
      expect(find.text('Soal nomor 1'), findsOneWidget);
      fungsi.tahanKumpul!.complete();
      await jam.lewati(tester, const Duration(seconds: 5));
      expect(fungsi.mintaKumpul, [true]);
      expect(find.text('Soal nomor 1'), findsOneWidget);
    });

    testWidgets('belum diketahui halaman ini: server tidak menutup subtesnya, dan batas barunya dipakai sampai habis', (tester) async {
      await sampaiHabis(tester);
      fungsi.belumHabis = (batas: jam.server.add(const Duration(minutes: 10)), sekarang: jam.server);
      repo.tahan!.complete();
      await _beberapaBingkai(tester);
      expect(find.text(_masihAda), findsOneWidget);
      expect(find.text('10:00'), findsOneWidget);
      await jam.lewati(tester, const Duration(minutes: 9, seconds: 50));
      expect(fungsi.mintaKumpul, [true]);
      fungsi.belumHabis = null;
      await jam.lewati(tester, const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(fungsi.mintaKumpul, [true, true]);
      expect(find.text('$_waktuHabis$_hasilNanti'), findsOneWidget);
    });

    testWidgets('hanya waktu habis yang diperiksa lagi oleh server, bukan tombol Kumpulkan dan batas pelanggaran', (tester) async {
      final lewatTombol = FungsiTryoutPalsu(dataPengerjaan());
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: lewatTombol, lebar: 1280);
      await tekanKumpulkan(tester);
      await tester.pumpAndSettle();
      expect(lewatTombol.mintaKumpul, [false]);
      await tester.pumpWidget(const SizedBox());

      final pelanggaran = FungsiTryoutPalsu(dataDiawasi(pelanggaran: 2));
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: pelanggaran);
      Pengawas.terakhir!.onPelanggaran('salin');
      await tester.pumpAndSettle();
      expect(pelanggaran.mintaKumpul, [false]);
      expect(pelanggaran.dikumpulkan, ['pu']);
    });
  });

  group('kiriman yang masih di jalan saat subtesnya dikumpulkan otomatis (A-227)', () {
    late JamUji jam;
    late RepoTryoutPalsu repo;

    setUp(() {
      jam = JamUji();
      repo = RepoTryoutPalsu();
    });

    /// Tunggu detik demi detik sampai subtesnya dikumpulkan, supaya pesannya masih tampil.
    Future<void> sampaiDikumpulkan(WidgetTester tester, FungsiTryoutPalsu fungsi) async {
      for (var i = 0; i < 30 && fungsi.dikumpulkan.isEmpty; i++) {
        await jam.lewati(tester, const Duration(seconds: 1));
      }
      await _beberapaBingkai(tester);
    }

    testWidgets('waktu habis selama luring: tiap jawaban dikirim sekali, walau pengumpulannya dicoba berkali-kali', (tester) async {
      repo.tahan = Completer<void>();
      final fungsi = FungsiTryoutPalsu(dataPengerjaan(sekarang: jam.server, sisa: const Duration(seconds: 3)))..galatKumpul = galatJaringan;
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: fungsi, repo: repo, jam: jam, lebar: 1280);
      await tester.tap(find.text('Pilihan A'));
      await _beberapaBingkai(tester);
      await tester.tap(find.text('Berikutnya'));
      await _beberapaBingkai(tester);
      await tester.tap(find.text('Pilihan B'));
      await jam.lewati(tester, const Duration(seconds: 40));
      expect(fungsi.mintaKumpul.length, greaterThan(2));
      expect(repo.dikirim, ['s1', 's2'], reason: 'kiriman ulang selama luring hanya memanjangkan antrean');
      repo.tahan!.complete();
      fungsi.galatKumpul = null;
      await sampaiDikumpulkan(tester, fungsi);
      expect(repo.disimpan, ['s1', 's2']);
      expect(find.text('$_waktuHabis$_hasilNanti'), findsOneWidget);
    });

    testWidgets('jawaban yang diganti selagi kiriman lamanya di jalan tetap dikirim', (tester) async {
      repo.tahan = Completer<void>();
      await pasangTryout(tester, lokasi: alamatKerjakan, repo: repo);
      await tester.tap(find.text('Pilihan A'));
      await _beberapaBingkai(tester);
      await tester.tap(find.text('Pilihan B'));
      await _beberapaBingkai(tester);
      expect(repo.dikirim, ['s1', 's1']);
      repo.tahan!.complete();
      await tester.pumpAndSettle();
      expect(repo.nilai, ['A', 'B']);
      expect(find.byKey(const ValueKey('gagal-simpan')), findsNothing);
    });

    testWidgets('batas pelanggaran selagi luring: ditunggu sampai jawaban dan catatannya sampai, baru dikumpulkan', (tester) async {
      repo
        ..tahan = Completer<void>()
        ..tahanCatatan = Completer<void>();
      final fungsi = FungsiTryoutPalsu(dataDiawasi(pelanggaran: 2, sekarang: jam.server));
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: fungsi, repo: repo, jam: jam);
      await tester.tap(find.text('Pilihan A'));
      await _beberapaBingkai(tester);
      Pengawas.terakhir!.onPelanggaran('keluarTab');
      await jam.lewati(tester, const Duration(seconds: 30));
      expect(fungsi.mintaKumpul, isEmpty);
      expect(find.textContaining('Pengumpulan dicoba lagi otomatis.'), findsOneWidget);
      expect(find.text('Soal nomor 1'), findsNothing);

      repo.tahan!.complete();
      await jam.lewati(tester, const Duration(seconds: 15));
      expect(repo.disimpan, ['s1']);
      expect(fungsi.mintaKumpul, isEmpty, reason: 'catatan pelanggarannya belum sampai');
      repo.tahanCatatan!.complete();
      await jam.lewati(tester, const Duration(seconds: 15));
      await tester.pumpAndSettle();
      expect(fungsi.mintaKumpul, [false]);
      expect(repo.dikirim, ['s1']);
    });

    testWidgets('batas pelanggaran selagi luring, lalu waktunya habis: dikumpulkan tanpa menunggu lagi', (tester) async {
      repo.tahan = Completer<void>();
      final fungsi = FungsiTryoutPalsu(
        dataDiawasi(pelanggaran: 2, sekarang: jam.server, lain: {'batas': jam.server.add(const Duration(seconds: 25)).millisecondsSinceEpoch}),
      );
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: fungsi, repo: repo, jam: jam);
      await tester.tap(find.text('Pilihan A'));
      await _beberapaBingkai(tester);
      Pengawas.terakhir!.onPelanggaran('keluarTab');
      await jam.lewati(tester, const Duration(seconds: 20));
      expect(fungsi.mintaKumpul, isEmpty);
      await sampaiDikumpulkan(tester, fungsi);
      expect(fungsi.mintaKumpul, [false]);
      expect(find.textContaining('1 jawaban terakhir tidak sempat terkirim karena koneksi terputus.'), findsOneWidget);
      repo.tahan!.complete();
      await tester.pumpAndSettle();
    });
  });

  group('layar tidak mati sendiri selama subtes dikerjakan (A-227)', () {
    testWidgets('diminta sejak halaman dibuka dan di setiap soal, lalu dilepas sesudah dikumpulkan', (tester) async {
      final layar = LayarNyalaPalsu();
      await pasangTryout(tester, lokasi: alamatKerjakan, layar: layar, lebar: 1280);
      final awal = layar.dinyalakan;
      expect(awal, greaterThan(0));
      await tester.tap(find.text('Berikutnya'));
      await tester.pumpAndSettle();
      expect(layar.dinyalakan, awal + 1, reason: 'browser bisa menolak atau melepas permintaan sebelumnya');
      expect(layar.dimatikan, 0);
      await tekanKumpulkan(tester);
      await tester.pumpAndSettle();
      expect(layar.dimatikan, greaterThan(0));
      expect(layar.dinyalakan, awal + 1);
    });

    testWidgets('dilepas saat halamannya ditinggalkan', (tester) async {
      final layar = LayarNyalaPalsu();
      final router = await pasangTryout(tester, lokasi: alamatKerjakan, layar: layar);
      router.go('/ujian');
      await tester.pumpAndSettle();
      expect(layar.dimatikan, 0, reason: 'masih ditanya');
      await tester.tap(find.text('Tinggalkan'));
      await tester.pumpAndSettle();
      expect(layar.dimatikan, 1);
    });
  });

  group('subtes yang ditutup atau diulang di luar halaman ini', () {
    late RepoTryoutPalsu repo;
    late FungsiTryoutPalsu fungsi;

    void tutup() => repo.keadaan.add((batas: fungsi.data.batas, selesai: true));

    Future<GoRouter> pasang(WidgetTester tester, {Duration sisa = const Duration(hours: 1), GalatBimbel? galatKumpul}) {
      repo = RepoTryoutPalsu();
      fungsi = FungsiTryoutPalsu(dataPengerjaan(sisa: sisa))..galatKumpul = galatKumpul;
      return pasangTryout(tester, lokasi: alamatKerjakan, fungsi: fungsi, repo: repo, lebar: 1280, tunggu: sisa > Duration.zero);
    }

    testWidgets('dikumpulkan dari tab lain: pulang ke halaman tryout, dan jawaban yang tidak ikut dikumpulkan disebut', (tester) async {
      var router = await pasang(tester);
      tutup();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, alamatDetail);
      expect(find.text(_dariTempatLain), findsOneWidget);
      expect(fungsi.mintaKumpul, isEmpty);
      await tester.pumpWidget(const SizedBox());

      router = await pasang(tester);
      repo.galatSimpan = 'permission-denied';
      await tester.tap(find.text('Pilihan A'));
      await _beberapaBingkai(tester);
      tutup();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, alamatDetail);
      expect(find.text('$_dariTempatLain 1 jawaban terakhir di halaman ini tidak ikut dikumpulkan.'), findsOneWidget);
    });

    testWidgets('perubahan dokumen yang mendahului jawaban atas Kumpulkan dari halaman ini: satu pesan saja', (tester) async {
      final router = await pasang(tester);
      fungsi.tahanKumpul = Completer<void>();
      await tekanKumpulkan(tester);
      await _beberapaBingkai(tester);
      tutup();
      await _beberapaBingkai(tester);
      expect(router.state.uri.path, alamatKerjakan, reason: 'jawabannya masih di jalan');
      fungsi.tahanKumpul!.complete();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, alamatDetail);
      expect(find.text('Subtes dikumpulkan.$_hasilNanti'), findsOneWidget);
      expect(find.text(_dariTempatLain), findsNothing);
    });

    testWidgets('jawaban atas Kumpulkan hilang di jalan padahal subtesnya sudah ditutup: tetap pulang, kapan pun kabarnya tiba', (tester) async {
      for (final kabarDulu in [true, false]) {
        final router = await pasang(tester);
        fungsi
          ..tahanKumpul = Completer<void>()
          ..galatKumpul = galatJaringan;
        await tekanKumpulkan(tester);
        await _beberapaBingkai(tester);
        if (kabarDulu) tutup();
        await _beberapaBingkai(tester);
        fungsi.tahanKumpul!.complete();
        await _beberapaBingkai(tester);
        if (!kabarDulu) {
          expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
          tutup();
        }
        await tester.pumpAndSettle();
        expect(router.state.uri.path, alamatDetail, reason: 'kabar dulu: $kabarDulu');
        expect(find.text('Subtes dikumpulkan.'), findsOneWidget, reason: 'kabar dulu: $kabarDulu');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('jawaban atas pengumpulan otomatis hilang: kalimat waktu habis, dan tidak dicoba lagi', (tester) async {
      final router = await pasang(tester, sisa: Duration.zero, galatKumpul: galatJaringan);
      await _beberapaBingkai(tester);
      expect(find.textContaining('Pengumpulan dicoba lagi otomatis'), findsOneWidget);
      tutup();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, alamatDetail);
      expect(find.text(_waktuHabis), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(fungsi.mintaKumpul, [true]);
    });

    testWidgets('jawaban yang ditolak server disebut ditolak, bukan masalah koneksi', (tester) async {
      await pasang(tester);
      repo.galatSimpan = 'permission-denied';
      await tester.tap(find.text('Pilihan A'));
      await tester.pumpAndSettle();
      await tekanKumpulkan(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('Subtes belum dikumpulkan: 1 jawaban ditolak server.'), findsOneWidget);
      expect(find.textContaining('Periksa koneksi'), findsNothing);
      expect(fungsi.mintaKumpul, isEmpty);
    });

    testWidgets('diulang dari awal oleh panitia: pesannya sama saat mengerjakan, saat ditekan Kumpulkan, dan saat waktu habis', (tester) async {
      const tidakAda = GalatBimbel(kode: 'not-found', pesan: 'Pengerjaan tidak ditemukan.');
      var router = await pasang(tester);
      repo.keadaan.add(null);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, alamatDetail);
      expect(find.text(_diulang), findsOneWidget);
      expect(fungsi.mintaKumpul, isEmpty);
      await tester.pumpWidget(const SizedBox());

      router = await pasang(tester, galatKumpul: tidakAda);
      await tekanKumpulkan(tester);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, alamatDetail);
      expect(find.text(_diulang), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      router = await pasang(tester, sisa: Duration.zero, galatKumpul: tidakAda);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, alamatDetail);
      expect(find.text(_diulang), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(fungsi.mintaKumpul, [true], reason: 'mengulang tidak mengubah jawabannya');
    });

    testWidgets('pengumpulan otomatis: penolakan tetap menyampaikan pesan server, gangguan jaringan dicoba lagi sampai berhasil', (tester) async {
      const ditolak = GalatBimbel(kode: 'permission-denied', pesan: 'Tryout ini sudah tidak ada.');
      var router = await pasang(tester, sisa: Duration.zero, galatKumpul: ditolak);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, alamatDetail);
      expect(find.text('Tryout ini sudah tidak ada.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      for (final kode in ['unavailable', 'unauthenticated', 'internal']) {
        router = await pasang(tester, sisa: Duration.zero, galatKumpul: GalatBimbel(kode: kode, pesan: 'Gangguan.'));
        await _beberapaBingkai(tester);
        expect(find.textContaining('Pengumpulan dicoba lagi otomatis'), findsOneWidget, reason: kode);
        fungsi.galatKumpul = null;
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        expect(fungsi.mintaKumpul, [true, true], reason: kode);
        expect(router.state.uri.path, alamatDetail, reason: kode);
        expect(find.text('$_waktuHabis$_hasilNanti'), findsOneWidget, reason: kode);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('browser bertanya sebelum tab ditutup, hanya selama ada jawaban yang belum tersimpan (A-226)', () {
    late List<bool> pertanyaan;
    late RepoTryoutPalsu repo;
    final asli = aturPertanyaanPeramban;

    setUp(() {
      pertanyaan = [];
      aturPertanyaanPeramban = pertanyaan.add;
      repo = RepoTryoutPalsu();
    });
    tearDown(() {
      lepasSemuaTahan();
      aturPertanyaanPeramban = asli;
    });

    testWidgets('sejak dipilih atau diketik sampai server menyimpannya', (tester) async {
      repo.tahan = Completer<void>();
      await pasangTryout(tester, lokasi: alamatKerjakan, repo: repo);
      expect(pertanyaan, isEmpty, reason: 'belum ada jawaban');
      await tester.tap(find.text('Pilihan A'));
      await _beberapaBingkai(tester);
      expect(pertanyaan, [true]);
      repo.tahan!.complete();
      await tester.pumpAndSettle();
      expect(repo.disimpan, ['s1']);
      expect(pertanyaan, [true, false]);
      await tester.pumpWidget(const SizedBox());

      pertanyaan.clear();
      await pasangTryout(tester, lokasi: alamatKerjakan, repo: repo, fungsi: FungsiTryoutPalsu(dataPengerjaan(isian: true)));
      await tester.enterText(find.byType(TextField), '12');
      await tester.pump(const Duration(milliseconds: 100));
      expect(repo.disimpan, ['s1'], reason: 'isian menunggu ketikannya berhenti');
      expect(pertanyaan, [true]);
      await tester.pump(const Duration(seconds: 1));
      expect(repo.disimpan, ['s1', 'isi']);
      expect(pertanyaan, [true, false]);
    });

    testWidgets('jawaban yang ditolak server masih ditanyakan sampai berhasil dikirim ulang', (tester) async {
      repo.galatSimpan = 'unavailable';
      await pasangTryout(tester, lokasi: alamatKerjakan, repo: repo);
      await tester.tap(find.text('Pilihan A'));
      await tester.pumpAndSettle();
      expect(pertanyaan, [true]);
      repo.galatSimpan = null;
      await tester.tap(find.byKey(const ValueKey('gagal-simpan')));
      await tester.pumpAndSettle();
      expect(repo.disimpan, ['s1']);
      expect(pertanyaan, [true, false]);
    });

    testWidgets('halaman ditinggalkan selagi jawabannya di jalan: masih ditanyakan sampai jawabannya tiba', (tester) async {
      repo.tahan = Completer<void>();
      final router = await pasangTryout(tester, lokasi: alamatKerjakan, repo: repo);
      await tester.tap(find.text('Pilihan A'));
      await _beberapaBingkai(tester);
      router.go('/ujian');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tinggalkan'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/ujian');
      expect(pertanyaan, [true]);
      expect(tulisanTertunda.value, 1, reason: 'Keluar dan Muat ulang juga bertanya dulu');
      repo.tahan!.complete();
      await tester.pumpAndSettle();
      expect(repo.disimpan, ['s1']);
      expect(tulisanTertunda.value, 0);
      expect(pertanyaan, [true, false]);
      expect(find.byType(SnackBar), findsNothing, reason: 'jawaban yang sampai tidak perlu dikabarkan');
    });

    testWidgets('dilanjutkan selagi jawaban dari kunjungan sebelumnya di jalan: jawabannya ditunggu, paling lama lima detik', (tester) async {
      Future<GoRouter> tinggalkanLaluLanjut(FungsiTryoutPalsu fungsi) async {
        repo.tahan = Completer<void>();
        final router = await pasangTryout(tester, lokasi: alamatKerjakan, repo: repo, fungsi: fungsi, lebar: 1280);
        await tester.tap(find.text('Pilihan A'));
        await _beberapaBingkai(tester);
        router.go('/ujian');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tinggalkan'));
        await tester.pumpAndSettle();
        expect(fungsi.mulai, hasLength(1));
        router.go(alamatKerjakan);
        await _beberapaBingkai(tester);
        expect(fungsi.mulai, hasLength(1), reason: 'jawaban yang belum sampai tidak ada di balasan server');
        return router;
      }

      final sampai = FungsiTryoutPalsu(dataPengerjaan());
      await tinggalkanLaluLanjut(sampai);
      repo.tahan!.complete();
      await tester.pumpAndSettle();
      expect(sampai.mulai, hasLength(2));
      await tester.pumpWidget(const SizedBox());

      final lama = FungsiTryoutPalsu(dataPengerjaan());
      await tinggalkanLaluLanjut(lama);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(lama.mulai, hasLength(2), reason: 'waktu subtesnya terus berjalan');
      expect(find.text('Soal nomor 1'), findsOneWidget);
      // Server menolak jawaban sesudah subtesnya ditutup, jadi tombolnya menunggu juga.
      await tekanKumpulkan(tester);
      await tester.pumpAndSettle();
      expect(find.text('Subtes belum dikumpulkan: perubahan terakhirmu belum terkirim. Periksa koneksi, lalu coba lagi.'), findsOneWidget);
      expect(lama.mintaKumpul, isEmpty);
      repo.tahan!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('jawaban yang baru sampai sesudah batas tunggu itu ikut tampil, tanpa menimpa yang sudah diubah lagi', (tester) async {
      Future<FungsiTryoutPalsu> lanjutLaluSampai({required bool diubah}) async {
        repo.tahan = Completer<void>();
        final fungsi = FungsiTryoutPalsu(dataPengerjaan(isian: true));
        final router = await pasangTryout(tester, lokasi: alamatKerjakan, repo: repo, fungsi: fungsi, lebar: 1280);
        await tester.enterText(find.byType(TextField), '12');
        await tester.pump(const Duration(seconds: 1));
        router.go('/ujian');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tinggalkan'));
        await tester.pumpAndSettle();
        router.go(alamatKerjakan);
        await _beberapaBingkai(tester);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty, reason: 'server belum memuatnya');
        if (diubah) await tester.enterText(find.byType(TextField), '7');
        fungsi.data = dataPengerjaan(isian: true, jawaban: {'isi': '12', 's2': 'b'});
        repo.tahan!.complete();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, diubah ? '7' : '12');
        expect(fungsi.mulai, hasLength(3));
        await tester.pumpWidget(const SizedBox());
        return fungsi;
      }

      await lanjutLaluSampai(diubah: false);
      await lanjutLaluSampai(diubah: true);
    });

    testWidgets('jawaban yang ditolak sesudah halamannya ditinggalkan dikabarkan', (tester) async {
      repo.tahan = Completer<void>();
      final router = await pasangTryout(tester, lokasi: alamatKerjakan, repo: repo);
      await tester.tap(find.text('Pilihan A'));
      await _beberapaBingkai(tester);
      router.go('/ujian');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tinggalkan'));
      await tester.pumpAndSettle();
      repo.tahan!.completeError(galatJaringan);
      await tester.pumpAndSettle();
      expect(find.text('Jawaban tryout yang terakhir tidak sempat terkirim karena koneksi terputus.'), findsOneWidget);
      expect(find.textContaining('simpan ulang'), findsNothing, reason: 'jawaban tryout tidak punya tombol simpan');
      expect(pertanyaan, [true, false]);
    });

    testWidgets('akunnya keluar selagi jawaban di jalan: akun berikutnya tidak ditanya soal jawaban itu', (tester) async {
      repo.tahan = Completer<void>();
      final router = await pasangTryout(tester, lokasi: alamatKerjakan, repo: repo);
      await tester.tap(find.text('Pilihan A'));
      await _beberapaBingkai(tester);
      lupakanTertunda();
      router.go('/ujian');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tinggalkan'));
      await tester.pumpAndSettle();
      expect(tulisanTertunda.value, 0);
      expect(pertanyaan, [true, false]);
      repo.tahan!.complete();
      await tester.pumpAndSettle();
      expect(tulisanTertunda.value, 0);
    });

    testWidgets('jawaban ditolak lalu halamannya ditinggalkan, atau subtesnya sudah berakhir: tidak ditanyakan lagi', (tester) async {
      repo.galatSimpan = 'permission-denied';
      var router = await pasangTryout(tester, lokasi: alamatKerjakan, repo: repo);
      await tester.tap(find.text('Pilihan A'));
      await tester.pumpAndSettle();
      router.go('/ujian');
      await tester.pumpAndSettle();
      expect(pertanyaan, [true]);
      await tester.tap(find.text('Tinggalkan'));
      await tester.pumpAndSettle();
      expect(pertanyaan, [true, false], reason: 'tidak ada lagi yang mengirim ulang');
      await tester.pumpWidget(const SizedBox());

      pertanyaan.clear();
      final fungsi = FungsiTryoutPalsu(dataPengerjaan());
      router = await pasangTryout(tester, lokasi: alamatKerjakan, repo: repo, fungsi: fungsi);
      await tester.tap(find.text('Pilihan A'));
      await tester.pumpAndSettle();
      expect(pertanyaan, [true]);
      repo.keadaan.add((batas: fungsi.data.batas, selesai: true));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, alamatDetail);
      expect(pertanyaan, [true, false], reason: 'server tidak menerimanya lagi');
    });
  });

  group('petunjuk saat koneksi putus', () {
    testWidgets('halaman tryout menyuruh tetap di halaman soal', (tester) async {
      await pasangTryout(tester, lokasi: alamatDetail, tinggi: 1600);
      expect(
        find.textContaining('Jika koneksi terputus, tetap di halaman soal sampai tersambung lagi supaya jawabanmu terkirim.'),
        findsOneWidget,
      );
    });

    testWidgets('spanduk menyebut banyaknya jawaban yang belum terkirim, dan soalnya tetap terlihat di ponsel kecil', (tester) async {
      for (final skala in [1.0, 2.0]) {
        final repo = RepoTryoutPalsu()..tahan = Completer<void>();
        await pasangTryout(tester, lokasi: alamatKerjakan, repo: repo, lebar: 360, tinggi: 640, skala: skala);
        await tester.ensureVisible(find.text('Pilihan A'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pilihan A'));
        await tester.pump(const Duration(seconds: 9));
        final spanduk = find.byKey(const ValueKey('koneksi-terputus'));
        expect(
          find.descendant(
            of: spanduk,
            matching: find.textContaining('1 jawaban belum terkirim. Tetap kerjakan dan cari sinyal: jawaban yang belum terkirim saat waktu habis tidak dinilai.'),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull, reason: 'skala $skala');
        expect(tester.getSize(find.byType(Scrollable).at(1)).height, greaterThan(140), reason: 'daerah soal, skala $skala');
        repo.tahan!.complete();
        await tester.pumpAndSettle();
        expect(spanduk, findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('riwayat browser', () {
    const daftar = '/ujian';
    late RiwayatPeramban riwayat;
    late StreamController<List<Sesi>> sesi;
    late FungsiTryoutPalsu fungsi;
    late RepoTryoutPalsu repo;

    final tigaSubtes = Ujian(
      id: 'u1',
      judul: 'Tryout Contoh',
      terbit: true,
      buka: DateTime.utc(2027, 1, 1),
      tutup: DateTime.utc(2027, 12, 31),
      subtes: const [
        Subtes(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU', durasiDetik: 1200),
        Subtes(id: 'ppu', nama: 'Pengetahuan Umum', singkatan: 'PPU', durasiDetik: 1200),
        Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200),
      ],
      jumlahSoal: const {'pu': 3, 'ppu': 3, 'pk': 3},
    );

    Sesi keadaan({List<String> selesai = const [], String? aktif}) =>
        Sesi(id: 'u1_x', uid: 'x', ujianId: 'u1', subtesSelesai: selesai, subtesAktif: aktif);

    Future<GoRouter> pasang(WidgetTester tester, {String lokasi = daftar, DataPengerjaan? data}) async {
      riwayat = RiwayatPeramban(tester);
      sesi = StreamController<List<Sesi>>()..add([keadaan()]);
      fungsi = FungsiTryoutPalsu(data ?? dataPengerjaan());
      repo = RepoTryoutPalsu();
      return pasangTryout(
        tester,
        lokasi: lokasi,
        fungsi: fungsi,
        repo: repo,
        daftar: Stream.value([tigaSubtes]),
        ujian: Stream.value(tigaSubtes),
        sesi: sesi.stream,
        lebar: 1280,
      );
    }

    Future<void> kembali(WidgetTester tester, GoRouter router) async {
      await riwayat.kembali(router);
      await tester.pumpAndSettle();
    }

    Future<void> bukaTryout(WidgetTester tester) async {
      await tester.tap(find.text('Tryout Contoh'));
      await tester.pumpAndSettle();
    }

    testWidgets('sesudah tiga subtes, satu di antaranya lewat Lanjutkan: paling banyak dua halaman tryout, lalu daftarnya', (tester) async {
      final router = await pasang(tester);
      await bukaTryout(tester);
      expect(riwayat.alamat, [daftar, alamatDetail]);
      for (final (subtes, sesudah) in [
        ('pu', keadaan(selesai: ['pu'], aktif: 'ppu')),
        ('ppu', keadaan(selesai: ['pu', 'ppu'])),
        ('pk', keadaan(selesai: ['pu', 'ppu', 'pk'])),
      ]) {
        if (subtes == 'ppu') {
          await tester.tap(find.widgetWithText(FilledButton, 'Lanjutkan'));
          await tester.pumpAndSettle();
        } else {
          await tekanMulai(tester);
        }
        expect(riwayat.alamat.last, '$alamatDetail/kerjakan/$subtes');
        await tekanKumpulkan(tester);
        await tester.pumpAndSettle();
        sesi.add([sesudah]);
        await tester.pumpAndSettle();
        expect(riwayat.alamat, [daftar, alamatDetail, alamatDetail], reason: 'sesudah $subtes');
      }
      final dimulai = fungsi.mulai.length;
      await kembali(tester, router);
      expect(router.state.uri.path, alamatDetail);
      await kembali(tester, router);
      expect(router.state.uri.path, daftar);
      expect(fungsi.mulai, hasLength(dimulai), reason: 'Kembali tidak menyentuh subtesnya');
    });

    testWidgets('dibuka langsung dari alamat pengerjaan: Kembali sesudah Mulai berikutnya tidak keluar dari portal', (tester) async {
      final router = await pasang(tester, lokasi: alamatKerjakan);
      expect(riwayat.alamat, [alamatKerjakan]);
      await tekanKumpulkan(tester);
      await tester.pumpAndSettle();
      sesi.add([
        keadaan(selesai: ['pu']),
      ]);
      await tester.pumpAndSettle();
      expect(riwayat.alamat, [alamatDetail]);
      await tekanMulai(tester);
      expect(riwayat.alamat, [alamatDetail, '$alamatDetail/kerjakan/ppu']);
      await tekanKumpulkan(tester);
      await tester.pumpAndSettle();
      expect(riwayat.alamat, [alamatDetail, alamatDetail]);
      await kembali(tester, router);
      expect(router.state.uri.path, alamatDetail);
    });

    testWidgets('waktu habis, batas pelanggaran, dan diulang panitia memberi riwayat yang sama', (tester) async {
      for (final (sebab, data, akhiri) in <(String, DataPengerjaan, void Function())>[
        ('waktu habis', dataPengerjaan(sisa: Duration.zero), () {}),
        ('pelanggaran', dataDiawasi(pelanggaran: 2), () => Pengawas.terakhir!.onPelanggaran('salin')),
        ('diulang', dataPengerjaan(), () => repo.keadaan.add(null)),
      ]) {
        final router = await pasang(tester, data: data);
        await bukaTryout(tester);
        await tekanMulai(tester);
        akhiri();
        await tester.pumpAndSettle();
        expect(riwayat.alamat, [daftar, alamatDetail, alamatDetail], reason: sebab);
        final dimulai = fungsi.mulai.length;
        await kembali(tester, router);
        expect(router.state.uri.path, alamatDetail, reason: sebab);
        expect(fungsi.mulai, hasLength(dimulai), reason: sebab);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('jalan pulang dari galat tidak menambah entri: panah, dan tombol Ke halaman tryout', (tester) async {
      await pasang(tester);
      fungsi.galat = const GalatBimbel(kode: 'internal', pesan: 'Gangguan.');
      await bukaTryout(tester);
      await tekanMulai(tester);
      expect(find.text('Coba lagi'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(riwayat.alamat, [daftar, alamatDetail, alamatDetail]);
      fungsi.galat = const GalatBimbel(kode: 'failed-precondition', pesan: 'Sudah ditutup.');
      await tekanMulai(tester);
      await tester.tap(find.text('Ke halaman tryout'));
      await tester.pumpAndSettle();
      expect(riwayat.alamat, [daftar, alamatDetail, alamatDetail]);
      await tester.pumpWidget(const SizedBox());

      riwayat = RiwayatPeramban(tester);
      final ditolak = FungsiTryoutPalsu(dataPengerjaan())..galat = const GalatBimbel(kode: 'failed-precondition', pesan: 'Belum dirilis.');
      final router = await pasangTryout(tester, lokasi: alamatDetail, fungsi: ditolak);
      unawaited(router.push('$alamatDetail/pembahasan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ke halaman tryout'));
      await tester.pumpAndSettle();
      expect(riwayat.alamat, [alamatDetail, alamatDetail]);
    });

    testWidgets('Tinggalkan lalu Kembali: pengerjaan yang masih berjalan dilanjutkan', (tester) async {
      final router = await pasang(tester);
      await bukaTryout(tester);
      await tekanMulai(tester);
      router.go(daftar);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tinggalkan'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, daftar);
      await kembali(tester, router);
      expect(router.state.uri.path, alamatKerjakan);
      expect([for (final m in fungsi.mulai) m.lanjutSaja], [false, true]);
      expect(find.text('Soal nomor 1'), findsOneWidget);
    });
  });

  group('papan ketik', () {
    const pilihan = ['A', 'B', 'C', 'D', 'E'];

    /// Teks di dalam kontrol yang sedang fokus, atau labelnya bila kontrolnya kolom isian.
    String fokus() {
      final konteks = FocusManager.instance.primaryFocus!.context!;
      if (konteks.findAncestorWidgetOfExactType<EditableText>() != null) return 'kolom isian';
      final teks = <String>[];
      void telusuri(Element e) {
        if (e.widget case Text(:final data?)) teks.add(data);
        e.visitChildren(telusuri);
      }

      (konteks as Element).visitChildren(telusuri);
      return teks.join(' ').trim();
    }

    Future<String> tab(WidgetTester tester) async {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      return fokus();
    }

    testWidgets('laptop: Tab melewati pilihan jawaban, lalu bilah bawah, lalu daftar soal', (tester) async {
      final soal = [for (var i = 1; i <= 20; i++) soalPg(i, pilihan: pilihan)];
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: FungsiTryoutPalsu(dataPengerjaan(soal: soal)), lebar: 1366, tinggi: 768);
      final urutan = [for (var i = 0; i < 8; i++) await tab(tester)];
      expect(urutan.sublist(0, 5), pilihan);
      expect(urutan.sublist(5), ['Ragu-ragu', 'Berikutnya', '1']);

      await tester.tap(find.text('Berikutnya'));
      await tester.pumpAndSettle();
      expect(find.text('Soal nomor 2'), findsOneWidget);
      expect(fokus(), 'Soal 2   dari 20');
      expect(await tab(tester), 'A');
    });

    testWidgets('soal isian: satu Tab dari judulnya sampai ke kolomnya, dan daftar soal juga memindahkan fokus ke judul', (tester) async {
      final soal = [soalPg(1), const SoalPeserta(id: 'isi', tipe: TipeSoal.isian, teks: 'Soal isian'), soalPg(3)];
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: FungsiTryoutPalsu(dataPengerjaan(soal: soal)), lebar: 1366, tinggi: 768);
      await tester.tap(find.text('Berikutnya'));
      await tester.pumpAndSettle();
      expect(await tab(tester), 'kolom isian');
      await tester.tap(find.text('3'));
      await tester.pumpAndSettle();
      expect(fokus(), 'Soal 3   dari 3');
    });

    for (final lebar in const [320.0, 360.0, 390.0, 640.0]) {
      for (final skala in const [1.0, 1.3, 1.6, 2.0]) {
        testWidgets('bilah bawah di layar ${lebar.toInt()}, skala $skala: tulisan di tombolnya utuh, juga di soal terakhir', (tester) async {
          await pasangTryout(
            tester,
            lokasi: alamatKerjakan,
            fungsi: FungsiTryoutPalsu(dataPengerjaan(soal: [soalPg(1), soalPg(2)])),
            lebar: lebar,
            tinggi: lebar == 640 ? 360 : 740,
            skala: skala,
          );
          void periksa(List<String> tombol) {
            expect(tester.takeException(), isNull);
            for (final t in tombol) {
              final p = tester.renderObject<RenderParagraph>(find.descendant(of: find.text(t), matching: find.byType(RichText)));
              expect(p.size.width, greaterThanOrEqualTo(p.getMaxIntrinsicWidth(double.infinity) - 0.5), reason: t);
              final kotak = tester.getRect(find.text(t));
              expect(kotak.left >= 0 && kotak.right <= lebar, isTrue, reason: '$t $kotak');
            }
          }

          periksa(const ['Ragu-ragu']);
          await tester.tap(find.byTooltip('Soal berikutnya'));
          await tester.pumpAndSettle();
          periksa(const ['Ragu-ragu', 'Kumpulkan']);
          await tester.tap(find.widgetWithText(FilledButton, 'Kumpulkan'));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsOneWidget);
        });
      }
    }

    testWidgets('ponsel: pilihan jawaban lalu bilah bawah; pindah ke soal isian tidak membuka papan ketik', (tester) async {
      final soal = [
        soalPg(1, pilihan: pilihan),
        const SoalPeserta(id: 'isi', tipe: TipeSoal.isian, teks: 'Soal isian'),
      ];
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: FungsiTryoutPalsu(dataPengerjaan(soal: soal)));
      final urutan = [for (var i = 0; i < 6; i++) await tab(tester)];
      expect(urutan.sublist(0, 5), pilihan);
      expect(urutan.last, 'Ragu-ragu');
      await tester.tap(find.byTooltip('Soal berikutnya'));
      await tester.pumpAndSettle();
      expect(find.text('Soal isian'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('pembaca layar membaca judul soal sebagai judul', (tester) async {
      final pegangan = tester.ensureSemantics();
      await pasangTryout(tester, lokasi: alamatKerjakan);
      expect(tester.getSemantics(find.text('Soal 1')), matchesSemantics(label: 'Soal 1\n  dari 3', isHeader: true, isFocusable: true, hasFocusAction: true));
      pegangan.dispose();
    });
  });

  testWidgets('isi soal yang mirip tanda format tampil apa adanya (A-226)', (tester) async {
    for (final lebar in [390.0, 1280.0]) {
      final data = dataPengerjaan(
        soal: const [
          SoalPeserta(id: 's1', tipe: TipeSoal.pg, teks: 'Hasil dari 2*3*4', stimulusId: 'b1', opsi: [Opsi('A', '> 5'), Opsi('B', '- 5')]),
        ],
        stimulus: const {'b1': StimulusPeserta('Bacaan', '+ 5')},
      );
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: FungsiTryoutPalsu(data), lebar: lebar);
      expect(teksDibangun(tester), containsAll(['Hasil dari 2*3*4', '> 5', '- 5', '+ 5']), reason: 'lebar $lebar');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('tautan di bacaan, soal, dan pilihan tidak membuka tab lain: itu tercatat sebagai pelanggaran (A-226)', (tester) async {
    final dibuka = <Uri>[];
    final asli = Konten.pembuka;
    Konten.pembuka = (u) async {
      dibuka.add(u);
      return true;
    };
    addTearDown(() => Konten.pembuka = asli);
    for (final lebar in [390.0, 1280.0]) {
      final fungsi = FungsiTryoutPalsu(
        dataPengerjaan(
          soal: const [
            SoalPeserta(
              id: 's1',
              tipe: TipeSoal.pg,
              teks: 'Lihat https://contoh.id/soal dulu',
              stimulusId: 'b1',
              opsi: [Opsi('A', '[artikel](https://contoh.id/pilihan)'), Opsi('B', 'Pilihan B')],
            ),
          ],
          stimulus: const {'b1': StimulusPeserta('Bacaan', 'Sumber: https://contoh.id/bacaan')},
        ),
      );
      final repo = RepoTryoutPalsu();
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: fungsi, repo: repo, lebar: lebar);
      for (final alamat in ['https://contoh.id/bacaan', 'https://contoh.id/soal', 'artikel']) {
        await tester.tapOnText(find.textRange.ofSubstring(alamat));
        await tester.pumpAndSettle();
        expect(dibuka, isEmpty, reason: '$alamat, lebar $lebar');
      }
      expect(repo.nilai, ['A'], reason: 'mengetuk tulisan pilihan memilihnya');
      await tester.pumpWidget(const SizedBox());
    }
  });

  group('gambar soal dimuat lebih dulu', () {
    const awalan = 'https://kertaskosong.id/gambar';
    late ui.Image gambar;
    setUpAll(() async => gambar = await createTestImage(width: 40, height: 20));

    FungsiTryoutPalsu bergambar() => FungsiTryoutPalsu(
      dataPengerjaan(
        soal: const [
          SoalPeserta(id: 's1', tipe: TipeSoal.isian, teks: 'Soal nomor 1'),
          SoalPeserta(
            id: 's2',
            tipe: TipeSoal.pg,
            teks: 'Lihat ![]($awalan/grafik.png)',
            stimulusId: 'b1',
            opsi: [Opsi('A', '![]($awalan/pilihan.png)'), Opsi('B', '![](https://contoh.com/luar.png)')],
          ),
          SoalPeserta(id: 's3', tipe: TipeSoal.isian, teks: 'Lihat lagi ![]($awalan/grafik.png)'),
        ],
        stimulus: const {'b1': StimulusPeserta('Bacaan', '![]($awalan/bacaan.png)')},
      ),
    );

    testWidgets('satu per satu menurut nomor soal, sekali per alamat, dan hanya dari sumber tepercaya', (tester) async {
      final unduhan = UnduhanGambarPalsu.pasang(gambar);
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: bergambar());
      expect(find.text('Soal nomor 1'), findsOneWidget, reason: 'soal bergambarnya belum dibuka');
      expect(unduhan.diminta, ['$awalan/bacaan.png', '$awalan/grafik.png', '$awalan/pilihan.png']);

      unduhan.putus = true;
      await tester.tap(find.byTooltip('Soal berikutnya'));
      await tester.pumpAndSettle();
      expect(find.text('Gambar belum termuat.'), findsNothing, reason: 'koneksi yang putus kemudian tidak menghilangkan gambarnya');
      expect(find.byType(RawImage), findsNWidgets(3));
    });

    testWidgets('berhenti saat halaman ditinggalkan', (tester) async {
      final unduhan = UnduhanGambarPalsu.pasang(gambar)..tahan = Completer<void>();
      await pasangTryout(tester, lokasi: alamatKerjakan, fungsi: bergambar());
      expect(unduhan.diminta, ['$awalan/bacaan.png']);
      await tester.pumpWidget(const SizedBox());
      unduhan.tahan!.complete();
      await tester.pumpAndSettle();
      expect(unduhan.diminta, ['$awalan/bacaan.png']);
    });
  });
}
