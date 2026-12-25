import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/providers.dart' show penggunaProvider;
import 'package:portal/data/model.dart' show Pengguna;
import 'package:portal/halaman/bimbel/peserta/halaman_absen.dart';
import 'package:portal/halaman/bimbel/peserta/provider_peserta.dart' show agenPenggunaProvider, jedaUlangAbsenProvider;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import '../bantu/bantu_seminar.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_peserta.dart' show konteksUji, ketuk, pasangRouter, penggunaUji, siapkanLokal, tokenUji;

// Absen seminar di halaman /absen: alamat tanpa s, daftar di tempat, dan daftar seminar yang absennya dibuka.

GalatBimbel _galat(AlasanAbsen alasan) => GalatBimbel(kode: 'failed-precondition', pesan: alasan.pesan, alasan: alasan);

/// Jawaban `absen` seminar: tanpa poin, total poin, dan peringkat.
Map<String, Object?> _berhasil({String status = 'berhasil'}) => {
  'status': status,
  'waktuMs': DateTime.utc(2027, 3, 6, 1, 5).millisecondsSinceEpoch,
  'sekarangMs': DateTime.utc(2027, 3, 6, 1, 5).millisecondsSinceEpoch,
};

const String _lokasiToken = '/absen?p=$idSeminar&k=$tokenUji';
const String _lokasiKode = '/absen?p=$idSeminar';

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

/// Router kecil: halaman absen asli (dengan kunci alamat penuh seperti `rute.dart`), formulir pendaftaran palsu yang
/// meniru kiriman berhasil (`go(ke)`), dan halaman palsu lain.
GoRouter _router(String lokasi) => GoRouter(
  initialLocation: lokasi,
  routes: [
    GoRoute(
      path: '/absen',
      builder: (context, state) => HalamanAbsen(
        key: ValueKey(state.uri.toString()),
        programId: state.uri.queryParameters['p'],
        pertemuanId: state.uri.queryParameters['s'],
        token: state.uri.queryParameters['k'],
      ),
    ),
    GoRoute(path: '/beranda', builder: (context, state) => const Scaffold(body: Text('Beranda palsu'))),
    GoRoute(path: '/daftar', builder: (context, state) => const Scaffold(body: Text('Daftar palsu'))),
    GoRoute(path: '/program/:id', builder: (context, state) => Scaffold(body: Text('Program palsu ${state.pathParameters['id']}'))),
    GoRoute(
      path: '/program/:id/daftar/:peran',
      builder: (context, state) => Scaffold(
        body: Column(
          children: [
            Text('Formulir palsu ${state.pathParameters['peran']}'),
            Builder(builder: (context) => FilledButton(onPressed: () => context.go(state.uri.queryParameters['ke']!), child: const Text('Kirim palsu'))),
          ],
        ),
      ),
    ),
  ],
);

Future<GoRouter> _pasang(
  WidgetTester tester, {
  required String lokasi,
  required FakeRepoBimbel repo,
  FakeFungsiBimbel? fungsi,
  DateTime? sekarang,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1,
}) async {
  addTearDown(repo.tutup);
  final router = _router(lokasi);
  await pasangRouter(tester, router, [
    ...overrideBimbel(repo: repo, fungsi: fungsi ?? FakeFungsiBimbel(), uid: uidPesertaContoh, sekarang: sekarang ?? sekarangSeminar),
    penggunaProvider.overrideWith((ref) => Stream<Pengguna?>.value(penggunaUji())),
    agenPenggunaProvider.overrideWithValue(''),
    jedaUlangAbsenProvider.overrideWithValue((n) => Duration.zero),
  ], lebar: lebar, tinggi: tinggi, skala: skala);
  return router;
}

/// Repo dengan seminar [program] (bawaan absennya dibuka) dan tanpa keanggotaan bimbel.
FakeRepoBimbel _repo({ProgramBimbel? program}) => FakeRepoBimbel()
  ..isiProgram(idSeminar, program ?? seminarContoh())
  ..isiKeanggotaan(uidPesertaContoh, null);

