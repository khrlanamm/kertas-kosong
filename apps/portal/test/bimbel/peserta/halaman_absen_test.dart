import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart' show PeranProgram, ProgramBimbel;
import 'package:portal/data/model.dart' show Pengguna, Peran, StatusPendaftar;
import 'package:portal/halaman/bimbel/peserta/halaman_absen.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/tema.dart';
import 'package:portal/widget/bimbel/bersama/provider_bersama.dart' show pilihanProgramAdminProvider;
import 'package:portal/widget/spanduk.dart';

import '../bantu/bantu_seminar.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_peserta.dart';

GalatBimbel _galat(AlasanAbsen alasan, {String kode = 'failed-precondition', int? sisaDetik}) =>
    GalatBimbel(kode: kode, pesan: alasan.pesan, alasan: alasan, sisaDetik: sisaDetik);

Finder _kirim() => find.widgetWithText(FilledButton, 'Kirim');

/// Keanggotaan akun uji yang belum bisa absen di program contoh: petugas, atau pendaftar yang masih menunggu.
Keanggotaan _anggota({PeranProgram peran = PeranProgram.peserta, StatusPendaftar status = StatusPendaftar.diterima, String programId = idProgramContoh}) =>
    Keanggotaan(uid: uidPesertaContoh, programId: programId, peran: peran, status: status, nama: 'Rani Contoh');

/// Program contoh dengan satu pertemuan yang absennya dibuka, dan [anggota] sebagai keanggotaan akun uji.
FakeRepoBimbel _repoAnggota(Keanggotaan? anggota) => FakeRepoBimbel()
  ..isiKeanggotaan(uidPesertaContoh, anggota)
  ..isiProgram(idProgramContoh, programContoh())
  ..isiPertemuan(idProgramContoh, [pertemuanHari('A', 'pu', 1, 0, absenDibuka: true)]);

/// Kalimat untuk pendaftar bimbel yang belum diputuskan (A-200).
const String _belumDiputuskan =
    'Panitia belum memutuskan pendaftaranmu di program ini, jadi absenmu belum bisa dicatat. Hubungi panitia atau beri tahu fasilitator kelasmu.';

