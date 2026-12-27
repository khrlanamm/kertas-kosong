import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show Pendaftar, Pengguna, Peran, StatusPendaftar;
import 'package:portal/data/providers.dart' show penggunaProvider;
import 'package:portal/halaman/bimbel/peserta/halaman_absen.dart';
import 'package:portal/halaman/bimbel/peserta/provider_peserta.dart' show agenPenggunaProvider, jedaUlangAbsenProvider;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import '../bantu/bantu_seminar.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_peserta.dart' show konteksUji, ketuk, pasangRouter, penggunaUji, siapkanLokal, tokenUji;

// Absen seminar di halaman /absen: alamat tanpa s, daftar di tempat, dan daftar seminar yang absennya dibuka.

GalatBimbel _galat(AlasanAbsen alasan, {int? sisaDetik}) =>
    GalatBimbel(kode: 'failed-precondition', pesan: alasan.pesan, alasan: alasan, sisaDetik: sisaDetik);

const GalatBimbel _putus = GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);

/// Jawaban rules untuk program yang tidak ada, masih draf, atau sudah dihapus.
const GalatBimbel _ditolakRules = GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');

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
    GoRoute(path: '/admin/program/:id', builder: (context, state) => const Scaffold(body: Text('Editor palsu'))),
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
  bool admin = false,
  List<Pendaftar> pendaftaran = const [],
  double lebar = 390,
  double tinggi = 844,
  double skala = 1,
  bool tunggu = true,
}) async {
  addTearDown(repo.tutup);
  final router = _router(lokasi);
  final pengguna = admin ? const Pengguna(uid: uidPesertaContoh, nama: 'Panitia Contoh', email: 'panitia@contoh.id', peran: Peran.admin) : penggunaUji();
  await pasangRouter(tester, router, [
    ...overrideBimbel(repo: repo, fungsi: fungsi ?? FakeFungsiBimbel(), uid: uidPesertaContoh, sekarang: sekarang ?? sekarangSeminar, pendaftaranKabar: pendaftaran),
    penggunaProvider.overrideWith((ref) => Stream<Pengguna?>.value(pengguna)),
    agenPenggunaProvider.overrideWithValue(''),
    jedaUlangAbsenProvider.overrideWithValue((n) => Duration.zero),
  ], lebar: lebar, tinggi: tinggi, skala: skala, tunggu: tunggu);
  return router;
}

/// Repo dengan seminar [program] (bawaan absennya dibuka) dan tanpa keanggotaan bimbel.
FakeRepoBimbel _repo({ProgramBimbel? program, PendaftarProgram? saya}) => FakeRepoBimbel()
  ..isiProgram(idSeminar, program ?? seminarContoh())
  ..isiPendaftarSaya(idSeminar, uidPesertaContoh, saya)
  ..isiKeanggotaan(uidPesertaContoh, null);

/// Pendaftaran akun uji di seminar contoh; [hadir] mengisi kehadirannya pukul 08.10 WIB.
PendaftarProgram _saya({StatusPendaftar status = StatusPendaftar.diterima, bool hadir = false}) => pendaftarSeminar(
  uid: uidPesertaContoh,
  nama: 'Rani Contoh',
  status: status,
  hadir: hadir ? (waktu: DateTime.utc(2027, 3, 6, 1, 10), cara: CaraHadir.qr) : null,
);

/// Pendaftaran akun uji di seminar contoh, seperti yang dibaca beranda dan daftar di `/absen`.
Pendaftar _pendaftaran({bool hadir = false}) =>
    Pendaftar(uid: uidPesertaContoh, programId: idSeminar, email: 'rani@contoh.id', status: StatusPendaftar.diterima, data: penggunaUji(), sudahHadir: hadir);

/// Repo yang bacaan programnya menurut urutan: tiap bacaan baru ke server memakai unsur berikutnya, dan yang terakhir berulang.
class _RepoBertahap extends FakeRepoBimbel {
  _RepoBertahap(this.bacaan) {
    isiKeanggotaan(uidPesertaContoh, null);
    isiPendaftarSaya(idSeminar, uidPesertaContoh, null);
  }

  final List<Stream<ProgramBimbel?> Function()> bacaan;
  int dibaca = 0;

  @override
  Stream<ProgramBimbel?> pantauProgram(String pid) {
    final ke = dibaca++;
    return bacaan[ke < bacaan.length ? ke : bacaan.length - 1]();
  }
}

