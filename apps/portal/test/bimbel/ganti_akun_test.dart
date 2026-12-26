import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_presensi.dart' show CaraHadir;
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart';
import 'package:portal/data/bimbel/providers_kabar.dart';
import 'package:portal/data/bimbel/providers_konsultasi.dart' show seminarKonsultasiSayaProvider;
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/bimbel/banksoal/penyedia_bank.dart' show bankSoalSayaProvider;
import 'package:portal/halaman/bimbel/beranda/halaman_beranda.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_arsip.dart';
import 'package:portal/halaman/bimbel/daftar/halaman_daftar.dart';
import 'package:portal/halaman/bimbel/daftar/halaman_form_daftar.dart';
import 'package:portal/halaman/bimbel/daftar/halaman_program.dart';
import 'package:portal/halaman/bimbel/peserta/halaman_absen.dart';
import 'package:portal/halaman/bimbel/privasi/data_saya_provider.dart' show dataSayaProvider;
import 'package:portal/halaman/siswa/daftar_tryout.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/repo.dart';

import '../halaman/bantu_tryout_siswa.dart' show ujianContoh;
import 'bantu/bantu_seminar.dart';
import 'bantu/fake_fungsi_bimbel.dart';
import 'bantu/fake_repo_bimbel.dart';
import 'bantu/fixture_bimbel.dart';
import 'daftar/bantu_daftar.dart' show aturLayar, penggunaLengkap, pendaftarStatus, programDaftar, siapkanLokal;

// Satu ponsel dipakai bergantian (malam pendaftaran, absen seminar): akun A keluar, lalu akun B masuk di tab yang sama. Selama jawaban
// server untuk B belum datang, dan bila bacaan pertamanya gagal, tidak ada halaman yang menampilkan pendaftaran, kehadiran, atau
// pengerjaan milik A (kerangka-01, A9-t01).

const _a = 'uid-a';
const _b = 'uid-b';
const _pesanGagal = 'Bacaan untuk B gagal.';

/// Selalu objek baru, seperti galat Firestore: tandanya menempel di objek galatnya, jadi galat yang dipakai bersama menutupi provider
/// yang tidak menandai galatnya sendiri.
GalatBimbel _galat() => GalatBimbel(kode: 'unavailable', pesan: _pesanGagal);

/// Pendaftaran A di seminar contoh: diterima dan sudah hadir atau belum.
Pendaftar _ringkas(String programId, {StatusPendaftar status = StatusPendaftar.diterima, bool hadir = false}) =>
    Pendaftar(uid: _a, programId: programId, email: 'a@contoh.id', status: status, data: penggunaLengkap(), peran: 'peserta', sudahHadir: hadir);

/// `Repo` palsu: hanya pendaftaran dan sesi tryout, supaya providernya yang asli ikut diuji (A10-t05).
class _RepoAkun implements Repo {
  _RepoAkun(this.kabarA, this.sesiA);

  final List<Pendaftar> kabarA;
  final List<Sesi> sesiA;
  final StreamController<List<Pendaftar>> kabarB = StreamController<List<Pendaftar>>.broadcast();
  final StreamController<List<Sesi>> sesiB = StreamController<List<Sesi>>.broadcast();

  @override
  Stream<List<Pendaftar>> pantauPendaftaranSaya(String uid) => uid == _a ? Stream.value(kabarA) : kabarB.stream;

  @override
  Stream<List<Sesi>> pantauSesiSaya(String uid) => uid == _a ? Stream.value(sesiA) : sesiB.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Dua akun yang bergantian. Data A terisi; pembacaan milik B ditahan sampai [jawabB] dipanggil.
class _Dunia {
  _Dunia({required this.repo, List<Pendaftar> kabarA = const [], List<Sesi> sesiA = const []}) : _repoAkun = _RepoAkun(kabarA, sesiA);

  final FakeRepoBimbel repo;
  final _RepoAkun _repoAkun;
  final StreamController<User?> _auth = StreamController<User?>.broadcast();
  User? _akun = UserPalsu(_a);

  void jawabB(List<Pendaftar> daftar) => _repoAkun.kabarB.add(daftar);

  /// Semua bacaan pertama milik B di program contoh gagal.
  void gagalB() {
    for (final pid in [idProgramContoh, idSeminar]) {
      repo.gagal(KunciRepo.pendaftarSaya(pid, _b), _galat());
    }
    _repoAkun.kabarB.addError(_galat());
    _repoAkun.sesiB.addError(_galat());
  }

  void keluar() => _auth.add(_akun = null);
  void masuk(String uid) => _auth.add(_akun = UserPalsu(uid));