void main() {
  setUpAll(siapkanLokal);

  group('QR seminar (tanpa s)', () {
    testWidgets('token dikirim otomatis tanpa pertemuanId, alamat dibersihkan, hasil tanpa poin', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, _berhasil());
      final router = await _pasang(tester, lokasi: _lokasiToken, repo: _repo(), fungsi: fungsi);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen).single.data, {'programId': idSeminar, 'token': tokenUji});
      expect(router.state.uri.toString(), _lokasiKode);
      expect(find.text('Absen berhasil'), findsOneWidget);
      expect(find.text('Kamu tercatat hadir di $judulSeminar pukul 08.05 WIB.'), findsOneWidget);
      expect(find.textContaining('Poin'), findsNothing);
      expect(find.textContaining('Peringkat'), findsNothing);
      expect(find.text('Lihat peringkat'), findsNothing);
      await ketuk(tester, _tombol('Lihat seminar'));
      expect(router.state.uri.path, '/program/$idSeminar');
    });

    testWidgets('sudah absen sebelumnya', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, _berhasil(status: 'sudahAbsen'));
      await _pasang(tester, lokasi: _lokasiToken, repo: _repo(), fungsi: fungsi);
      expect(find.text('Kamu sudah absen'), findsOneWidget);
      expect(find.textContaining('Kamu sudah tercatat hadir di $judulSeminar'), findsOneWidget);
    });

    testWidgets('token tanpa s untuk program bimbel: kode tidak valid, tanpa memanggil server', (tester) async {
      final repo = FakeRepoBimbel()
        ..isiProgram(idProgramContoh, programContoh())
        ..isiPertemuan(idProgramContoh, [])
        ..isiKeanggotaan(uidPesertaContoh, konteksUji().keanggotaan);
      final fungsi = FakeFungsiBimbel();
      await _pasang(tester, lokasi: '/absen?p=$idProgramContoh&k=$tokenUji', repo: repo, fungsi: fungsi);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isEmpty);
      expect(find.text('Kode di layar sudah berganti'), findsOneWidget);
      await ketuk(tester, _tombol('Masukkan kode 6 digit'));
      // Formulir bimbel biasa (daftar pertemuan), bukan formulir seminar.
      expect(find.textContaining('layar fasilitator'), findsOneWidget);
    });

    testWidgets('belum terdaftar saat absen dibuka: Daftar di tempat, lalu token dicoba sekali lagi dan berhasil', (tester) async {
      var ke = 0;
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableAbsen, (data) {
          ke++;
          if (ke == 1) throw _galat(AlasanAbsen.belumDaftar);
          return _berhasil();
        });
      final router = await _pasang(tester, lokasi: _lokasiToken, repo: _repo(), fungsi: fungsi);
      expect(find.text('Kamu belum terdaftar di seminar ini'), findsOneWidget);
      expect(find.textContaining('daftar di tempat'), findsOneWidget);
      await ketuk(tester, _tombol('Daftar di tempat'));
      expect(router.state.uri.path, '/program/$idSeminar/daftar/peserta');
      expect(router.state.uri.queryParameters['ke'], _lokasiKode);
      expect(router.state.uri.toString(), isNot(contains(tokenUji)));
      await ketuk(tester, _tombol('Kirim palsu'));
      final panggilan = fungsi.panggilanUntuk(Kontrak.callableAbsen);
      expect(panggilan, hasLength(2));
      expect(panggilan.last.data, {'programId': idSeminar, 'token': tokenUji});
      expect(find.text('Kamu tercatat hadir di $judulSeminar pukul 08.05 WIB.'), findsOneWidget);
    });

    testWidgets('setelah daftar di tempat kode QR sudah berganti: langsung ke formulir kode dengan penjelasan', (tester) async {
      var ke = 0;
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableAbsen, (data) {
          ke++;
          if (ke == 1) throw _galat(AlasanAbsen.belumDaftar);
          if (data.containsKey('token')) throw _galat(AlasanAbsen.kodeTidakValid);
          return _berhasil();
        });
      await _pasang(tester, lokasi: _lokasiToken, repo: _repo(), fungsi: fungsi);
      await ketuk(tester, _tombol('Daftar di tempat'));
      await ketuk(tester, _tombol('Kirim palsu'));
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(2), reason: 'token titipan hanya dicoba sekali');
      expect(find.text('Kode QR tadi sudah berganti. Ketik kode 6 digit yang tampil di layar panitia.'), findsOneWidget);
      expect(find.text('Kode di layar sudah berganti'), findsNothing);
      await tester.enterText(find.byType(TextFormField), '654 321');
      await ketuk(tester, _tombol('Kirim'));
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen).last.data, {'programId': idSeminar, 'kode': '654321'});
      expect(find.text('Absen berhasil'), findsOneWidget);
    });

    testWidgets('belum terdaftar saat absen sudah ditutup: tanpa Daftar di tempat', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.belumDaftar));
      await _pasang(tester, lokasi: _lokasiToken, repo: _repo(program: seminarContoh(nama: 'seminar dengan absen ditutup setelah dibuka ulang')), fungsi: fungsi);
      expect(find.text('Kamu belum terdaftar di seminar ini'), findsOneWidget);
      expect(find.textContaining('Minta bantuan panitia di lokasi.'), findsOneWidget);
      expect(_tombol('Daftar di tempat'), findsNothing);
      expect(_tombol('Ke beranda'), findsOneWidget);
    });

    testWidgets('belum diterima: minta bantuan panitia', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.belumDiterima));
      await _pasang(tester, lokasi: _lokasiToken, repo: _repo(), fungsi: fungsi);
      expect(find.text('Pendaftaranmu belum diterima'), findsOneWidget);
      expect(find.textContaining('Minta bantuan panitia di lokasi.'), findsOneWidget);
      expect(_tombol('Daftar di tempat'), findsNothing);
      expect(_tombol('Coba lagi'), findsNothing);
    });

    testWidgets('absen seminar ditutup: kata panitia', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.absenTutup));
      await _pasang(tester, lokasi: _lokasiToken, repo: _repo(), fungsi: fungsi);
      expect(find.text('Absen seminar belum dibuka'), findsOneWidget);
      expect(find.textContaining('Tunggu panitia membukanya.'), findsOneWidget);
    });

    testWidgets('terkunci menetap: minta panitia, bukan fasilitator', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.terlaluBanyak));
      await _pasang(tester, lokasi: _lokasiToken, repo: _repo(), fungsi: fungsi);
      expect(find.text('Absen terkunci'), findsOneWidget);
      expect(find.textContaining('Minta panitia di lokasi mencatat hadirmu.'), findsOneWidget);
      expect(find.textContaining('fasilitator'), findsNothing);
    });
  });

  group('kode 6 digit seminar', () {
    testWidgets('formulir menampilkan seminar dan mengirim kode tanpa pertemuanId', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, _berhasil());
      await _pasang(tester, lokasi: _lokasiKode, repo: _repo(), fungsi: fungsi);
      expect(find.text(judulSeminar), findsOneWidget);
      expect(find.text('Absen dibuka sampai 12.00 WIB.'), findsOneWidget);
      expect(find.textContaining('layar panitia'), findsOneWidget);
      expect(find.text('Pilih pertemuan'), findsNothing);
      await tester.enterText(find.byType(TextFormField), '123-456');
      await ketuk(tester, _tombol('Kirim'));
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen).single.data, {'programId': idSeminar, 'kode': '123456'});
      expect(find.text('Kamu tercatat hadir di $judulSeminar pukul 08.05 WIB.'), findsOneWidget);
    });

    testWidgets('absen belum dibuka: formulir memberi tahu', (tester) async {
      await _pasang(tester, lokasi: _lokasiKode, repo: _repo(program: seminarBelumAbsen()));
      expect(find.text('Absen belum dibuka atau sudah ditutup. Tunggu panitia membukanya.'), findsOneWidget);
    });

    testWidgets('seminar sudah selesai: dijelaskan, tanpa kolom kode dan tanpa "Tunggu panitia" (A-199)', (tester) async {
      final router = await _pasang(tester, lokasi: _lokasiKode, repo: _repo(program: seminarContoh(timpa: {'status': 'selesai'})));
      expect(find.text('Seminar ini sudah selesai'), findsOneWidget);
      expect(find.text('Absen tidak dibuka lagi. Bila kamu hadir tetapi belum tercatat, hubungi panitia.'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.textContaining('Tunggu panitia'), findsNothing);
      await ketuk(tester, _tombol('Ke beranda'));
      expect(router.state.uri.path, '/beranda');
    });

    testWidgets('kode salah: kata panitia', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.kodeTidakValid));
      await _pasang(tester, lokasi: _lokasiKode, repo: _repo(), fungsi: fungsi);
      await tester.enterText(find.byType(TextFormField), '123456');
      await ketuk(tester, _tombol('Kirim'));
      expect(find.text('Kode belum cocok'), findsOneWidget);
      expect(find.textContaining('Periksa angka di layar panitia.'), findsOneWidget);
    });

    testWidgets('belum terdaftar dari formulir: Daftar di tempat tanpa titipan token', (tester) async {
      var ke = 0;
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableAbsen, (data) {
          ke++;
          throw _galat(AlasanAbsen.belumDaftar);
        });
      final router = await _pasang(tester, lokasi: _lokasiKode, repo: _repo(), fungsi: fungsi);
      await tester.enterText(find.byType(TextFormField), '123456');
      await ketuk(tester, _tombol('Kirim'));
      expect(find.text('Kamu belum terdaftar di seminar ini'), findsOneWidget);
      await ketuk(tester, _tombol('Daftar di tempat'));
      expect(router.state.uri.queryParameters['ke'], _lokasiKode);
      await ketuk(tester, _tombol('Kirim palsu'));
      // Kembali ke formulir kode; tidak ada token yang dikirim ulang.
      expect(ke, 1);
      expect(find.byType(TextFormField), findsOneWidget);
    });

    testWidgets('dokumen program tidak ada', (tester) async {
      final repo = FakeRepoBimbel()
        ..isiProgram(idSeminar, null)
        ..isiKeanggotaan(uidPesertaContoh, null);
      await _pasang(tester, lokasi: _lokasiKode, repo: repo);
      expect(find.text('Program tidak ditemukan'), findsOneWidget);
    });

    testWidgets('galat memuat program: pesan dan Coba lagi', (tester) async {
      final repo = FakeRepoBimbel()
        ..gagal(KunciRepo.program(idSeminar), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau))
        ..isiKeanggotaan(uidPesertaContoh, null);
      await _pasang(tester, lokasi: _lokasiKode, repo: repo);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });
  });

  group('tanpa p', () {
    testWidgets('bukan anggota bimbel: seminar yang absennya dibuka bisa dipilih', (tester) async {
      final repo = _repo()..isiProgramTerbit([seminarContoh(), seminarBelumAbsen()]);
      final router = await _pasang(tester, lokasi: '/absen', repo: repo);
      expect(find.text('Absen seminar'), findsOneWidget);
      expect(find.text(judulSeminar), findsOneWidget);
      expect(find.text('Absen sampai 12.00 WIB'), findsOneWidget);
      expect(find.text('Belum ada absen untukmu'), findsNothing);
      await ketuk(tester, find.text(judulSeminar));
      expect(router.state.uri.toString(), _lokasiKode);
      expect(find.text('Absen dibuka sampai 12.00 WIB.'), findsOneWidget);
    });

    testWidgets('bukan anggota bimbel dan tidak ada seminar terbuka: pesan kosong yang baru', (tester) async {
      final repo = _repo()..isiProgramTerbit([seminarBelumAbsen()]);
      await _pasang(tester, lokasi: '/absen', repo: repo);
      expect(find.text('Belum ada absen untukmu'), findsOneWidget);
      expect(find.textContaining('hanya untuk peserta program bimbel'), findsNothing);
    });

    testWidgets('anggota bimbel: seminar terbuka tampil di bawah formulir pertemuan', (tester) async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidPesertaContoh, konteksUji().keanggotaan)
        ..isiProgram(idProgramContoh, programContoh())
        ..isiPertemuan(idProgramContoh, [])
        ..isiProgramTerbit([seminarContoh()]);
      await _pasang(tester, lokasi: '/absen', repo: repo);
      expect(find.textContaining('Belum ada absen yang dibuka'), findsOneWidget);
      expect(find.text('Absen seminar'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Absen seminar')).dy, greaterThan(tester.getTopLeft(find.textContaining('Belum ada absen yang dibuka')).dy));
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in [(360.0, 640.0), (390.0, 844.0), (768.0, 1024.0), (1280.0, 800.0)]) {
      for (final skala in [1.0, 2.0]) {
        testWidgets('${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          // Formulir kode seminar.
          await _pasang(tester, lokasi: _lokasiKode, repo: _repo(), lebar: lebar, tinggi: tinggi, skala: skala);
          expect(tester.takeException(), isNull);
          // Belum terdaftar dengan Daftar di tempat.
          final belum = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.belumDaftar));
          await _pasang(tester, lokasi: _lokasiToken, repo: _repo(), fungsi: belum, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(_tombol('Daftar di tempat'), findsOneWidget);
          expect(tester.takeException(), isNull);
          // Berhasil.
          final ok = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, _berhasil());
          await _pasang(tester, lokasi: _lokasiToken, repo: _repo(), fungsi: ok, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(find.text('Absen berhasil'), findsOneWidget);
          expect(tester.takeException(), isNull);
          // Tanpa p: daftar seminar.
          await _pasang(tester, lokasi: '/absen', repo: _repo()..isiProgramTerbit([seminarContoh()]), lebar: lebar, tinggi: tinggi, skala: skala);
          expect(find.text('Absen seminar'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
