import 'dart:async';

import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/model.dart' show Pengguna;
import 'package:portal/data/providers.dart' show penggunaProvider;
import 'package:portal/halaman/bimbel/peserta/halaman_absen.dart';
import 'package:portal/halaman/bimbel/peserta/panel_absen.dart';
import 'package:portal/halaman/bimbel/peserta/provider_peserta.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_peserta.dart';

// Perbaikan halaman absen peserta: token QR tidak tinggal di alamat, ulang otomatis untuk aborted dan berhenti saat halaman
// ditinggalkan, jalan pulang ke beranda, detak per detik yang hanya membangun ulang bagian yang butuh waktu, dan aksi semantik.

const String _galatSibuk = 'Server sedang sibuk. Coba lagi.';

FakeRepoBimbel _repoDuaPertemuanTerbuka() => FakeRepoBimbel()
  ..isiKeanggotaan(uidPesertaContoh, konteksUji().keanggotaan)
  ..isiProgram(idProgramContoh, programContoh())
  ..isiPertemuan(idProgramContoh, [pertemuanHari('A', 'pu', 1, 0, absenDibuka: true), pertemuanHari('B', 'ppu', 1, 0, absenDibuka: true)]);

void main() {
  setUpAll(siapkanLokal);

  group('token QR tidak tinggal di alamat', () {
    testWidgets('alamat diganti menjadi tanpa k dan token tetap terkirim satu kali', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      final router = await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      expect(router.state.uri.toString(), lokasiAbsenKode);
      expect(router.state.uri.queryParameters.containsKey('k'), isFalse);
      final panggilan = fungsi.panggilanUntuk(Kontrak.callableAbsen);
      expect(panggilan, hasLength(1));
      expect(panggilan.single.data, {'programId': idProgramContoh, 'pertemuanId': 'A_pu_1', 'token': tokenUji});
      expect(find.text('Absen berhasil'), findsOneWidget);
      expect(find.textContaining(tokenUji), findsNothing);
    });

    testWidgets('entri riwayat peramban diganti, bukan ditambah (replace true)', (tester) async {
      final laporan = <Map<Object?, Object?>>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.navigation, (call) async {
        if (call.method == 'routeInformationUpdated') laporan.add(Map<Object?, Object?>.from(call.arguments as Map));
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.navigation, null));
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      final tanpaToken = laporan.where((l) => l['uri'].toString() == lokasiAbsenKode).toList();
      expect(tanpaToken, hasLength(1));
      expect(tanpaToken.single['replace'], isTrue, reason: 'Back tidak boleh kembali ke alamat yang memuat token');
    });

    testWidgets('Coba lagi memakai token di memori walau alamat sudah tanpa k', (tester) async {
      var n = 0;
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableAbsen, (data) {
          n++;
          if (n == 1) throw GalatBimbel(kode: 'failed-precondition', pesan: AlasanAbsen.absenTutup.pesan, alasan: AlasanAbsen.absenTutup);
          return jawabanAbsen();
        });
      final router = await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      expect(router.state.uri.queryParameters.containsKey('k'), isFalse);
      await ketuk(tester, find.text('Coba lagi'));
      expect(find.text('Absen berhasil'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen).map((p) => p.data['token']), [tokenUji, tokenUji]);
    });

    testWidgets('belum masuk: token belum dipindahkan dan tombol Masuk membawanya lewat ke', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      final router = await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi, uid: null);
      expect(router.state.uri.queryParameters['k'], tokenUji, reason: 'belum masuk: tidak ada yang dikirim, token menunggu login');
      await ketuk(tester, find.widgetWithText(FilledButton, 'Masuk'));
      expect(router.state.uri.path, '/masuk');
      expect(router.state.uri.queryParameters['ke'], contains('k=$tokenUji'));
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isEmpty);
    });

    testWidgets('token rusak tidak dipindahkan dan tidak dikirim', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      final router = await pasangAbsen(tester, lokasi: '/absen?p=$idProgramContoh&s=A_pu_1&k=pendek', fungsi: fungsi);
      expect(router.state.uri.queryParameters['k'], 'pendek');
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isEmpty);
      expect(find.textContaining('Pindai ulang kode di layar'), findsOneWidget);
    });

    testWidgets('titipan token sekali pakai: membuka alamat tanpa k lagi memberi formulir kode, bukan kiriman ulang', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      final router = await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1));
      router.go('/beranda');
      await tester.pumpAndSettle();
      router.go(lokasiAbsenKode);
      await tester.pumpAndSettle();
      expect(find.text('Absen dengan kode 6 digit'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1));
    });

    testWidgets('rute tanpa kunci alamat: halaman yang sama lanjut mengirim dengan token di memori', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      final repo = FakeRepoBimbel();
      addTearDown(repo.tutup);
      final router = routerPeserta(
        beranda: const Text('Beranda palsu'),
        lokasi: lokasiAbsenToken,
        // Tanpa ValueKey dari alamat: State halaman tidak dibangun ulang saat alamat berganti.
        absen: (uri) => HalamanAbsen(programId: uri.queryParameters['p'], pertemuanId: uri.queryParameters['s'], token: uri.queryParameters['k']),
      );
      await pasangRouter(tester, router, [
        ...overrideBimbel(repo: repo, fungsi: fungsi, uid: uidPesertaContoh, sekarang: sekarangUji),
        penggunaProvider.overrideWith((ref) => Stream<Pengguna?>.value(penggunaUji())),
        agenPenggunaProvider.overrideWithValue(''),
        jedaUlangAbsenProvider.overrideWithValue((n) => Duration.zero),
      ]);
      expect(router.state.uri.toString(), lokasiAbsenKode);
      final panggilan = fungsi.panggilanUntuk(Kontrak.callableAbsen);
      expect(panggilan, hasLength(1));
      expect(panggilan.single.data['token'], tokenUji);
      expect(find.text('Absen berhasil'), findsOneWidget);
    });
  });

  group('ulang otomatis jalur token', () {
    testWidgets('aborted diulang otomatis lalu berhasil tanpa interaksi', (tester) async {
      var n = 0;
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableAbsen, (data) {
          n++;
          if (n == 1) throw const GalatBimbel(kode: 'aborted', pesan: _galatSibuk);
          return jawabanAbsen();
        });
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(2));
      expect(find.text('Absen berhasil'), findsOneWidget);
    });

    testWidgets('aborted terus-menerus: menyerah setelah tiga kali ulang dengan pesan dan Coba lagi', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, const GalatBimbel(kode: 'aborted', pesan: _galatSibuk));
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(4));
      expect(find.text(_galatSibuk), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('aborted pada kode 6 digit tidak diulang otomatis (tebakan dihitung server)', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, const GalatBimbel(kode: 'aborted', pesan: _galatSibuk));
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi);
      await tester.enterText(find.byType(TextFormField), '123456');
      await ketuk(tester, find.widgetWithText(FilledButton, 'Kirim'));
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1));
      expect(find.text(_galatSibuk), findsOneWidget);
    });

    testWidgets('galat kontrak tidak pernah diulang', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableAbsen, GalatBimbel(kode: 'failed-precondition', pesan: AlasanAbsen.kodeTidakValid.pesan, alasan: AlasanAbsen.kodeTidakValid));
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1));
    });

    testWidgets('halaman ditinggalkan selama jeda ulang: kiriman berikutnya dibatalkan', (tester) async {
      var n = 0;
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableAbsen, (data) {
          n++;
          throw const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
        });
      // Jeda ulang sungguhan (1, 2, 3 detik): pasangAbsen memakai jeda nol, jadi router dipasang sendiri di sini.
      final repo = FakeRepoBimbel();
      addTearDown(repo.tutup);
      final router = routerPeserta(beranda: const Text('Beranda palsu'), lokasi: lokasiAbsenToken);
      await pasangRouter(
        tester,
        router,
        [
          ...overrideBimbel(repo: repo, fungsi: fungsi, uid: uidPesertaContoh, sekarang: sekarangUji),
          penggunaProvider.overrideWith((ref) => Stream<Pengguna?>.value(penggunaUji())),
          agenPenggunaProvider.overrideWithValue(''),
          jedaUlangAbsenProvider.overrideWithValue((ke) => Duration(seconds: ke)),
        ],
        tunggu: false,
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(n, 1, reason: 'percobaan pertama gagal, sedang menunggu jeda 1 detik');
      expect(find.textContaining('Mencoba lagi (1 dari 3)'), findsOneWidget);

      // Pindah halaman dan biarkan transisi selesai (halaman absen dibuang) sebelum jeda 1 detik habis.
      router.go('/beranda');
      await tester.pumpAndSettle();
      expect(find.text('Beranda palsu'), findsOneWidget);
      expect(find.byType(HalamanAbsen), findsNothing);
      expect(n, 1);
      await tester.pump(const Duration(seconds: 10));
      expect(n, 1, reason: 'halaman sudah ditinggalkan: tidak boleh mengirim token lagi');
    });
  });

  group('jalan pulang ke beranda', () {
    testWidgets('formulir kode: AppBar dan tombol di bawah Kirim membawa ke beranda', (tester) async {
      final router = await pasangAbsen(tester, lokasi: lokasiAbsenKode);
      expect(find.byTooltip('Ke beranda'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Ke beranda'), findsOneWidget);
      await ketuk(tester, find.widgetWithText(TextButton, 'Ke beranda'));
      expect(router.state.uri.path, '/beranda');
    });

    testWidgets('ikon beranda di AppBar membawa ke beranda', (tester) async {
      final router = await pasangAbsen(tester, lokasi: lokasiAbsenKode);
      await tester.tap(find.byTooltip('Ke beranda'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/beranda');
    });

    testWidgets('galat kode salah dari kiriman QR: tetap ada jalan ke beranda', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableAbsen, GalatBimbel(kode: 'failed-precondition', pesan: AlasanAbsen.kodeTidakValid.pesan, alasan: AlasanAbsen.kodeTidakValid));
      final router = await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      expect(find.textContaining('Pindai ulang kode di layar'), findsOneWidget);
      await tester.tap(find.byTooltip('Ke beranda'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/beranda');
    });

    testWidgets('formulir dengan galat kode: jalan ke beranda tidak hilang', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableAbsen, GalatBimbel(kode: 'failed-precondition', pesan: AlasanAbsen.kodeTidakValid.pesan, alasan: AlasanAbsen.kodeTidakValid));
      final router = await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi);
      await tester.enterText(find.byType(TextFormField), '654321');
      await ketuk(tester, find.widgetWithText(FilledButton, 'Kirim'));
      expect(find.text('Kode belum cocok'), findsOneWidget);
      await ketuk(tester, find.widgetWithText(TextButton, 'Ke beranda'));
      expect(router.state.uri.path, '/beranda');
    });

    testWidgets('dibuka dari dalam aplikasi (ada riwayat): AppBar memakai tombol kembali, bukan ikon beranda', (tester) async {
      final router = await pasangAbsen(tester, lokasi: '/beranda');
      unawaited(router.push<void>(lokasiAbsenKode));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/absen');
      expect(find.byTooltip('Ke beranda'), findsNothing);
      expect(find.byType(BackButton), findsOneWidget);
    });
  });

  group('detak per detik tidak membangun ulang seluruh halaman', () {
    testWidgets('daftar pertemuan menutup sesuai waktu tanpa membangun ulang halaman dan formulir', (tester) async {
      final jam = JamGeser(DateTime.utc(2027, 3, 2, 2, 30));
      addTearDown(jam.tutup);
      var bangunHalaman = 0;
      debugOnRebuildDirtyWidget = (element, _) {
        if (element.widget is HalamanAbsen) bangunHalaman++;
      };
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      await pasangAbsen(tester, lokasi: '/absen', repo: _repoDuaPertemuanTerbuka(), tambahan: jam.overrides);
      expect(find.text('Pilih pertemuan'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '123456');
      await tester.pump();

      final sebelum = bangunHalaman;
      for (var i = 0; i < 5; i++) {
        await jam.maju(tester, const Duration(seconds: 1));
      }
      expect(bangunHalaman, sebelum, reason: 'detak jam server tidak boleh membangun ulang seluruh halaman');
      expect(tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text, '123456');

      // Daftar tetap mengikuti waktu: begitu batas absen lewat, pertemuan hilang dari daftar.
      await jam.maju(tester, const Duration(hours: 3));
      expect(find.textContaining('Belum ada absensi yang dibuka'), findsOneWidget);
      expect(bangunHalaman, sebelum);
    });

    testWidgets('hitung mundur kunci berdetak tanpa membangun ulang seluruh halaman', (tester) async {
      final jam = JamGeser(sekarangUji);
      addTearDown(jam.tutup);
      var bangunHalaman = 0;
      debugOnRebuildDirtyWidget = (element, _) {
        if (element.widget is HalamanAbsen) bangunHalaman++;
      };
      addTearDown(() => debugOnRebuildDirtyWidget = null);
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableAbsen, GalatBimbel(kode: 'resource-exhausted', pesan: AlasanAbsen.terkunci.pesan, alasan: AlasanAbsen.terkunci, sisaDetik: 5));
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi, tambahan: jam.overrides);
      expect(find.textContaining('Coba lagi dalam 00:05'), findsOneWidget);

      final sebelum = bangunHalaman;
      await jam.maju(tester, const Duration(seconds: 2));
      expect(find.textContaining('Coba lagi dalam 00:03'), findsOneWidget);
      await jam.maju(tester, const Duration(seconds: 3));
      expect(find.textContaining('Kamu bisa mencoba lagi sekarang'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Coba lagi')).onPressed, isNotNull);
      expect(bangunHalaman, sebelum, reason: 'hanya panel kunci yang berdetak');
    });
  });

  group('aksi semantik', () {
    testWidgets('pilihan pertemuan punya aksi ketuk, jadi pembaca layar dan kontrol suara bisa memilih', (tester) async {
      final semantik = tester.ensureSemantics();
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      await pasangAbsen(tester, lokasi: '/absen', repo: _repoDuaPertemuanTerbuka(), fungsi: fungsi, sekarang: DateTime.utc(2027, 3, 2, 2, 30));
      final pilihan = find.byType(PilihanPertemuan);
      expect(pilihan, findsNWidgets(2));
      final data = tester.getSemantics(pilihan.last).getSemanticsData();
      expect(data.hasAction(SemanticsAction.tap), isTrue, reason: 'ExcludeSemantics membuang aksi ketuk InkWell; pembungkus harus memasangnya');
      expect(data.label, contains('Pengetahuan dan Pemahaman Umum'));

      // Memilih lewat aksi semantik, bukan sentuhan pointer.
      expect(find.byIcon(Icons.radio_button_checked), findsNothing);
      tester.semantics.tap(find.semantics.byLabel(RegExp('Pengetahuan dan Pemahaman Umum')));
      await tester.pump();
      expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '123456');
      await ketuk(tester, find.widgetWithText(FilledButton, 'Kirim'));
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen).single.data['pertemuanId'], 'B_ppu_1');
      semantik.dispose();
    });

    testWidgets('pilihan dinonaktifkan saat mengirim tidak punya aksi ketuk', (tester) async {
      final semantik = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                PilihanPertemuan(judul: 'PU', keterangan: 'Kelasmu', terpilih: false, onPilih: () {}),
                const PilihanPertemuan(judul: 'PPU', keterangan: 'Lintas kelas', terpilih: false, onPilih: null),
              ],
            ),
          ),
        ),
      );
      expect(tester.getSemantics(find.byType(PilihanPertemuan).first).getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      expect(tester.getSemantics(find.byType(PilihanPertemuan).last).getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
      semantik.dispose();
    });
  });
}