  late final overrides = [
    for (final o in overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), akun: false, sekarang: sekarangSeminar)) o,
    authProvider.overrideWith((ref) async* {
      yield _akun;
      yield* _auth.stream;
    }),
    penggunaProvider.overrideWith((ref) => Stream<Pengguna?>.value(penggunaLengkap())),
    repoProvider.overrideWithValue(_repoAkun),
    ujianTerbitProvider.overrideWith((ref) => Stream.value([ujianContoh])),
  ];
}

Future<GoRouter> _pasang(WidgetTester tester, _Dunia dunia) async {
  aturLayar(tester, 390, 844);
  addTearDown(dunia.repo.tutup);
  final router = GoRouter(
    initialLocation: '/lain',
    routes: [
      GoRoute(path: '/lain', builder: (_, _) => const Scaffold(body: Text('Halaman masuk palsu'))),
      GoRoute(path: '/program/:id', builder: (_, s) => HalamanProgram(programId: s.pathParameters['id']!)),
      GoRoute(path: '/program/:id/daftar/:peran', builder: (_, s) => HalamanFormDaftar(programId: s.pathParameters['id']!, peran: s.pathParameters['peran']!)),
      GoRoute(path: '/arsip/:id', builder: (_, s) => HalamanArsipProgram(programId: s.pathParameters['id']!, isi: IsiArsip.peringkat)),
      GoRoute(path: '/daftar', builder: (_, _) => const HalamanDaftar()),
      GoRoute(path: '/absen', builder: (_, s) => HalamanAbsen(programId: s.uri.queryParameters['p'])),
      GoRoute(path: '/ujian', builder: (_, _) => const Scaffold(body: HalamanDaftarTryout())),
      GoRoute(path: '/beranda', builder: (_, _) => const Scaffold(body: HalamanBeranda())),
    ],
  );
  addTearDown(router.dispose);
  // Tanpa percobaan ulang otomatis, seperti di main.dart.
  await tester.pumpWidget(ProviderScope(retry: (_, _) => null, overrides: dunia.overrides, child: MaterialApp.router(routerConfig: router)));
  await tester.pumpAndSettle();
  return router;
}

/// Buka [lokasi] sebagai A, keluar, lalu buka lagi sebagai B yang jawabannya belum datang, lalu gagal. [milikA] harus tampil bagi A
/// saja, juga sesudah B menekan "Coba lagi" yang gagal lagi.
Future<void> _bergantian(WidgetTester tester, _Dunia dunia, String lokasi, Finder milikA, {bool gagal = true}) async {
  final router = await _pasang(tester, dunia);
  router.go(lokasi);
  await tester.pumpAndSettle();
  expect(milikA, findsWidgets, reason: 'syarat tes: A melihat miliknya sendiri');

  router.go('/lain');
  await tester.pumpAndSettle();
  dunia.keluar();
  await tester.pump();
  dunia.masuk(_b);
  await tester.pump();
  router.go(lokasi);
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    expect(milikA, findsNothing, reason: 'gambar ke-${i + 1} untuk B memuat data milik A');
  }
  if (!gagal) return;
  dunia.gagalB();
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    expect(milikA, findsNothing, reason: 'sesudah bacaan untuk B gagal, data milik A tampil');
  }
  final ulang = find.text('Coba lagi');
  if (ulang.evaluate().isEmpty) return;
  await tester.ensureVisible(ulang.first);
  await tester.tap(ulang.first);
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    expect(milikA, findsNothing, reason: 'selama dicoba lagi, data milik A tampil');
  }
}

FakeRepoBimbel _repo({PendaftarProgram? bimbel, PendaftarProgram? seminar, ProgramBimbel? program}) {
  final p = program ?? programDaftar();
  final s = seminarContoh();
  return FakeRepoBimbel()
    ..isiProgramTerbit([p, s])
    ..isiProgram(p.id, p)
    ..isiProgram(s.id, s)
    ..isiPendaftarSaya(p.id, _a, bimbel)
    ..isiPendaftarSaya(s.id, _a, seminar)
    ..isiKeanggotaan(_a, null)
    ..isiKeanggotaan(_b, null);
}