void main() {
  setUpAll(siapkanLokal);

  group('absen otomatis lewat QR', () {
    testWidgets('berhasil: mengirim satu kali dengan token dan menampilkan hasil', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen(poin: 12, lintas: false, totalPoin: 52, peringkat: 4));
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      final panggilan = fungsi.panggilanUntuk(Kontrak.callableAbsen);
      expect(panggilan, hasLength(1));
      expect(panggilan.single.data, {'programId': idProgramContoh, 'pertemuanId': 'A_pu_1', 'token': tokenUji});
      expect(find.text('Absen berhasil'), findsOneWidget);
      expect(find.text('+12'), findsOneWidget);
      expect(find.text('52'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.textContaining('2 Mar 2027, 08.05 WIB'), findsOneWidget);
      expect(find.text('Lintas kelas'), findsNothing);
      expect(find.text('Ke beranda'), findsOneWidget);
      // Token tidak pernah tampil.
      expect(find.textContaining(tokenUji), findsNothing);
    });

    testWidgets('total di bawah nol tampil 0 dengan keterangannya, supaya cocok dengan poin yang baru masuk (A-216)', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen(totalPoin: -5));
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      expect(find.text('+10'), findsOneWidget);
      expect(find.text('Jumlah catatan -5. Poin tampil 0 sampai jumlahnya di atas 0.'), findsOneWidget);
      expect(find.text('-5'), findsNothing);
      fungsi.atur(Kontrak.callableAbsen, jawabanAbsen(totalPoin: 0));
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      expect(find.textContaining('Jumlah catatan'), findsNothing);
    });

    testWidgets('berhasil lintas kelas diberi keterangan', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen(lintas: true));
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      expect(find.text('Lintas kelas'), findsOneWidget);
      expect(find.textContaining('Kamu absen di kelas lain'), findsOneWidget);
    });

    testWidgets('sudahAbsen dianggap sukses', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen(status: 'sudahAbsen', poin: 10));
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      expect(find.text('Kamu sudah absen'), findsOneWidget);
      expect(find.textContaining('sudah tercatat sebelumnya'), findsOneWidget);
      expect(find.text('Ke beranda'), findsOneWidget);
    });

    testWidgets('tombol Ke beranda membawa ke beranda', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      final router = await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      await ketuk(tester, find.text('Ke beranda'));
      expect(router.state.uri.path, '/beranda');
    });

    testWidgets('Lihat peringkat membuka peringkat program yang barusan diabsen, juga bagi admin di program uji (A-200)', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      final router = await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      final wadah = ProviderScope.containerOf(tester.element(find.byType(HalamanAbsen)));
      expect(wadah.read(pilihanProgramAdminProvider), isNull);
      await ketuk(tester, find.text('Lihat peringkat'));
      expect(router.state.uri.path, '/peringkat');
      expect(wadah.read(pilihanProgramAdminProvider), idProgramContoh);
    });

    testWidgets('memuat selama mengirim, lalu hasil', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableAbsen);
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi, tunggu: false);
      expect(find.text('Mengirim absenmu'), findsOneWidget);
      tahan.complete(jawabanAbsen());
      await tester.pumpAndSettle();
      expect(find.text('Absen berhasil'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1));
    });

    testWidgets('tidak mengirim lagi saat halaman dibangun ulang (satu kali saja)', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      final repo = FakeRepoBimbel()..isiProgram(idProgramContoh, programContoh());
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi, repo: repo);
      await tester.pump(const Duration(seconds: 5));
      // Ponsel diputar, lalu data program di server berubah.
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      repo.isiProgram(idProgramContoh, programTimpaUji({'judul': 'Judul baru'}));
      await tester.pumpAndSettle();
      expect(find.text('Absen berhasil'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1));
    });

    testWidgets('belum masuk: tidak mengirim, menawarkan masuk', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      final router = await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi, uid: null);
      expect(find.text('Masuk dulu untuk absen'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isEmpty);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Masuk'));
      expect(router.state.uri.path, '/masuk');
      expect(router.state.uri.queryParameters['ke'], contains('/absen?'));
    });

    for (final alasan in AlasanAbsen.values) {
      testWidgets('galat ${alasan.nilai}: pesan dan tindakan yang sesuai', (tester) async {
        final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(alasan, sisaDetik: alasan == AlasanAbsen.terkunci ? 270 : null));
        final router = await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
        expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1), reason: 'galat kontrak tidak boleh diulang');
        expect(find.text('Absen berhasil'), findsNothing);
        expect(find.textContaining(tokenUji), findsNothing);
        switch (alasan) {
          case AlasanAbsen.absenTutup:
            expect(find.textContaining('Absen belum dibuka atau sudah ditutup'), findsOneWidget);
            expect(find.text('Coba lagi'), findsOneWidget);
          case AlasanAbsen.kodeTidakValid:
            expect(find.textContaining('Pindai ulang kode di layar'), findsOneWidget);
            expect(find.text('Masukkan kode 6 digit'), findsOneWidget);
            await ketuk(tester, find.text('Masukkan kode 6 digit'));
            expect(find.text('Absen dengan kode 6 digit'), findsOneWidget);
          case AlasanAbsen.bukanAnggota:
          case AlasanAbsen.bukanPeserta:
            expect(find.textContaining('Hanya peserta program ini yang bisa absen'), findsOneWidget);
            expect(find.text('Ke beranda'), findsOneWidget);
            await ketuk(tester, find.text('Lihat program'));
            expect(router.state.uri.path, '/daftar');
          case AlasanAbsen.belumDapatKelas:
            expect(find.textContaining('Kelasmu belum ditentukan panitia'), findsOneWidget);
            expect(find.text('Ke beranda'), findsOneWidget);
          case AlasanAbsen.terkunci:
            expect(find.textContaining('Coba lagi dalam 04:30'), findsOneWidget);
            // Dikunci: tombol Coba lagi nonaktif selama hitung mundur.
            expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Coba lagi')).onPressed, isNull);
          case AlasanAbsen.terlaluBanyak:
            expect(find.textContaining('Minta fasilitator membuka ulang absen'), findsOneWidget);
            expect(find.text('Coba lagi'), findsNothing);
            expect(find.text('Ke beranda'), findsOneWidget);
          case AlasanAbsen.programTidakAktif:
            expect(find.textContaining('Program ini sudah tidak aktif'), findsOneWidget);
            expect(find.text('Ke beranda'), findsOneWidget);
          case AlasanAbsen.abstrakDiterima:
            // A-108: abstrak sudah diterima, jadi tidak ada yang bisa dicoba lagi; hanya jalan pulang ke beranda.
            expect(find.text('Abstrakmu sudah diterima'), findsOneWidget);
            expect(find.textContaining('Abstrakmu untuk pertemuan ini sudah diterima, jadi kamu tidak perlu absen.'), findsOneWidget);
            // Bukan kesalahan: keterangan biasa, tanpa tanda seru merah (A-199).
            expect(find.byIcon(Icons.info_outline), findsOneWidget);
            expect(find.byIcon(Icons.priority_high_rounded), findsNothing);
            expect(find.text('Coba lagi'), findsNothing);
            expect(find.text('Masukkan kode 6 digit'), findsNothing);
            expect(find.text('Lihat program'), findsNothing);
            expect(find.text('Ke beranda'), findsOneWidget);
          case AlasanAbsen.belumDaftar:
            // Bukan seminar (alamat dengan s): tanpa tombol daftar di tempat.
            expect(find.text('Kamu belum terdaftar di seminar ini'), findsOneWidget);
            expect(find.textContaining('Minta bantuan panitia di lokasi.'), findsOneWidget);
            expect(find.text('Daftar di tempat'), findsNothing);
            expect(find.text('Coba lagi'), findsNothing);
            expect(find.text('Ke beranda'), findsOneWidget);
          case AlasanAbsen.belumDiterima:
            // Kelas bimbel tidak punya panitia di lokasi: kalimatnya menyebut fasilitator (A-200).
            expect(find.text('Pendaftaranmu belum diterima'), findsOneWidget);
            expect(find.text(_belumDiputuskan), findsOneWidget);
            expect(find.text('Coba lagi'), findsNothing);
            expect(find.text('Lihat program'), findsNothing);
            expect(find.text('Ke beranda'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('pendaftar yang masih menunggu: dijelaskan bahwa pendaftarannya belum diputuskan (A-200)', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.bukanAnggota));
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi, repo: _repoAnggota(_anggota(status: StatusPendaftar.menunggu)));
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1), reason: 'QR tetap dikirim: server yang memutuskan');
      expect(find.text('Pendaftaranmu belum diterima'), findsOneWidget);
      expect(find.text(_belumDiputuskan), findsOneWidget);
      expect(find.text('Absen hanya untuk peserta'), findsNothing);
      expect(find.text('Lihat program'), findsNothing);
      expect(find.text('Ke beranda'), findsOneWidget);
    });

    testWidgets('keanggotaan yang tiba sesudah jawaban server tetap dipakai menjelaskan penolakannya (A-200)', (tester) async {
      final repo = FakeRepoBimbel()..isiProgram(idProgramContoh, programContoh());
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.bukanAnggota));
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi, repo: repo, tunggu: false);
      await tester.pump(const Duration(milliseconds: 200));
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1));
      repo.isiKeanggotaan(uidPesertaContoh, _anggota(status: StatusPendaftar.menunggu));
      await tester.pumpAndSettle();
      expect(find.text('Pendaftaranmu belum diterima'), findsOneWidget);
      expect(find.text('Absen hanya untuk peserta'), findsNothing);
    });

    testWidgets('menunggu di program lain, atau tanpa keanggotaan: tetap "Absen hanya untuk peserta"', (tester) async {
      for (final anggota in [_anggota(status: StatusPendaftar.menunggu, programId: 'program-lain'), null]) {
        final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.bukanAnggota));
        await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi, repo: _repoAnggota(anggota));
        expect(find.text('Absen hanya untuk peserta'), findsOneWidget, reason: '$anggota');
        expect(find.text('Lihat program'), findsOneWidget);
        expect(find.text('Pendaftaranmu belum diterima'), findsNothing);
      }
    });

    testWidgets('absenTutup: Coba lagi mengirim ulang dan bisa berhasil', (tester) async {
      var n = 0;
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableAbsen, (data) {
          n++;
          if (n == 1) throw _galat(AlasanAbsen.absenTutup);
          return jawabanAbsen();
        });
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      expect(find.text('Coba lagi'), findsOneWidget);
      await ketuk(tester, find.text('Coba lagi'));
      expect(find.text('Absen berhasil'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(2));
    });

    testWidgets('galat jaringan diulang 3 kali lalu menyerah dengan pesan dan Coba lagi', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      // Percobaan pertama ditambah tiga percobaan ulang.
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(4));
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(find.text('Absen belum berhasil'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('deadline-exceeded juga diulang; berhasil pada percobaan ketiga', (tester) async {
      var n = 0;
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableAbsen, (data) {
          n++;
          if (n < 3) throw const GalatBimbel(kode: 'deadline-exceeded', pesan: GalatBimbel.pesanTakTerjangkau);
          return jawabanAbsen(status: 'sudahAbsen');
        });
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(3));
      expect(find.text('Kamu sudah absen'), findsOneWidget);
    });

    testWidgets('keadaan mencoba lagi tampil dengan hitungannya', (tester) async {
      var n = 0;
      final selesai = Completer<void>();
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableAbsen, (data) async {
          n++;
          if (n == 1) throw const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
          await selesai.future;
          return jawabanAbsen();
        });
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi, tunggu: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('Mencoba lagi (1 dari 3)'), findsOneWidget);
      selesai.complete();
      await tester.pumpAndSettle();
      expect(find.text('Absen berhasil'), findsOneWidget);
    });

    testWidgets('galat jaringan: Coba lagi tidak menggandakan kiriman saat masih berjalan', (tester) async {
      var n = 0;
      final tahan = Completer<Map<String, Object?>>();
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableAbsen, (data) {
          n++;
          if (n <= 4) throw const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
          return tahan.future;
        });
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi);
      expect(n, 4);
      await tester.ensureVisible(find.text('Coba lagi'));
      await tester.tap(find.text('Coba lagi'));
      await tester.pump();
      // Kiriman kelima sedang berjalan: tombol hilang (keadaan memuat), tidak ada kiriman keenam.
      expect(find.text('Coba lagi'), findsNothing);
      expect(n, 5);
      tahan.complete(jawabanAbsen());
      await tester.pumpAndSettle();
      expect(find.text('Absen berhasil'), findsOneWidget);
      expect(n, 5);
    });

    testWidgets('token rusak: tidak mengirim dan meminta pindai ulang', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      await pasangAbsen(tester, lokasi: '/absen?p=$idProgramContoh&s=A_pu_1&k=pendek', fungsi: fungsi);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isEmpty);
      expect(find.textContaining('Pindai ulang kode di layar'), findsOneWidget);
      expect(find.text('Masukkan kode 6 digit'), findsOneWidget);
      expect(find.textContaining('pendek'), findsNothing);
    });

    testWidgets('terkunci: hitung mundur berdetak lalu Coba lagi aktif', (tester) async {
      final jam = JamGeser(sekarangUji);
      addTearDown(jam.tutup);
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.terkunci, sisaDetik: 3));
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi, tambahan: jam.overrides);
      expect(find.textContaining('Coba lagi dalam 00:03'), findsOneWidget);
      await jam.maju(tester, const Duration(seconds: 2));
      expect(find.textContaining('Coba lagi dalam 00:01'), findsOneWidget);
      await jam.maju(tester, const Duration(seconds: 1));
      expect(find.textContaining('Kamu bisa mencoba lagi sekarang'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Coba lagi')).onPressed, isNotNull);
    });
  });

  group('formulir kode 6 digit', () {
    testWidgets('tanpa k: formulir dengan pertemuan dari parameter s', (tester) async {
      final fungsi = FakeFungsiBimbel();
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi);
      expect(find.text('Absen dengan kode 6 digit'), findsOneWidget);
      expect(find.text('Penalaran Umum, Fase 1, Kelas A'), findsNothing); // program belum dimuat: nama mapel dari id
      expect(find.text('PU, Fase 1, Kelas A'), findsOneWidget);
      expect(find.byType(TextFormField), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isEmpty);
    });

    testWidgets('nama mapel lengkap bila program terbaca', (tester) async {
      final repo = FakeRepoBimbel()..isiProgram(idProgramContoh, programContoh());
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, repo: repo);
      expect(find.text('Penalaran Umum, Fase 1, Kelas A'), findsOneWidget);
    });

    testWidgets('program yang tidak ada atau sudah dihapus: tidak ditemukan, dengan atau tanpa kode QR (A8-u02)', (tester) async {
      const ditolakRules = GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
      for (final (lokasi, dikirim) in [(lokasiAbsenKode, 0), (lokasiAbsenToken, 1)]) {
        final repo = FakeRepoBimbel()
          ..gagal(KunciRepo.program(idProgramContoh), ditolakRules)
          ..isiKeanggotaan(uidPesertaContoh, _anggota(programId: 'program-lain'));
        // Kode QR dikirim tanpa menunggu dokumen programnya, dan server menjawabnya seperti program yang sudah berakhir.
        final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.programTidakAktif));
        final router = await pasangAbsen(tester, lokasi: lokasi, repo: repo, fungsi: fungsi);
        expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(dikirim), reason: lokasi);
        expect(find.text('Program tidak ditemukan'), findsOneWidget, reason: lokasi);
        expect(find.text('Tautan absen ini mungkin salah atau programnya sudah dihapus.'), findsOneWidget);
        expect(find.byType(TextFormField), findsNothing);
        expect(find.text('Lihat program'), findsNothing);
        await ketuk(tester, find.text('Ke beranda'));
        expect(router.state.uri.path, '/beranda');
      }
    });

    testWidgets('data program yang gagal dimuat karena koneksi tidak menghilangkan kolom kode (A8-u02)', (tester) async {
      final repo = FakeRepoBimbel()..gagal(KunciRepo.program(idProgramContoh), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, repo: repo);
      expect(find.text('Program tidak ditemukan'), findsNothing);
      expect(find.byType(TextFormField), findsOneWidget);
    });

    testWidgets('pertemuan yang sudah diabsen: keterangan dan jalan pulang, tanpa kolom kode (A-199)', (tester) async {
      final repo = FakeRepoBimbel()
        ..isiProgram(idProgramContoh, programContoh())
        ..isiAbsenSaya(idProgramContoh, uidPesertaContoh, [absenUji('pu', 1, 'A', waktu: DateTime.utc(2027, 3, 2, 1, 5))]);
      final fungsi = FakeFungsiBimbel();
      final router = await pasangAbsen(tester, lokasi: lokasiAbsenKode, repo: repo, fungsi: fungsi);
      expect(find.text('Penalaran Umum, Fase 1, Kelas A'), findsOneWidget);
      expect(find.text('Kamu sudah absen di pertemuan ini, 2 Mar 2027, 08.05 WIB.'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      expect(_kirim(), findsNothing);
      await ketuk(tester, find.text('Ke beranda'));
      expect(router.state.uri.path, '/beranda');
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isEmpty);
    });

    testWidgets('catatan absen yang tiba sebelum jawaban server tidak mengganti formulir yang sedang mengirim (A-199)', (tester) async {
      final repo = FakeRepoBimbel()..isiAbsenSaya(idProgramContoh, uidPesertaContoh, const []);
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableAbsen);
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, repo: repo, fungsi: fungsi);
      await tester.enterText(find.byType(TextFormField), '123456');
      await tester.tap(_kirim());
      await tester.pump();
      repo.isiAbsenSaya(idProgramContoh, uidPesertaContoh, [absenUji('pu', 1, 'A')]);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.textContaining('Kamu sudah absen'), findsNothing);
      tahan.complete(jawabanAbsen());
      await tester.pumpAndSettle();
      expect(find.text('Absen berhasil'), findsOneWidget);
    });

    testWidgets('absen di pertemuan lain, atau absen sendiri yang gagal dimuat, tidak menghilangkan kolom kode (A-199)', (tester) async {
      for (final gagal in [false, true]) {
        final repo = FakeRepoBimbel()..isiAbsenSaya(idProgramContoh, uidPesertaContoh, [absenUji('ppu', 1, 'A')]);
        if (gagal) repo.gagal(KunciRepo.absenSaya(idProgramContoh, uidPesertaContoh), const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
        await pasangAbsen(tester, lokasi: lokasiAbsenKode, repo: repo);
        expect(find.byType(TextFormField), findsOneWidget, reason: 'gagal $gagal');
        expect(find.textContaining('sudah absen'), findsNothing);
      }
    });

    testWidgets('kode kosong dan salah bentuk ditolak di klien tanpa memanggil server', (tester) async {
      final fungsi = FakeFungsiBimbel();
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi);
      // Kolomnya terlihat kosong: contohnya di bawah kolom, bukan di dalamnya dengan huruf yang sama seperti isian (A-200).
      expect(find.text('123 456'), findsNothing);
      expect(find.text('Contoh: 123 456'), findsOneWidget);
      await ketuk(tester, _kirim());
      expect(find.text('Kode belum diisi.'), findsOneWidget);
      expect(find.text('Kode harus 6 digit.'), findsNothing);
      await tester.enterText(find.byType(TextFormField), '12345');
      await ketuk(tester, _kirim());
      expect(find.text('Kode harus 6 digit.'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isEmpty);
    });

    testWidgets('spasi dan strip dibuang, kode terkirim 6 digit, hasil berhasil', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi);
      await tester.enterText(find.byType(TextFormField), '123 456');
      await ketuk(tester, _kirim());
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen).single.data, {'programId': idProgramContoh, 'pertemuanId': 'A_pu_1', 'kode': '123456'});
      expect(find.text('Absen berhasil'), findsOneWidget);
    });

    testWidgets('strip dibuang juga', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi);
      await tester.enterText(find.byType(TextFormField), '123-456');
      await ketuk(tester, _kirim());
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen).single.data['kode'], '123456');
    });

    testWidgets('huruf tidak bisa diketik', (tester) async {
      await pasangAbsen(tester, lokasi: lokasiAbsenKode);
      await tester.enterText(find.byType(TextFormField), '12ab34');
      await tester.pump();
      expect(tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text, '1234');
    });

    testWidgets('percobaan salah tidak menghapus isian dan tidak diulang otomatis', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.kodeTidakValid));
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi);
      await tester.enterText(find.byType(TextFormField), '654321');
      await ketuk(tester, _kirim());
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1));
      expect(find.textContaining('Kode tidak valid atau sudah kedaluwarsa.'), findsOneWidget);
      expect(tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text, '654321');
      // Dalam formulir tidak ada tombol Masukkan kode lagi dan Kirim tetap aktif.
      expect(find.text('Masukkan kode 6 digit'), findsNothing);
      expect(tester.widget<FilledButton>(_kirim()).onPressed, isNotNull);
    });

    testWidgets('galat jaringan pada kode tidak diulang otomatis (tebakan dihitung server)', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi);
      await tester.enterText(find.byType(TextFormField), '123456');
      await ketuk(tester, _kirim());
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1));
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
    });

    testWidgets('dua klik cepat tidak menggandakan kiriman', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableAbsen);
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi);
      await tester.enterText(find.byType(TextFormField), '123456');
      await tester.ensureVisible(_kirim());
      await tester.pump();
      await tester.tap(_kirim());
      await tester.pump();
      // Tombol dinonaktifkan selama proses; ketukan kedua tidak berdampak.
      expect(tester.widget<FilledButton>(_kirim()).onPressed, isNull);
      await tester.tap(_kirim(), warnIfMissed: false);
      await tester.pump();
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1));
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      tahan.complete(jawabanAbsen());
      await tester.pumpAndSettle();
      expect(find.text('Absen berhasil'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1));
    });

    testWidgets('kirim lewat tombol selesai di papan ketik', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi);
      await tester.enterText(find.byType(TextFormField), '000123');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen).single.data['kode'], '000123');
    });

    testWidgets('terkunci pada formulir: hitung mundur tampil, Kirim tetap aktif, dan kode baru diterima tanpa memuat ulang (A-200)', (tester) async {
      var n = 0;
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableAbsen, (data) {
          n++;
          if (n == 1) throw _galat(AlasanAbsen.terkunci, sisaDetik: 120);
          return jawabanAbsen();
        });
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi);
      await tester.enterText(find.byType(TextFormField), '123456');
      await ketuk(tester, _kirim());
      const pesan = 'Terlalu banyak percobaan. Coba lagi dalam 02:00. Kalau fasilitator sudah memutar ulang kodenya, ketik kode yang baru lalu tekan Kirim.';
      expect(find.text(pesan), findsOneWidget);
      expect(tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text, '123456');
      // Fasilitator memutar ulang kode: kuncinya sudah nol di server, dan hanya server yang tahu.
      await tester.enterText(find.byType(TextFormField), '654321');
      await tester.pump();
      expect(find.text(pesan), findsOneWidget, reason: 'keterangannya tetap selama mengetik');
      await ketuk(tester, _kirim());
      expect([for (final p in fungsi.panggilanUntuk(Kontrak.callableAbsen)) p.data['kode']], ['123456', '654321']);
      expect(find.text('Absen berhasil'), findsOneWidget);
    });

    testWidgets('terkunci pada formulir: pembaca layar mendengar sisa waktunya per menit, bukan tiap detik', (tester) async {
      final semantik = tester.ensureSemantics();
      final jam = JamGeser(sekarangUji);
      addTearDown(jam.tutup);
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.terkunci, sisaDetik: 120));
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi, tambahan: jam.overrides);
      await tester.enterText(find.byType(TextFormField), '123456');
      await ketuk(tester, _kirim());
      String bacaan() => tester.getSemantics(find.textContaining('Coba lagi dalam')).label;
      final awal = bacaan();
      expect(tester.getSemantics(find.textContaining('Coba lagi dalam')), isSemantics(isLiveRegion: true));
      expect(awal, contains('Coba lagi dalam 2 menit. Kalau fasilitator sudah memutar ulang kodenya'));
      for (final detik in ['01:59', '01:58']) {
        await jam.maju(tester, const Duration(seconds: 1));
        expect(find.textContaining('Coba lagi dalam $detik'), findsOneWidget, reason: 'di layar tetap berjalan tiap detik');
        expect(bacaan(), awal);
      }
      await jam.maju(tester, const Duration(seconds: 58));
      expect(bacaan(), contains('Coba lagi dalam 1 menit.'));
      semantik.dispose();
    });

    testWidgets('masih terkunci saat dikirim lagi: hitungannya mengikuti jawaban server yang terakhir (A-200)', (tester) async {
      final jam = JamGeser(sekarangUji);
      addTearDown(jam.tutup);
      final sisa = [120, 45];
      final fungsi = FakeFungsiBimbel()..aturDengan(Kontrak.callableAbsen, (data) => throw _galat(AlasanAbsen.terkunci, sisaDetik: sisa.removeAt(0)));
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi, tambahan: jam.overrides);
      await tester.enterText(find.byType(TextFormField), '123456');
      await ketuk(tester, _kirim());
      expect(find.textContaining('Coba lagi dalam 02:00'), findsOneWidget);
      await jam.maju(tester, const Duration(seconds: 10));
      expect(find.textContaining('Coba lagi dalam 01:50'), findsOneWidget);
      await ketuk(tester, _kirim());
      expect(find.textContaining('Coba lagi dalam 00:45'), findsOneWidget);
      await jam.maju(tester, const Duration(seconds: 45));
      expect(find.text('Waktu tunggu selesai. Kamu bisa mencoba lagi sekarang.'), findsOneWidget);
    });

    testWidgets('abstrakDiterima pada formulir: pesan tampil, tanpa Coba lagi, dan isian tidak dihapus', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.abstrakDiterima));
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi);
      await tester.enterText(find.byType(TextFormField), '123456');
      await ketuk(tester, _kirim());
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1), reason: 'galat kontrak tidak boleh diulang');
      expect(find.text('Abstrakmu sudah diterima'), findsOneWidget);
      expect(find.textContaining('kamu tidak perlu absen'), findsOneWidget);
      expect(find.text('Coba lagi'), findsNothing);
      expect(tester.widget<Spanduk>(find.byType(Spanduk)).nada, Nada.info, reason: 'bukan kesalahan (A-199)');
      expect(tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text, '123456');
    });

    testWidgets('terlaluBanyak pada formulir: pesan fasilitator buka ulang', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.terlaluBanyak));
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi);
      await tester.enterText(find.byType(TextFormField), '123456');
      await ketuk(tester, _kirim());
      expect(find.textContaining('Minta fasilitator membuka ulang absen'), findsOneWidget);
    });

    testWidgets('tanpa p dan s: pilih dari pertemuan yang absennya terbuka (program dari keanggotaan)', (tester) async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidPesertaContoh, konteksUji().keanggotaan)
        ..isiProgram(idProgramContoh, programContoh())
        ..isiPertemuan(idProgramContoh, [
          pertemuanHari('A', 'pu', 1, 0, absenDibuka: true),
          pertemuanHari('B', 'ppu', 1, 0, absenDibuka: true),
          pertemuanHari('A', 'pbm', 1, 1),
        ]);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen(lintas: true));
      await pasangAbsen(tester, lokasi: '/absen', fungsi: fungsi, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 2, 30));
      expect(find.text('Pilih pertemuan'), findsOneWidget);
      expect(find.text('Penalaran Umum, Fase 1, Kelas A'), findsOneWidget);
      expect(find.text('Pengetahuan dan Pemahaman Umum, Fase 1, Kelas B'), findsOneWidget);
      expect(find.textContaining('Pemahaman Bacaan'), findsNothing);
      expect(find.textContaining('Lintas kelas'), findsOneWidget);
      // Kelas sendiri tampil lebih dulu.
      expect(tester.getTopLeft(find.text('Penalaran Umum, Fase 1, Kelas A')).dy, lessThan(tester.getTopLeft(find.text('Pengetahuan dan Pemahaman Umum, Fase 1, Kelas B')).dy));
      // Belum ada yang dipilih (dua pilihan): Kirim tanpa pilihan ditolak.
      await tester.enterText(find.byType(TextFormField), '123456');
      await ketuk(tester, _kirim());
      expect(find.text('Pilih pertemuan yang absennya sedang dibuka.'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isEmpty);
      await ketuk(tester, find.text('Pengetahuan dan Pemahaman Umum, Fase 1, Kelas B'));
      await ketuk(tester, _kirim());
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen).single.data, {'programId': idProgramContoh, 'pertemuanId': 'B_ppu_1', 'kode': '123456'});
      expect(find.text('Absen berhasil'), findsOneWidget);
      expect(find.text('Lintas kelas'), findsOneWidget);
    });

    testWidgets('satu pertemuan terbuka dipilih otomatis', (tester) async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidPesertaContoh, konteksUji().keanggotaan)
        ..isiProgram(idProgramContoh, programContoh())
        ..isiPertemuan(idProgramContoh, [pertemuanHari('A', 'pu', 1, 0, absenDibuka: true)]);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      await pasangAbsen(tester, lokasi: '/absen', fungsi: fungsi, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 2, 30));
      await tester.enterText(find.byType(TextFormField), '123456');
      await ketuk(tester, _kirim());
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen).single.data['pertemuanId'], 'A_pu_1');
    });

    testWidgets('tidak ada absen yang dibuka: pertemuannya muncul sendiri begitu dibuka, tanpa tombol Muat ulang (A-200)', (tester) async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidPesertaContoh, konteksUji().keanggotaan)
        ..isiProgram(idProgramContoh, programContoh())
        ..isiPertemuan(idProgramContoh, [pertemuanHari('A', 'pu', 1, 0)]);
      await pasangAbsen(tester, lokasi: '/absen', repo: repo, sekarang: DateTime.utc(2027, 3, 2, 2, 30));
      expect(find.text('Belum ada absen yang dibuka. Pertemuan akan muncul di sini begitu fasilitator membukanya.'), findsOneWidget);
      expect(find.text('Muat ulang'), findsNothing);
      repo.isiPertemuan(idProgramContoh, [pertemuanHari('A', 'pu', 1, 0, absenDibuka: true)]);
      await tester.pumpAndSettle();
      expect(find.textContaining('Belum ada absen yang dibuka'), findsNothing);
      expect(find.text('Penalaran Umum, Fase 1, Kelas A'), findsOneWidget);
    });

    testWidgets('program sudah selesai: tidak menyuruh menunggu fasilitator (A-203)', (tester) async {
      final data = {...kasusSah('program').first.data, 'status': 'selesai'};
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidPesertaContoh, konteksUji().keanggotaan)
        ..isiProgram(idProgramContoh, ProgramBimbel.dariMap(idProgramContoh, data))
        ..isiPertemuan(idProgramContoh, [pertemuanHari('A', 'pu', 1, 0)]);
      await pasangAbsen(tester, lokasi: '/absen', repo: repo, sekarang: DateTime.utc(2027, 3, 2, 2, 30));
      expect(find.text('Program ini sudah selesai, jadi absen tidak dibuka lagi. Kalau kamu hadir tetapi belum tercatat, hubungi panitia.'), findsOneWidget);
      expect(find.textContaining('begitu fasilitator membukanya'), findsNothing);
    });

    testWidgets('galat memuat daftar pertemuan: pesan dan Coba lagi', (tester) async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidPesertaContoh, konteksUji().keanggotaan)
        ..gagal(KunciRepo.pertemuan(idProgramContoh), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      await pasangAbsen(tester, lokasi: '/absen', repo: repo);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('memuat daftar pertemuan', (tester) async {
      final repo = FakeRepoBimbel()..isiKeanggotaan(uidPesertaContoh, konteksUji().keanggotaan);
      await pasangAbsen(tester, lokasi: '/absen', repo: repo, tunggu: false);
      expect(find.text('Memuat absen yang dibuka'), findsOneWidget);
    });

    testWidgets('tanpa p dan tanpa keanggotaan: arahkan ke daftar program', (tester) async {
      final repo = FakeRepoBimbel()..isiKeanggotaan(uidPesertaContoh, null);
      final router = await pasangAbsen(tester, lokasi: '/absen', repo: repo);
      expect(find.text('Belum ada absen untukmu'), findsOneWidget);
      expect(find.textContaining('Absen seminar muncul di sini'), findsOneWidget);
      await ketuk(tester, find.text('Lihat program'));
      expect(router.state.uri.path, '/daftar');
    });
  });

  group('ketuk dua kali pada Kirim, dengan huruf dan tema portal', () {
    // Letak tombolnya bergantung pada tinggi panel galat, jadi hurufnya harus selebar di browser.
    setUpAll(muatFontPortal);
    setUp(() => temaUji = buatTema());
    tearDown(() => temaUji = null);

    for (final (lebar, tinggi) in [(390.0, 844.0), (360.0, 640.0)]) {
      for (final berhasil in [true, false]) {
        testWidgets('sesudah pesan koneksi: tetap di halaman absen sampai hasilnya tampil, ${lebar.toInt()}x${tinggi.toInt()}, ${berhasil ? 'berhasil' : 'kode salah'} (A-200)', (tester) async {
          var n = 0;
          final tahan = Completer<Map<String, Object?>>();
          final fungsi = FakeFungsiBimbel()
            ..aturDengan(Kontrak.callableAbsen, (data) {
              n++;
              if (n == 1) throw const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
              return tahan.future;
            });
          final router = await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi, lebar: lebar, tinggi: tinggi);
          final beranda = find.widgetWithText(TextButton, 'Ke beranda');
          await tester.enterText(find.byType(TextFormField), '123456');
          await ketuk(tester, _kirim());
          expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
          await tester.ensureVisible(beranda);
          await tester.pump();
          // Separuh atas tombol Kirim.
          final titik = tester.getCenter(_kirim()) - const Offset(0, 12);
          await tester.tapAt(titik);
          await tester.pump(const Duration(milliseconds: 250));
          // Panel galatnya hilang begitu kiriman dimulai, jadi tombol lain naik ke bawah jari.
          expect(tester.getRect(beranda).contains(titik), isTrue, reason: 'keadaan yang diuji: ${tester.getRect(beranda)} $titik');
          await tester.tapAt(titik);
          await tester.pump(const Duration(milliseconds: 250));
          expect(router.state.uri.path, '/absen');
          expect(n, 2);
          if (berhasil) {
            tahan.complete(jawabanAbsen());
          } else {
            tahan.completeError(_galat(AlasanAbsen.kodeTidakValid));
          }
          await tester.pumpAndSettle();
          expect(find.text(berhasil ? 'Absen berhasil' : 'Kode belum cocok'), findsOneWidget);
          await ketuk(tester, find.text('Ke beranda'));
          expect(router.state.uri.path, '/beranda');
        });
      }
    }
  });

  group('akun yang belum bisa absen di program ini (A-200)', () {
    for (final peran in [PeranProgram.tentor, PeranProgram.fasilitator]) {
      for (final lokasi in ['/absen', '/absen?p=$idProgramContoh', lokasiAbsenKode]) {
        testWidgets('${peran.nilai} di $lokasi: langsung diberi tahu, tanpa kolom kode', (tester) async {
          final fungsi = FakeFungsiBimbel();
          final router = await pasangAbsen(tester, lokasi: lokasi, fungsi: fungsi, repo: _repoAnggota(_anggota(peran: peran)), sekarang: DateTime.utc(2027, 3, 2, 2, 30));
          expect(find.text('Absen hanya untuk peserta'), findsOneWidget);
          expect(find.byType(TextFormField), findsNothing);
          expect(find.textContaining('Lintas kelas'), findsNothing);
          expect(find.text('Coba lagi'), findsNothing);
          expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isEmpty);
          await ketuk(tester, find.text('Ke beranda'));
          expect(router.state.uri.path, '/beranda');
        });
      }
    }

    testWidgets('pendaftar yang masih menunggu: pendaftarannya belum diputuskan, tanpa kolom kode', (tester) async {
      await pasangAbsen(tester, lokasi: '/absen', repo: _repoAnggota(_anggota(status: StatusPendaftar.menunggu)), sekarang: DateTime.utc(2027, 3, 2, 2, 30));
      expect(find.text('Pendaftaranmu belum diterima'), findsOneWidget);
      expect(find.text(_belumDiputuskan), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('Lihat program'), findsNothing);
      expect(find.text('Coba lagi'), findsNothing);
      expect(find.text('Ke beranda'), findsOneWidget);
    });

    testWidgets('seminar yang absennya dibuka tetap bisa dipilih di bawahnya', (tester) async {
      for (final anggota in [_anggota(peran: PeranProgram.tentor), _anggota(status: StatusPendaftar.menunggu)]) {
        final repo = _repoAnggota(anggota)..isiProgramTerbit([seminarContoh()]);
        final router = await pasangAbsen(tester, lokasi: '/absen', repo: repo, sekarang: sekarangSeminar);
        expect(find.byType(TextFormField), findsNothing);
        final panel = find.text(anggota.peran == PeranProgram.tentor ? 'Absen hanya untuk peserta' : 'Pendaftaranmu belum diterima');
        expect(tester.getTopLeft(find.text('Absen seminar')).dy, greaterThan(tester.getTopLeft(panel).dy));
        // Isi halaman seminarnya diuji di halaman_absen_seminar_test.dart.
        await tester.ensureVisible(find.text(judulSeminar));
        await tester.pump();
        await tester.tap(find.text(judulSeminar));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(router.state.uri.toString(), '/absen?p=$idSeminar');
      }
    });

    testWidgets('admin yang juga petugas di program itu: formulirnya tetap, karena di program uji ia boleh absen', (tester) async {
      const admin = Pengguna(uid: uidPesertaContoh, nama: 'Panitia Contoh', email: 'panitia@contoh.id', peran: Peran.admin);
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, repo: _repoAnggota(_anggota(peran: PeranProgram.fasilitator)), pengguna: admin);
      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.text('Absen hanya untuk peserta'), findsNothing);
    });

    testWidgets('p menunjuk program lain: formulirnya tetap, server yang memutuskan', (tester) async {
      for (final anggota in [_anggota(peran: PeranProgram.fasilitator, programId: 'program-lain'), _anggota(status: StatusPendaftar.menunggu, programId: 'program-lain')]) {
        await pasangAbsen(tester, lokasi: lokasiAbsenKode, repo: _repoAnggota(anggota));
        expect(find.byType(TextFormField), findsOneWidget);
        expect(find.text('Absen hanya untuk peserta'), findsNothing);
        expect(find.text('Pendaftaranmu belum diterima'), findsNothing);
      }
    });

    testWidgets('keanggotaan yang masih memuat: formulirnya tetap, lalu diganti keterangan begitu perannya diketahui', (tester) async {
      final repo = FakeRepoBimbel()..isiProgram(idProgramContoh, programContoh());
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, repo: repo);
      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.text('Absen hanya untuk peserta'), findsNothing);
      repo.isiKeanggotaan(uidPesertaContoh, _anggota(peran: PeranProgram.fasilitator));
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('Absen hanya untuk peserta'), findsOneWidget);
    });
  });

  group('peramban dalam aplikasi', () {
    for (final agen in [
      'Mozilla/5.0 (iPhone) AppleWebKit Mobile Instagram 300.0',
      'Mozilla/5.0 (Linux; Android 14) [FB_IAB/FB4A;FBAV/450.0]',
      'Mozilla/5.0 (Linux; Android 14) Line/14.0.0',
      'Mozilla/5.0 (Linux; Android 14) musical_ly_30.0 TikTok',
    ]) {
      testWidgets('peringatan untuk $agen', (tester) async {
        await pasangAbsen(tester, lokasi: lokasiAbsenKode, agen: agen);
        expect(find.text('Buka di Chrome atau Safari bila gagal masuk'), findsOneWidget);
      });
    }

    testWidgets('tanpa peringatan di Chrome biasa', (tester) async {
      await pasangAbsen(tester, lokasi: lokasiAbsenKode, agen: 'Mozilla/5.0 (Linux; Android 14) Chrome/120.0 Mobile Safari/537.36');
      expect(find.text('Buka di Chrome atau Safari bila gagal masuk'), findsNothing);
    });

    testWidgets('peringatan hilang setelah absen berhasil', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi, agen: 'Instagram');
      expect(find.text('Absen berhasil'), findsOneWidget);
      expect(find.text('Buka di Chrome atau Safari bila gagal masuk'), findsNothing);
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        final nama = '${lebar.toInt()}x${tinggi.toInt()} skala $skala';

        testWidgets('berhasil lintas kelas $nama', (tester) async {
          final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen(lintas: true));
          await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(find.text('Absen berhasil'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('galat terkunci dengan peringatan peramban $nama', (tester) async {
          final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.terkunci, sisaDetik: 200));
          await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi, agen: 'Instagram', lebar: lebar, tinggi: tinggi, skala: skala);
          expect(find.textContaining('Coba lagi dalam 03:20'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('galat bukan peserta $nama', (tester) async {
          final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.bukanPeserta));
          await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(find.text('Ke beranda'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('formulir dengan kesalahan kode $nama', (tester) async {
          final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.kodeTidakValid));
          await pasangAbsen(tester, lokasi: lokasiAbsenKode, fungsi: fungsi, agen: 'TikTok', lebar: lebar, tinggi: tinggi, skala: skala);
          await tester.enterText(find.byType(TextFormField), '111111');
          await ketuk(tester, _kirim());
          expect(find.textContaining('Kode tidak valid'), findsWidgets);
          expect(tester.takeException(), isNull);
        });

        testWidgets('formulir memilih pertemuan $nama', (tester) async {
          final repo = FakeRepoBimbel()
            ..isiKeanggotaan(uidPesertaContoh, konteksUji().keanggotaan)
            ..isiProgram(idProgramContoh, programContoh())
            ..isiPertemuan(idProgramContoh, [pertemuanHari('A', 'pu', 1, 0, absenDibuka: true), pertemuanHari('B', 'lbi', 1, 0, absenDibuka: true)]);
          await pasangAbsen(tester, lokasi: '/absen', repo: repo, sekarang: DateTime.utc(2027, 3, 2, 2, 30), lebar: lebar, tinggi: tinggi, skala: skala);
          expect(find.text('Pilih pertemuan'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('belum masuk $nama', (tester) async {
          await pasangAbsen(tester, lokasi: lokasiAbsenToken, uid: null, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(find.text('Masuk dulu untuk absen'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('memuat $nama', (tester) async {
          final fungsi = FakeFungsiBimbel()..tahan(Kontrak.callableAbsen);
          await pasangAbsen(tester, lokasi: lokasiAbsenToken, fungsi: fungsi, lebar: lebar, tinggi: tinggi, skala: skala, tunggu: false);
          expect(find.text('Mengirim absenmu'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  testWidgets('sasaran sentuh tombol minimal 48 dp pada formulir dan hasil', (tester) async {
    Future<void> ukur(String keadaan, String lokasi, FakeFungsiBimbel fungsi, String tombol) async {
      await pasangAbsen(tester, lokasi: lokasi, fungsi: fungsi);
      expect(find.text(tombol), findsWidgets, reason: keadaan);
      for (final e in find.byWidgetPredicate((w) => w is ButtonStyleButton).evaluate()) {
        final ukuran = tester.getSize(find.byWidget(e.widget));
        expect(ukuran.height, greaterThanOrEqualTo(47.9), reason: '$keadaan: ${e.widget}');
      }
    }

    await ukur('formulir', lokasiAbsenKode, FakeFungsiBimbel(), 'Kirim');
    await ukur('galat', lokasiAbsenToken, FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.kodeTidakValid)), 'Masukkan kode 6 digit');
    await ukur('hasil', lokasiAbsenToken, FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen()), 'Lihat peringkat');
  });
}