/// Bacaan program yang tidak pernah dijawab: tersambung lagi pun tidak.
Stream<ProgramBimbel?> _takDijawab() => StreamController<ProgramBimbel?>().stream;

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

    testWidgets('program yang tidak ada atau sudah dihapus: kode tidak valid, tanpa memanggil server (A-200)', (tester) async {
      final repo = FakeRepoBimbel()
        ..gagal(KunciRepo.program(idSeminar), _ditolakRules)
        ..isiKeanggotaan(uidPesertaContoh, null);
      final fungsi = FakeFungsiBimbel();
      await _pasang(tester, lokasi: _lokasiToken, repo: repo, fungsi: fungsi);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isEmpty);
      expect(find.text('Kode di layar sudah berganti'), findsOneWidget);
      expect(find.text(_ditolakRules.pesan), findsNothing);
    });

    testWidgets('data program gagal dibaca: Coba lagi membacanya ulang lalu mengirim satu kali (A-200)', (tester) async {
      final repo = _RepoBertahap([() => Stream.error(_putus), () => Stream.value(seminarContoh())]);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, _berhasil());
      await _pasang(tester, lokasi: _lokasiToken, repo: repo, fungsi: fungsi);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isEmpty);
      expect(repo.dibaca, 1);
      await ketuk(tester, _tombol('Coba lagi'));
      expect(repo.dibaca, 2);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen).single.data, {'programId': idSeminar, 'token': tokenUji});
      expect(find.text('Absen berhasil'), findsOneWidget);
    });

    testWidgets('data program gagal dibaca: Masukkan kode 6 digit juga membacanya ulang (A-200)', (tester) async {
      final repo = _RepoBertahap([() => Stream.error(_putus), () => Stream.value(seminarContoh())]);
      await _pasang(tester, lokasi: _lokasiToken, repo: repo);
      await ketuk(tester, _tombol('Masukkan kode 6 digit'));
      expect(repo.dibaca, 2);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsNothing);
      expect(find.text('Absen dibuka sampai 12.00 WIB.'), findsOneWidget);
      expect(find.byType(TextFormField), findsOneWidget);
    });

    testWidgets('data program tidak kunjung datang: sesudah 12 detik pesan koneksi dengan Coba lagi dan kode 6 digit (A-200)', (tester) async {
      final fungsi = FakeFungsiBimbel();
      await _pasang(tester, lokasi: _lokasiToken, repo: _RepoBertahap([_takDijawab]), fungsi: fungsi, tunggu: false);
      await tester.pump(const Duration(seconds: 11));
      expect(find.text('Mengirim absenmu'), findsOneWidget);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text('Mengirim absenmu'), findsNothing);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(_tombol('Coba lagi'), findsOneWidget);
      expect(_tombol('Masukkan kode 6 digit'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isEmpty);
    });

    testWidgets('data program datang di detik kelima: absen terkirim tepat satu kali (A-200)', (tester) async {
      final repo = FakeRepoBimbel()..isiKeanggotaan(uidPesertaContoh, null);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, _berhasil());
      await _pasang(tester, lokasi: _lokasiToken, repo: repo, fungsi: fungsi, tunggu: false);
      await tester.pump(const Duration(seconds: 5));
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isEmpty);
      repo.isiProgram(idSeminar, seminarContoh());
      await tester.pumpAndSettle();
      expect(find.text('Absen berhasil'), findsOneWidget);
      await tester.pump(const Duration(seconds: 20));
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1));
    });

    testWidgets('data program datang sesudah batas waktu: baru terkirim saat Coba lagi ditekan, satu kali (A-200)', (tester) async {
      final repo = FakeRepoBimbel()..isiKeanggotaan(uidPesertaContoh, null);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, _berhasil());
      await _pasang(tester, lokasi: _lokasiToken, repo: repo, fungsi: fungsi, tunggu: false);
      await tester.pump(const Duration(seconds: 13));
      await tester.pump();
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      repo.isiProgram(idSeminar, seminarContoh());
      await tester.pumpAndSettle();
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isEmpty);
      await ketuk(tester, _tombol('Coba lagi'));
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1));
      expect(find.text('Absen berhasil'), findsOneWidget);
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

    testWidgets('terkunci: Kirim tetap aktif dan keterangannya menyebut panitia (A-200)', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.terkunci, sisaDetik: 90));
      await _pasang(tester, lokasi: _lokasiKode, repo: _repo(), fungsi: fungsi);
      await tester.enterText(find.byType(TextFormField), '123456');
      await ketuk(tester, _tombol('Kirim'));
      expect(
        find.text('Terlalu banyak percobaan. Coba lagi dalam 01:30. Kalau panitia sudah memutar ulang kodenya, ketik kode yang baru lalu tekan Kirim.'),
        findsOneWidget,
      );
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Kirim')).onPressed, isNotNull);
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

    testWidgets('program yang ditolak rules (tidak ada, draf, atau sudah dihapus): tidak ditemukan, tanpa Coba lagi (A-200)', (tester) async {
      final repo = FakeRepoBimbel()
        ..gagal(KunciRepo.program(idSeminar), _ditolakRules)
        ..isiKeanggotaan(uidPesertaContoh, null);
      final router = await _pasang(tester, lokasi: _lokasiKode, repo: repo);
      expect(find.text('Program tidak ditemukan'), findsOneWidget);
      expect(find.text('Tautan absen ini mungkin salah atau programnya sudah dihapus.'), findsOneWidget);
      expect(find.text(_ditolakRules.pesan), findsNothing);
      expect(find.text('Coba lagi'), findsNothing);
      await ketuk(tester, _tombol('Ke beranda'));
      expect(router.state.uri.path, '/beranda');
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
      // Yang bisa dipilih hanya seminar, jadi kodenya di layar panitia (A-200).
      expect(find.textContaining('layar panitia'), findsOneWidget);
      expect(find.textContaining('fasilitator'), findsNothing);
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

    testWidgets('seminar uji coba hanya tampil bagi yang sudah mendaftar di sana, seperti di beranda (A-200)', (tester) async {
      final uji = seminarContoh(timpa: {'uji': true});
      await _pasang(tester, lokasi: '/absen', repo: _repo(program: uji)..isiProgramTerbit([uji]));
      expect(find.text('Belum ada absen untukmu'), findsOneWidget);
      final router = await _pasang(tester, lokasi: '/absen', repo: _repo(program: uji)..isiProgramTerbit([uji]), pendaftaran: [_pendaftaran()]);
      expect(find.text('Absen sampai 12.00 WIB'), findsOneWidget);
      await ketuk(tester, find.text(judulSeminar));
      expect(router.state.uri.toString(), _lokasiKode);
    });

    testWidgets('seminar yang sudah dihadiri ditandai, dan tetap bisa dibuka (A-200)', (tester) async {
      final repo = _repo(saya: _saya(hadir: true))..isiProgramTerbit([seminarContoh()]);
      await _pasang(tester, lokasi: '/absen', repo: repo, pendaftaran: [_pendaftaran(hadir: true)]);
      expect(find.text('Kamu sudah tercatat hadir'), findsOneWidget);
      expect(find.textContaining('Absen sampai'), findsNothing);
      await ketuk(tester, find.text(judulSeminar));
      expect(find.text('Kamu sudah absen'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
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

  group('sudah tercatat hadir (A-200)', () {
    const pesan = 'Kamu sudah tercatat hadir di $judulSeminar pada 6 Mar 2027, 08.10 WIB. Tidak perlu absen lagi.';

    testWidgets('tautan seminar: jam hadirnya, bukan kolom kode', (tester) async {
      final fungsi = FakeFungsiBimbel();
      await _pasang(tester, lokasi: _lokasiKode, repo: _repo(saya: _saya(hadir: true)), fungsi: fungsi);
      expect(find.text('Kamu sudah absen'), findsOneWidget);
      expect(find.text(pesan), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isEmpty);
    });

    testWidgets('juga sesudah seminarnya selesai', (tester) async {
      await _pasang(tester, lokasi: _lokasiKode, repo: _repo(program: seminarContoh(timpa: {'status': 'selesai'}), saya: _saya(hadir: true)));
      expect(find.text(pesan), findsOneWidget);
      expect(find.text('Seminar ini sudah selesai'), findsNothing);
    });

    testWidgets('catatan hadir yang tiba selagi kode dikirim: hasilnya tetap "Absen berhasil"', (tester) async {
      final repo = _repo(saya: _saya());
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableAbsen);
      await _pasang(tester, lokasi: _lokasiKode, repo: repo, fungsi: fungsi);
      await tester.enterText(find.byType(TextFormField), '123456');
      await tester.ensureVisible(_tombol('Kirim'));
      await tester.pump();
      await tester.tap(_tombol('Kirim'));
      await tester.pump();
      repo.isiPendaftarSaya(idSeminar, uidPesertaContoh, _saya(hadir: true));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Kamu sudah absen'), findsNothing);
      tahan.complete(_berhasil());
      await tester.pumpAndSettle();
      expect(find.text('Absen berhasil'), findsOneWidget);
    });

    testWidgets('QR: kirimannya selalu berjalan dulu; bila jawabannya hilang tetapi hadirnya tercatat, itu yang ditampilkan', (tester) async {
      final repo = _repo(saya: _saya());
      final fungsi = FakeFungsiBimbel()
        ..aturDengan(Kontrak.callableAbsen, (data) {
          repo.isiPendaftarSaya(idSeminar, uidPesertaContoh, _saya(hadir: true));
          throw _putus;
        });
      await _pasang(tester, lokasi: _lokasiToken, repo: repo, fungsi: fungsi);
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), isNotEmpty);
      expect(find.text(pesan), findsOneWidget);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsNothing);
    });

    testWidgets('pendaftaran yang ditolak: formulirnya seperti biasa walau pernah tercatat hadir', (tester) async {
      await _pasang(tester, lokasi: _lokasiKode, repo: _repo(saya: _saya(status: StatusPendaftar.ditolak, hadir: true)));
      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.text('Kamu sudah absen'), findsNothing);
    });

    testWidgets('pendaftaran yang belum atau gagal dimuat tidak menahan formulirnya', (tester) async {
      for (final gagal in [false, true]) {
        final repo = FakeRepoBimbel()
          ..isiProgram(idSeminar, seminarContoh())
          ..isiKeanggotaan(uidPesertaContoh, null);
        if (gagal) repo.gagal(KunciRepo.pendaftarSaya(idSeminar, uidPesertaContoh), _putus);
        await _pasang(tester, lokasi: _lokasiKode, repo: repo);
        expect(find.byType(TextFormField), findsOneWidget, reason: 'gagal $gagal');
      }
    });
  });

  testWidgets('QR seminar yang sudah selesai: dikirim dulu, lalu dijelaskan seperti di tautannya (A-200)', (tester) async {
    final fungsi = FakeFungsiBimbel();
    final tahan = fungsi.tahan(Kontrak.callableAbsen);
    await _pasang(tester, lokasi: _lokasiToken, repo: _repo(program: seminarContoh(timpa: {'status': 'selesai'})), fungsi: fungsi, tunggu: false);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Mengirim absenmu'), findsOneWidget);
    expect(find.text('Seminar ini sudah selesai'), findsNothing);
    tahan.completeError(_galat(AlasanAbsen.programTidakAktif));
    await tester.pumpAndSettle();
    expect(find.text('Seminar ini sudah selesai'), findsOneWidget);
    expect(find.text('Program sudah tidak aktif'), findsNothing);
  });

  group('akun admin di seminar asli (A-200)', () {
    const isi =
        'Absen seminar hanya untuk peserta, dan seminarnya tetap berjalan. Untuk mencoba alurnya, pakai seminar uji coba. '
        'Untuk mencatat hadir seseorang, buka langkah Absen di editor seminar.';

    /// Buka lewat QR, atau ketik kodenya di formulir.
    Future<GoRouter> tolak(WidgetTester tester, {required bool qr, bool admin = true, ProgramBimbel? program}) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.programTidakAktif));
      final router = await _pasang(tester, lokasi: qr ? _lokasiToken : _lokasiKode, repo: _repo(program: program), fungsi: fungsi, admin: admin);
      if (!qr) {
        await tester.enterText(find.byType(TextFormField), '123456');
        await ketuk(tester, _tombol('Kirim'));
      }
      expect(fungsi.panggilanUntuk(Kontrak.callableAbsen), hasLength(1));
      return router;
    }

    for (final qr in [true, false]) {
      testWidgets('${qr ? 'QR' : 'kode'}: yang ditolak akunnya, bukan seminarnya, dengan jalan ke langkah Absen', (tester) async {
        final router = await tolak(tester, qr: qr);
        expect(find.text('Akun admin tidak bisa absen'), findsOneWidget);
        expect(find.text(isi), findsOneWidget);
        expect(find.textContaining('tidak aktif'), findsNothing);
        expect(find.text('Lihat program'), findsNothing);
        expect(find.text('Ke beranda'), findsWidgets);
        await ketuk(tester, _tombol('Buka langkah Absen'));
        expect(router.state.uri.toString(), '/admin/program/$idSeminar?tab=absen');
      });
    }

    testWidgets('peserta, seminar uji, atau program yang memang tidak terbit: kalimatnya tetap', (tester) async {
      for (final (admin, program) in [(false, null), (true, seminarContoh(timpa: {'uji': true})), (true, seminarContoh(timpa: {'status': 'draf'}))]) {
        for (final qr in [true, false]) {
          await tolak(tester, qr: qr, admin: admin, program: program);
          expect(find.text('Program sudah tidak aktif'), findsOneWidget, reason: 'admin $admin, qr $qr, ${program?.status} ${program?.uji}');
          expect(_tombol('Lihat program'), findsOneWidget);
          expect(_tombol('Buka langkah Absen'), findsNothing);
        }
      }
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
          // Akun admin di seminar asli.
          final admin = FakeFungsiBimbel()..aturGalat(Kontrak.callableAbsen, _galat(AlasanAbsen.programTidakAktif));
          await _pasang(tester, lokasi: _lokasiToken, repo: _repo(), fungsi: admin, admin: true, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(_tombol('Buka langkah Absen'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