void main() {
  setUpAll(siapkanLokal);

  testWidgets('halaman program bimbel: status dan catatan panitia akun sebelumnya tidak tampil', (tester) async {
    final dunia = _Dunia(repo: _repo(bimbel: pendaftarStatus('ditolak', catatan: 'Catatan untuk A saja')));
    await _bergantian(tester, dunia, '/program/$idProgramContoh', find.textContaining('Catatan untuk A saja'));
  });

  testWidgets('halaman seminar: B tidak terbaca sudah terdaftar', (tester) async {
    final dunia = _Dunia(repo: _repo(seminar: pendaftarSeminar(uid: _a, nama: 'Akun A')));
    await _bergantian(tester, dunia, '/program/$idSeminar', find.textContaining('Kamu sudah terdaftar'));
    expect(find.text('Daftar sekarang'), findsWidgets);
  });

  testWidgets('beranda pendaftar: kartu bimbel dan baris seminar menunggu jawaban untuk B', (tester) async {
    final dunia = _Dunia(
      repo: _repo(bimbel: pendaftarStatus('ditolak', catatan: 'Catatan untuk A saja'), seminar: pendaftarSeminar(uid: _a, nama: 'Akun A')),
      kabarA: [_ringkas(idProgramContoh, status: StatusPendaftar.ditolak), _ringkas(idSeminar)],
    );
    await _bergantian(tester, dunia, '/daftar', find.textContaining(RegExp('Catatan untuk A saja|^Diterima\$')), gagal: false);
    dunia.jawabB([_ringkas(idSeminar)]);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('seminar-$idSeminar')), findsOneWidget, reason: 'sesudah dijawab, milik B sendiri tampil');
  });

  // Satu per satu: kartu bimbel dan baris seminar dibaca dari provider yang berbeda.
  for (final (bagian, milikA) in [('kartu bimbel', find.textContaining('Catatan untuk A saja')), ('baris seminar', find.text(StatusPendaftar.diterima.label))]) {
    testWidgets('beranda pendaftar, $bagian: bacaan pertama untuk B gagal (A9-t01)', (tester) async {
      final dunia = _Dunia(
        repo: _repo(bimbel: pendaftarStatus('ditolak', catatan: 'Catatan untuk A saja'), seminar: pendaftarSeminar(uid: _a, nama: 'Akun A')),
        kabarA: [_ringkas(idProgramContoh, status: StatusPendaftar.ditolak), _ringkas(idSeminar)],
      );
      await _bergantian(tester, dunia, '/daftar', milikA);
    });
  }

  testWidgets('akun yang sama: status pendaftaran tetap tampil bila pendengarnya putus dan Coba lagi gagal lagi (A10-t04)', (tester) async {
    final dunia = _Dunia(repo: _repo(bimbel: pendaftarStatus('ditolak', catatan: 'Catatan untuk A saja')));
    final router = await _pasang(tester, dunia);
    router.go('/daftar');
    await tester.pumpAndSettle();
    dunia.repo.gagal(KunciRepo.pendaftarSaya(idProgramContoh, _a), _galat());
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      expect(find.text('Status pendaftaranmu belum bisa dimuat.'), findsOneWidget);
      expect(find.textContaining('Catatan untuk A saja'), findsOneWidget, reason: 'sesudah $i kali Coba lagi');
      expect(find.text('Coba lagi'), findsOneWidget);
      await tester.ensureVisible(find.text('Coba lagi'));
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('Catatan untuk A saja'), findsOneWidget);
  });

  testWidgets('formulir pendaftaran: hasil dan catatan untuk A tidak dipakai untuk B (A9-t01)', (tester) async {
    final dunia = _Dunia(repo: _repo(bimbel: pendaftarStatus('ditolak', catatan: 'Catatan untuk A saja')));
    await _bergantian(tester, dunia, '/program/$idProgramContoh/daftar/peserta', find.textContaining('Catatan untuk A saja'));
    expect(find.text(_pesanGagal), findsOneWidget);
  });

  testWidgets('absen seminar: kehadiran A tidak tampil sebagai kehadiran B', (tester) async {
    final hadir = pendaftarSeminar(uid: _a, nama: 'Akun A', hadir: (waktu: DateTime.utc(2027, 3, 6, 1, 5), cara: CaraHadir.qr));
    final dunia = _Dunia(repo: _repo(seminar: hadir), kabarA: [_ringkas(idSeminar, hadir: true)]);
    await _bergantian(tester, dunia, '/absen?p=$idSeminar', find.textContaining(RegExp('sudah tercatat|sudah absen', caseSensitive: false)));
  });

  testWidgets('beranda pendaftar yang menunggu: catatan panitia untuk A tidak terbaca oleh B di program yang sama', (tester) async {
    Keanggotaan menunggu(String uid) => Keanggotaan(uid: uid, programId: idProgramContoh, peran: PeranProgram.peserta, status: StatusPendaftar.menunggu);
    final repo = _repo(bimbel: pendaftarStatus('menunggu', catatan: 'Catatan untuk A saja'))
      ..isiKeanggotaan(_a, menunggu(_a))
      ..isiKeanggotaan(_b, menunggu(_b));
    await _bergantian(tester, _Dunia(repo: repo), '/beranda', find.textContaining('Catatan untuk A saja'));
  });

  testWidgets('daftar tryout: pengerjaan A tidak tampil sebagai milik B', (tester) async {
    final selesai = Sesi(id: 'u1_$_a', uid: _a, ujianId: ujianContoh.id, nama: 'Akun A', sekolah: '', selesai: true, subtesSelesai: const ['pu'], hasil: const {});
    await _bergantian(tester, _Dunia(repo: _repo(), sesiA: [selesai]), '/ujian', find.text('Selesai dikerjakan'));
  });

  test('daftar yang diturunkan dari pendaftaran sendiri memuat lagi untuk akun berikutnya', () async {
    final seminar = seminarContoh(timpa: {'konsultasi': true});
    final repo = _repo()..isiProgramTerbit([seminar]);
    final dunia = _Dunia(repo: repo, kabarA: [_ringkas(idSeminar)]);
    addTearDown(repo.tutup);
    final c = ProviderContainer(overrides: dunia.overrides);
    addTearDown(c.dispose);
    Future<void> tunggu() async {
      for (var i = 0; i < 8; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    // Seperti router: status masuk selalu dipantau, data milik akunnya hanya selama layarnya terbuka.
    c.listen(uidAktifProvider, (_, _) {});
    for (final p in [programTerbitBimbelProvider, pendaftaranKabarSayaProvider]) {
      final s = c.listen(p, (_, _) {});
      await tunggu();
      s.close();
    }
    expect(c.read(seminarKonsultasiSayaProvider).value?.id, idSeminar, reason: 'syarat tes');
    expect(c.read(anggotaKabarSayaProvider).value, hasLength(1), reason: 'syarat tes');

    dunia.keluar();
    dunia.masuk(_b);
    await tunggu();
    expect(c.read(seminarKonsultasiSayaProvider).value, isNull);
    expect(c.read(seminarKonsultasiSayaProvider).isLoading, isTrue);
    expect(c.read(anggotaKabarSayaProvider).hasValue, isFalse, reason: 'kabar program A tidak dibuka untuk B');
  });

  test('Data saya: soal bank tentor A tidak dihitung sebagai milik B, selama dimuat dan sesudah gagal (A9-t03)', () async {
    final repo = _repo()..isiBankSoalSaya(_a, [soalBankContoh()]);
    final dunia = _Dunia(repo: repo);
    addTearDown(repo.tutup);
    final c = ProviderContainer(overrides: dunia.overrides);
    addTearDown(c.dispose);
    Future<void> tunggu() async {
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    c.listen(dataSayaProvider, (_, _) {});
    await tunggu();
    expect(c.read(dataSayaProvider).soalBank.value, hasLength(1), reason: 'syarat tes');

    dunia.keluar();
    await tunggu();
    dunia.masuk(_b);
    await tunggu();
    expect(c.read(dataSayaProvider).soalBank.hasValue, isFalse);
    expect(c.read(dataSayaProvider).soalBank.isLoading, isTrue);

    repo.gagal(KunciRepo.bankSoalSaya(_b), _galat());
    await tunggu();
    expect(c.read(dataSayaProvider).soalBank.hasError, isTrue);
    expect(c.read(dataSayaProvider).soalBank.hasValue, isFalse);
  });

  test('akun yang sama: isi yang sudah terbaca tetap ada bila pendengarnya putus di tengah jalan', () async {
    final repo = _repo()..isiBankSoalSaya(_a, [soalBankContoh()]);
    final dunia = _Dunia(repo: repo);
    addTearDown(repo.tutup);
    final c = ProviderContainer(overrides: dunia.overrides);
    addTearDown(c.dispose);
    c.listen(dataSayaProvider, (_, _) {});
    await pumpEventQueue();
    repo.gagal(KunciRepo.bankSoalSaya(_a), _galat());
    await pumpEventQueue();
    expect(c.read(dataSayaProvider).soalBank.hasError, isTrue);
    expect(c.read(dataSayaProvider).soalBank.value, hasLength(1));
    // Coba lagi yang gagal juga: isinya tetap milik akun yang sama (A10-t04).
    c.invalidate(bankSoalSayaProvider);
    await pumpEventQueue();
    expect(c.read(dataSayaProvider).soalBank.hasError, isTrue);
    expect(c.read(dataSayaProvider).soalBank.value, hasLength(1));
  });
}
