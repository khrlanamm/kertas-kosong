import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/auth/masuk.dart';
import 'package:portal/halaman/bimbel/admin/editor_program.dart';
import 'package:portal/halaman/bimbel/banksoal/halaman_editor_soal_saya.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_pertemuan.dart';
import 'package:portal/halaman/bimbel/tentor/form_materi.dart';
import 'package:portal/halaman/bimbel/tentor/halaman_kelola_materi.dart';
import 'package:portal/halaman/siswa/pengerjaan.dart';
import 'package:portal/halaman/siswa/profil.dart';
import 'package:portal/layanan/auth.dart';
import 'package:portal/layanan/bimbel/tulis_bank.dart';
import 'package:portal/layanan/bimbel/tulis_materi.dart';
import 'package:portal/layanan/fungsi.dart';
import 'package:portal/layanan/repo.dart';
import 'package:portal/rute.dart';
import 'package:portal/rute_bimbel/rute_path.dart';
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart';

import 'admin/bantu_langkah.dart' show fungsiEditor;
import 'banksoal/bantu_bank.dart';
import 'bantu/fake_fungsi_bimbel.dart';
import 'bantu/fake_repo_bimbel.dart';
import 'bantu/fixture_bimbel.dart';
import 'rute/bantu_rute.dart';
import 'tentor/bantu_tentor.dart' as tentor;

// Penjaga perubahan belum disimpan di tingkat rute (GoRoute.onExit), diuji dengan router aplikasi yang nyata (`ruteProvider`,
// termasuk pengalihan gerbangnya). PopScope di editor hanya menangani tombol kembali; yang diuji di sini jalur lain: `go()`,
// Back peramban (informasi rute yang didorong mesin web), dan pengalihan gerbang saat keluar akun.

const _judulDialog = 'Buang perubahan?';
const _editorBaru = '/soal-saya/baru';

class _LayananAuthPalsu implements LayananAuth {
  _LayananAuthPalsu(this._dunia);

  final _Dunia _dunia;

  @override
  User? get pengguna => _dunia.akun;

  @override
  bool get baruKeluar => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Firestore memberi tahu pendengarnya begitu tulisan tercatat di perangkat, lalu sekali lagi sesudah server menjawab. Cuplikan
/// kedua bisa datang tepat sesudah `simpanProfil` selesai.
class _RepoPalsu implements Repo {
  _RepoPalsu(this._dunia);

  final _Dunia _dunia;
  final List<Pengguna> disimpan = [];

  @override
  Future<void> simpanProfil(Pengguna p, {required bool baru}) async {
    disimpan.add(p);
    void cuplikan() => _dunia.ubahProfil(Pengguna.dariMap(p.uid, {...p.keSimpan(), 'email': p.email, 'adaFoto': true}));
    cuplikan();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    Timer.run(cuplikan);
  }

  @override
  Stream<DateTime?> pantauBatas(String ujianId, String uid, String subtesId) => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Satu subtes berisi satu soal, masih satu jam.
class _FungsiTryout implements LayananFungsi {
  @override
  Future<DataPengerjaan> mulaiSubtes(String ujianId, String subtesId) async => DataPengerjaan(
    status: 'baru',
    sekarang: DateTime.now(),
    batas: DateTime.now().add(const Duration(hours: 1)),
    namaSubtes: 'Penalaran Umum',
    soal: const [
      SoalPeserta(id: 's1', tipe: TipeSoal.pg, teks: 'Soal nomor 1', opsi: [Opsi('A', 'Ya'), Opsi('B', 'Tidak')]),
    ],
    stimulus: const {},
    jawaban: const {},
    ragu: const {},
    pengawasan: false,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Dunia {
  final FakeRepoBimbel repo = FakeRepoBimbel()..isiProgramTerbit(const []);
  // Editor program memanggil `kesiapan` saat dibuka; fungsi palsu ketat menolak callable yang belum diprogram.
  final FakeFungsiBimbel fungsi = fungsiEditor();
  final FakeTulisBank tulis = FakeTulisBank();
  late final _RepoPalsu repoLama = _RepoPalsu(this);
  final StreamController<User?> _auth = StreamController<User?>.broadcast();
  final StreamController<Pengguna?> _profil = StreamController<Pengguna?>.broadcast();
  User? akun;
  Pengguna? profil;

  Stream<Pengguna?> pantauProfil() async* {
    yield profil;
    yield* _profil.stream;
  }

  void ubahProfil(Pengguna p) {
    profil = p;
    _profil.add(p);
  }

  void keluar() {
    akun = null;
    _auth.add(null);
  }
}

Keanggotaan _tentor() => Keanggotaan(
  uid: uidTentorContoh,
  programId: idProgramContoh,
  peran: PeranProgram.tentor,
  status: StatusPendaftar.diterima,
  mapel: const ['pk'],
  nama: 'Budi Contoh',
);

/// Pasang aplikasi dengan `ruteProvider` sebagai tentor (bawaan) atau admin, lalu buka [awal].
Future<_Dunia> _mulai(WidgetTester tester, {bool admin = false, String? awal, List<Override> tambahan = const []}) async {
  final dunia = _Dunia();
  addTearDown(dunia.repo.tutup);
  addTearDown(dunia._auth.close);
  addTearDown(dunia._profil.close);
  final uid = admin ? uidAdminContoh : uidTentorContoh;
  dunia
    ..akun = UserPalsu(uid)
    ..profil = penggunaContoh(admin: admin, uid: uid, nama: 'Budi Contoh');
  if (admin) {
    dunia.repo
      ..isiKeanggotaan(uid, null)
      ..isiProgramAdmin([programContoh()])
      ..isiProgram(idProgramContoh, programContoh())
      ..isiPertemuan(idProgramContoh, [])
      ..isiSlot(idProgramContoh, [])
      ..isiPendaftarProgram(idProgramContoh, [])
      ..isiMeet(idProgramContoh, []);
  } else {
    final a = _tentor();
    dunia.repo
      ..isiKeanggotaan(uid, a)
      ..isiProgram(idProgramContoh, programContoh());
    isiKosongAnggota(dunia.repo, a);
  }
  aturLayar(tester, 390, 844);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (jumlah, galat) => null,
      overrides: [
        ...overrideBimbel(repo: dunia.repo, fungsi: dunia.fungsi, akun: false, sekarang: waktuAktif),
        authProvider.overrideWith((ref) async* {
          yield dunia.akun;
          yield* dunia._auth.stream;
        }),
        penggunaProvider.overrideWith((ref) {
          final u = ref.watch(authProvider).value;
          return u == null ? Stream<Pengguna?>.value(null) : dunia.pantauProfil();
        }),
        layananAuthProvider.overrideWithValue(_LayananAuthPalsu(dunia)),
        repoProvider.overrideWithValue(dunia.repoLama),
        tulisBankProvider.overrideWithValue(dunia.tulis),
        ...tambahan,
      ],
      child: Consumer(builder: (context, ref, _) => MaterialApp.router(routerConfig: ref.watch(ruteProvider))),
    ),
  );
  await tester.pumpAndSettle();
  if (awal != null) await _ke(tester, awal);
  return dunia;
}

ProviderContainer _wadah(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

GoRouter _router(WidgetTester tester) => _wadah(tester).read(ruteProvider);

String _lokasi(WidgetTester tester) => _router(tester).state.uri.toString();

bool _adaTanda(WidgetTester tester) => _wadah(tester).read(suntinganBelumDisimpanProvider).ada;

Future<void> _ke(WidgetTester tester, String lokasi) async {
  _router(tester).go(lokasi);
  await tester.pumpAndSettle();
}

/// Tiru Back peramban: mesin web mendorong informasi rute baru (bukan popRoute), lalu go_router memprosesnya.
Future<void> _backPeramban(WidgetTester tester, String lokasi) async {
  await _router(tester).routeInformationProvider.didPushRouteInformation(RouteInformation(uri: Uri.parse(lokasi)));
  await tester.pumpAndSettle();
}

/// Buka [lokasi] di atas halaman yang sedang tampil, seperti `context.push` di menu akun dan daftar.
Future<void> _dorong(WidgetTester tester, String lokasi) async {
  unawaited(_router(tester).push(lokasi));
  await tester.pumpAndSettle();
}

/// Entri riwayat peramban halaman yang sedang tampil. `state`-nya memuat halaman hasil push, jadi [_keEntri] meniru Back dan
/// Forward lebih tepat daripada [_backPeramban], yang hanya membawa alamat.
RouteInformation _entri(WidgetTester tester) => _router(tester).routeInformationProvider.value;

Future<void> _keEntri(WidgetTester tester, RouteInformation entri) async {
  await _router(tester).routeInformationProvider.didPushRouteInformation(entri);
  await tester.pumpAndSettle();
}

Future<void> _ubahInstagram(WidgetTester tester, String isi) async {
  final kolom = find.byKey(const ValueKey('profil-instagram'));
  await tester.ensureVisible(kolom);
  await tester.enterText(kolom, isi);
  await tester.pumpAndSettle();
}

Future<void> _simpanProfil(WidgetTester tester) => ketuk(tester, find.byKey(const ValueKey('tombol-simpan-profil')));

Future<void> _ubahSoal(WidgetTester tester, [String teks = 'Berapakah 3 + 4?']) async {
  await isiKolom(tester, 'Pertanyaan', teks);
  await tester.pumpAndSettle();
}

/// Tekan [tombol] di dialog paling atas: dialog berisian di bawah pertanyaannya bisa punya tombol bernama sama.
Future<void> _jawab(WidgetTester tester, String tombol) async {
  await tester.tap(find.widgetWithText(tombol == 'Batal' ? TextButton : FilledButton, tombol).last);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('PenandaSuntingan: lingkup rute', () {
    test('tanda tanpa lingkup berlaku di rute mana pun (perilaku lama)', () {
      final p = PenandaSuntingan();
      final editor = Object();
      expect(p.ada, isFalse);
      expect(p.adaDi('/admin/program/p1'), isFalse);
      p.atur(editor, true);
      expect(p.ada, isTrue);
      expect(p.adaDi('/admin/program/p1'), isTrue);
      expect(p.adaDi('/admin/ujian/u1'), isTrue);
      p.atur(editor, false);
      expect(p.ada, isFalse);
      expect(p.adaDi('/admin/program/p1'), isFalse);
    });

    test('tanda berlingkup hanya berlaku di rute itu', () {
      final p = PenandaSuntingan();
      final pengaturan = Object();
      final soal = Object();
      p.atur(pengaturan, true, lingkup: '/admin/ujian/u1');
      expect(p.adaDi('/admin/ujian/u1'), isTrue);
      expect(p.adaDi('/admin/ujian/u1/soal/s1'), isFalse, reason: 'rute anak tidak bertanya atas suntingan induknya');
      expect(p.adaDi('/admin/ujian/u2'), isFalse);

      p.atur(soal, true, lingkup: '/admin/ujian/u1/soal/s1');
      expect(p.adaDi('/admin/ujian/u1/soal/s1'), isTrue);
      expect(p.adaDi('/admin/ujian/u1'), isTrue);

      p.lepas(pengaturan);
      expect(p.adaDi('/admin/ujian/u1'), isFalse, reason: 'rute induk tidak bertanya atas suntingan editor soal');
      expect(p.adaDi('/admin/ujian/u1/soal/s1'), isTrue);
      expect(p.ada, isTrue);

      p.atur(soal, false, lingkup: '/admin/ujian/u1/soal/s1');
      expect(p.ada, isFalse);
    });

    test('lapor ulang memperbarui lingkup pemilik yang sama', () {
      final p = PenandaSuntingan();
      final editor = Object();
      p.atur(editor, true, lingkup: '/admin/ujian/u1');
      p.atur(editor, true);
      expect(p.adaDi('/admin/kabar'), isTrue);
      p.atur(editor, true, lingkup: '/admin/ujian/u1');
      expect(p.adaDi('/admin/kabar'), isFalse);
    });
  });

  group('editor soal tentor', () {
    testWidgets('go() dengan perubahan: dialog; Batal membatalkan navigasi, Buang melanjutkan', (tester) async {
      await _mulai(tester, awal: _editorBaru);
      expect(_adaTanda(tester), isFalse);
      await _ubahSoal(tester);
      expect(_adaTanda(tester), isTrue);

      await _ke(tester, '/soal-saya');
      expect(find.text(_judulDialog), findsOneWidget);
      expect(_lokasi(tester), _editorBaru);

      await _jawab(tester, 'Batal');
      expect(find.text(_judulDialog), findsNothing);
      expect(_lokasi(tester), _editorBaru);
      expect(find.byType(HalamanEditorSoalSaya), findsOneWidget);
      expect(find.text('Berapakah 3 + 4?'), findsWidgets, reason: 'isi editor tidak hilang');
      expect(_adaTanda(tester), isTrue);

      await _ke(tester, '/soal-saya');
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Buang');
      expect(find.text(_judulDialog), findsNothing);
      expect(_lokasi(tester), '/soal-saya');
      expect(find.byType(HalamanEditorSoalSaya), findsNothing);
      expect(_adaTanda(tester), isFalse, reason: 'editor yang ditutup melepas tandanya');
    });

    testWidgets('tanpa perubahan: tidak ada dialog', (tester) async {
      await _mulai(tester, awal: _editorBaru);
      await _ke(tester, '/soal-saya');
      expect(find.text(_judulDialog), findsNothing);
      expect(_lokasi(tester), '/soal-saya');
    });

    testWidgets('setelah simpan: tanda bersih dan pindah tanpa dialog', (tester) async {
      final dunia = await _mulai(tester, awal: _editorBaru);
      await _ubahSoal(tester);
      expect(_adaTanda(tester), isTrue);
      await ketuk(tester, tombolBank('Simpan draf'));
      expect(dunia.tulis.tulisan, hasLength(1));
      expect(find.text(_judulDialog), findsNothing);
      expect(_lokasi(tester), '/soal-saya');
      expect(_adaTanda(tester), isFalse);
    });

    testWidgets('simpan gagal: tanda tetap ada dan navigasi masih ditahan', (tester) async {
      final dunia = await _mulai(tester, awal: _editorBaru);
      dunia.tulis.galat = FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
      await _ubahSoal(tester);
      await ketuk(tester, tombolBank('Simpan draf'));
      expect(_lokasi(tester), _editorBaru);
      expect(_adaTanda(tester), isTrue);
      await _ke(tester, '/beranda');
      expect(find.text(_judulDialog), findsOneWidget);
    });

    testWidgets('Back peramban: dialog; Batal tetap di editor, Buang kembali ke daftar', (tester) async {
      await _mulai(tester, awal: '/soal-saya');
      await _ke(tester, _editorBaru);
      await _ubahSoal(tester);

      await _backPeramban(tester, '/soal-saya');
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Batal');
      expect(_lokasi(tester), _editorBaru);
      expect(find.byType(HalamanEditorSoalSaya), findsOneWidget);
      expect(find.text('Berapakah 3 + 4?'), findsWidgets);
      expect(_router(tester).routeInformationProvider.value.uri.toString(), _editorBaru, reason: 'alamat dikembalikan ke editor');

      await _backPeramban(tester, '/soal-saya');
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Buang');
      expect(_lokasi(tester), '/soal-saya');
      expect(find.byType(HalamanEditorSoalSaya), findsNothing);
    });

    testWidgets('Back peramban dua kali: dialog tidak bertumpuk', (tester) async {
      await _mulai(tester, awal: _editorBaru);
      await _ubahSoal(tester);
      await _backPeramban(tester, '/soal-saya');
      await _backPeramban(tester, '/beranda');
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Batal');
      expect(find.text(_judulDialog), findsNothing);
      expect(_lokasi(tester), _editorBaru);
    });

    testWidgets('tombol kembali bilah atas: satu dialog saja', (tester) async {
      await _mulai(tester, awal: _editorBaru);
      await _ubahSoal(tester);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Buang');
      expect(find.text(_judulDialog), findsNothing, reason: 'penjaga rute tidak bertanya lagi');
      expect(_lokasi(tester), '/soal-saya');
      expect(_adaTanda(tester), isFalse);
    });

    testWidgets('tombol kembali bilah atas lalu Batal: tetap di editor dan penjaga rute masih aktif', (tester) async {
      await _mulai(tester, awal: _editorBaru);
      await _ubahSoal(tester);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await _jawab(tester, 'Batal');
      expect(_lokasi(tester), _editorBaru);
      expect(_adaTanda(tester), isTrue);
    });
  });

  group('pengalihan gerbang', () {
    testWidgets('keluar akun dengan perubahan: langsung ke /masuk tanpa dialog', (tester) async {
      final dunia = await _mulai(tester, awal: _editorBaru);
      await _ubahSoal(tester);
      dunia.keluar();
      await tester.pumpAndSettle();
      expect(find.text(_judulDialog), findsNothing);
      expect(_router(tester).state.uri.path, '/masuk');
      expect(find.byType(HalamanMasuk), findsOneWidget);
      expect(_adaTanda(tester), isFalse);
    });

    testWidgets('keluar akun saat dialog terbuka: dialog ikut tertutup dan tidak macet', (tester) async {
      final dunia = await _mulai(tester, awal: _editorBaru);
      await _ubahSoal(tester);
      await _ke(tester, '/soal-saya');
      expect(find.text(_judulDialog), findsOneWidget);
      dunia.keluar();
      await tester.pumpAndSettle();
      expect(_router(tester).state.uri.path, '/masuk');
      expect(find.byType(HalamanMasuk), findsOneWidget);
      expect(find.text(_judulDialog), findsNothing);
    });
  });

  // Entri halaman yang dibuka dengan `go()` selalu sama, tetapi entri halaman hasil `push` dibuat ulang go_router setiap router
  // disegarkan dan setiap Back atau Forward peramban. Dulu `onExit`-nya ikut dipanggil walau halamannya tidak ke mana-mana.
  group('halaman hasil push', () {
    /// Editor soal di atas Soal saya, seperti tombol "Soal baru", dengan suntingan yang belum disimpan.
    Future<_Dunia> bukaEditor(WidgetTester tester) async {
      final dunia = await _mulai(tester, awal: '/soal-saya');
      await _dorong(tester, _editorBaru);
      await _ubahSoal(tester);
      expect(_adaTanda(tester), isTrue);
      return dunia;
    }

    void editorUtuh(WidgetTester tester) {
      expect(find.text(_judulDialog), findsNothing);
      expect(_lokasi(tester), _editorBaru);
      expect(find.byType(HalamanEditorSoalSaya), findsOneWidget);
      expect(find.text('Berapakah 3 + 4?'), findsWidgets, reason: 'isi editor tidak hilang');
      expect(_adaTanda(tester), isTrue);
    }

    testWidgets('dokumen program, keanggotaan, atau profil berubah: editor tidak terganggu', (tester) async {
      final dunia = await bukaEditor(tester);
      dunia.repo.isiProgram(idProgramContoh, programContohKonsultasi());
      await tester.pumpAndSettle();
      editorUtuh(tester);
      dunia.repo.isiKeanggotaan(uidTentorContoh, _tentor());
      await tester.pumpAndSettle();
      editorUtuh(tester);
      dunia.ubahProfil(penggunaContoh(uid: uidTentorContoh, nama: 'Budi Contoh Baru'));
      await tester.pumpAndSettle();
      editorUtuh(tester);
    });

    testWidgets('dokumen program berubah di tengah subtes: tidak ada "Tinggalkan pengerjaan?"; Back peramban tetap bertanya', (tester) async {
      const judul = 'Tinggalkan pengerjaan?';
      const lokasi = '/ujian/u1/kerjakan/pu';
      final dunia = await _mulai(
        tester,
        awal: '/soal-saya',
        tambahan: [
          fungsiProvider.overrideWithValue(_FungsiTryout()),
          ujianProvider.overrideWith((ref, id) => Stream<Ujian?>.value(null)),
        ],
      );
      final sebelum = _entri(tester);
      await _dorong(tester, lokasi);
      expect(find.byType(HalamanPengerjaan), findsOneWidget);
      expect(_wadah(tester).read(pengerjaanBerjalanProvider).ada, isTrue);

      dunia.repo.isiProgram(idProgramContoh, programContohKonsultasi());
      await tester.pumpAndSettle();
      expect(find.text(judul), findsNothing);
      expect(_lokasi(tester), lokasi);

      await _keEntri(tester, sebelum);
      expect(find.text(judul), findsOneWidget);
      await _jawab(tester, 'Batal');
      expect(_lokasi(tester), lokasi);
    });

    testWidgets('Back dan Forward peramban di antara halaman yang tetap terbuka: tanpa dialog; meninggalkannya tetap bertanya', (tester) async {
      await _mulai(tester, awal: '/soal-saya');
      final diDaftar = _entri(tester);
      await _dorong(tester, _editorBaru);
      await _ubahSoal(tester);
      final diEditor = _entri(tester);
      await _dorong(tester, '/sertifikat');
      final diSertifikat = _entri(tester);

      await _keEntri(tester, diEditor);
      editorUtuh(tester);

      await _keEntri(tester, diSertifikat);
      expect(find.text(_judulDialog), findsNothing);
      expect(_lokasi(tester), '/sertifikat');

      await _keEntri(tester, diEditor);
      editorUtuh(tester);

      await _keEntri(tester, diDaftar);
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Batal');
      editorUtuh(tester);
    });

    testWidgets('dua langkah Back sekaligus dari halaman di atasnya: editor yang ikut tertutup tetap bertanya', (tester) async {
      await _mulai(tester, awal: '/soal-saya');
      final diDaftar = _entri(tester);
      await _dorong(tester, _editorBaru);
      await _ubahSoal(tester);
      await _dorong(tester, '/sertifikat');

      await _keEntri(tester, diDaftar);
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Buang');
      expect(_lokasi(tester), '/soal-saya');
      expect(_adaTanda(tester), isFalse);
    });

    testWidgets('pop() dari kode tetap bertanya: riwayat peramban masih memuat halaman yang ditutup', (tester) async {
      await bukaEditor(tester);
      _router(tester).pop();
      await tester.pumpAndSettle();
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Batal');
      editorUtuh(tester);

      _router(tester).pop();
      await tester.pumpAndSettle();
      await _jawab(tester, 'Buang');
      expect(_lokasi(tester), '/soal-saya');
    });

    testWidgets('gerbang menutup halaman dasarnya: halaman di atasnya tetap bertanya', (tester) async {
      final dunia = await _mulai(tester, awal: '/soal-saya');
      dunia.fungsi.atur(Kontrak.callableAmbilFoto, const {'ada': false}, aksi: Kontrak.aksiAmbilFotoAkun);
      await _dorong(tester, Rute.profil);
      await _ubahInstagram(tester, 'akun.baru');
      // Dikeluarkan dari program: /soal-saya di bawah Profil tidak boleh dibuka lagi, jadi Profil ikut tertutup.
      dunia.repo.isiKeanggotaan(uidTentorContoh, null);
      await tester.pumpAndSettle();
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Buang');
      expect(_lokasi(tester), Rute.daftar);
    });

    group('Profil', () {
      Future<_Dunia> bukaProfil(WidgetTester tester, String lokasi) async {
        final dunia = await _mulai(tester, awal: '/soal-saya');
        dunia.fungsi.atur(Kontrak.callableAmbilFoto, const {'ada': false}, aksi: Kontrak.aksiAmbilFotoAkun);
        await _dorong(tester, lokasi);
        return dunia;
      }

      testWidgets('Simpan perubahan dari menu akun: "Profil tersimpan." saja, tanpa "Buang perubahan?"', (tester) async {
        final dunia = await bukaProfil(tester, Rute.profil);
        await _ubahInstagram(tester, 'akun.baru');
        expect(_adaTanda(tester), isTrue);
        await _simpanProfil(tester);
        expect(dunia.repoLama.disimpan.single.instagram, 'akun.baru');
        expect(find.text('Profil tersimpan.'), findsOneWidget);
        expect(find.text(_judulDialog), findsNothing);
        expect(_lokasi(tester), Rute.profil);
        expect(_adaTanda(tester), isFalse);
      });

      testWidgets('dibuka dari formulir: sesudah disimpan kembali ke formulir dan tidak muncul lagi, dengan atau tanpa perubahan', (tester) async {
        for (final isi in ['akun.baru', null]) {
          final dunia = await bukaProfil(tester, Rute.profilKe('/soal-saya'));
          if (isi != null) await _ubahInstagram(tester, isi);
          await _simpanProfil(tester);
          expect(dunia.repoLama.disimpan, hasLength(1), reason: '$isi');
          expect(find.text(_judulDialog), findsNothing, reason: '$isi');
          expect(find.byType(HalamanProfil), findsNothing, reason: '$isi');
          expect(_lokasi(tester), '/soal-saya', reason: '$isi');
        }
      });
    });
  });

  // Isian dialog di atas halaman: dulu hanya tombol Batal dialognya yang bertanya, dan Back peramban membuang tulisannya.
  group('Kelola materi tentor', () {
    const materi = '/pertemuan/$idProgramContoh/A_pk_1/materi';

    /// Jadwal, Beranda, lalu Kelola materi pertemuan pertama, seperti tentor membukanya. `beranda` = entri riwayat Beranda.
    Future<({_Dunia dunia, tentor.PenyimpanPalsu penyimpan, RouteInformation beranda})> buka(WidgetTester tester) async {
      final penyimpan = tentor.PenyimpanPalsu();
      final dunia = await _mulai(tester, awal: Rute.jadwal, tambahan: [tulisMateriProvider.overrideWithValue(TulisMateriNyata(penyimpan))]);
      tentor.isiDasbor(dunia.repo);
      tentor.isiMateriKosong(dunia.repo);
      dunia.repo.isiAbsenPertemuan(idProgramContoh, 'A_pk_1', const []);
      await _ke(tester, Rute.beranda);
      final beranda = _entri(tester);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Kelola materi').first);
      expect(find.byType(HalamanKelolaMateri), findsOneWidget);
      return (dunia: dunia, penyimpan: penyimpan, beranda: beranda);
    }

    Future<void> tulisCatatan(WidgetTester tester) async {
      await ketuk(tester, find.widgetWithText(FilledButton, 'Tambah catatan'));
      await isiKolom(tester, 'Judul materi', 'Ringkasan');
      await isiKolom(tester, 'Catatan', 'Tulisan panjang yang belum disimpan.');
      await tester.pumpAndSettle();
    }

    void catatanUtuh(WidgetTester tester) {
      expect(find.text(_judulDialog), findsNothing);
      expect(_lokasi(tester), materi);
      expect(find.byType(FormMateri), findsOneWidget);
      expect(find.text('Tulisan panjang yang belum disimpan.'), findsWidgets, reason: 'tulisannya tidak hilang');
    }

    testWidgets('Back peramban selagi menulis catatan: bertanya; Batal mempertahankan tulisan, Buang kembali ke Beranda', (tester) async {
      final u = await buka(tester);
      await tulisCatatan(tester);
      expect(_adaTanda(tester), isTrue);

      await _keEntri(tester, u.beranda);
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Batal');
      catatanUtuh(tester);

      await _keEntri(tester, u.beranda);
      await _jawab(tester, 'Buang');
      expect(_lokasi(tester), Rute.beranda);
      expect(find.byType(FormMateri), findsNothing);
      expect(find.byType(HalamanKelolaMateri), findsNothing);
      expect(_adaTanda(tester), isFalse);
    });

    testWidgets('tanpa tulisan: Back peramban langsung kembali ke Beranda, bukan ke halaman sebelumnya', (tester) async {
      final u = await buka(tester);
      expect(_lokasi(tester), materi, reason: 'halaman ini punya alamat sendiri');
      await ketuk(tester, find.widgetWithText(FilledButton, 'Tambah catatan'));
      await _keEntri(tester, u.beranda);
      expect(find.text(_judulDialog), findsNothing);
      expect(_lokasi(tester), Rute.beranda);
      expect(find.byType(FormMateri), findsNothing);
      expect(find.byType(HalamanKelolaMateri), findsNothing);
    });

    testWidgets('sesudah tersimpan tidak bertanya', (tester) async {
      final u = await buka(tester);
      await tulisCatatan(tester);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(u.penyimpan.dokumen, hasLength(1));
      expect(find.byType(FormMateri), findsNothing);
      expect(_adaTanda(tester), isFalse);
      await _keEntri(tester, u.beranda);
      expect(find.text(_judulDialog), findsNothing);
      expect(_lokasi(tester), Rute.beranda);
    });

    testWidgets('Back peramban saat Batal sedang bertanya: pertanyaannya tidak bertumpuk', (tester) async {
      final u = await buka(tester);
      await tulisCatatan(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Batal'));
      await tester.pumpAndSettle();
      expect(find.text(_judulDialog), findsOneWidget);
      await _keEntri(tester, u.beranda);
      expect(find.text(_judulDialog), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
      await tester.pumpAndSettle();
      expect(find.byType(FormMateri), findsNothing);
      expect(_lokasi(tester), materi);
      expect(_adaTanda(tester), isFalse);
    });

    testWidgets('dokumen program berubah selagi menulis: tidak ada pertanyaan', (tester) async {
      final u = await buka(tester);
      await tulisCatatan(tester);
      u.dunia.repo.isiProgram(idProgramContoh, programContohKonsultasi());
      await tester.pumpAndSettle();
      catatanUtuh(tester);
    });

    testWidgets('alamatnya dibuka langsung: halaman pertemuan ada di bawahnya', (tester) async {
      final u = await buka(tester);
      await _keEntri(tester, u.beranda);
      await _ke(tester, materi);
      expect(find.byType(HalamanKelolaMateri), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/pertemuan/$idProgramContoh/A_pk_1');
      expect(find.byType(HalamanPertemuan), findsOneWidget);
    });
  });

  testWidgets('tanpa perubahan jawabannya langsung, bukan Future: go_router menunda pindah halaman bila harus menunggu', (tester) async {
    await _mulai(tester, awal: _editorBaru);
    final konteks = tester.element(find.byType(HalamanEditorSoalSaya));
    final keadaan = _router(tester).state;
    final Object bersih = tanyaBuangSuntingan(konteks, keadaan);
    expect(bersih, isTrue);
    final Object subtes = tanyaTinggalkanPengerjaan(konteks, keadaan);
    expect(subtes, isTrue);
    await _ubahSoal(tester);
    final Object kotor = tanyaBuangSuntingan(konteks, keadaan);
    expect(kotor, isA<Future<bool>>());
    await tester.pumpAndSettle();
    await _jawab(tester, 'Batal');
  });

  group('editor program admin', () {
    const editor = '/admin/program/$idProgramContoh';

    testWidgets('go() dan Back peramban dengan perubahan ditahan; Buang melanjutkan', (tester) async {
      await _mulai(tester, admin: true, awal: editor);
      expect(find.byType(HalamanEditorProgram), findsOneWidget);
      expect(_adaTanda(tester), isFalse);
      await isiKolom(tester, 'Judul', 'Judul yang diubah');
      await tester.pumpAndSettle();
      expect(_adaTanda(tester), isTrue);

      await _ke(tester, '/admin/program');
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Batal');
      expect(_lokasi(tester), editor);
      expect(find.text('Judul yang diubah'), findsWidgets);

      await _backPeramban(tester, '/admin/program');
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Buang');
      expect(_lokasi(tester), '/admin/program');
      expect(find.byType(HalamanEditorProgram), findsNothing);
      expect(_adaTanda(tester), isFalse);
    });

    testWidgets('tombol kembali bilah atas: hanya dialog milik editor', (tester) async {
      await _mulai(tester, admin: true, awal: editor);
      await isiKolom(tester, 'Judul', 'Judul yang diubah');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Tinggalkan halaman?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Buang dan keluar'));
      await tester.pumpAndSettle();
      expect(find.text(_judulDialog), findsNothing);
      expect(_lokasi(tester), '/admin/program');
    });

    testWidgets('tanpa perubahan: tidak ada dialog', (tester) async {
      await _mulai(tester, admin: true, awal: editor);
      await _ke(tester, '/admin/program');
      expect(find.text(_judulDialog), findsNothing);
      expect(_lokasi(tester), '/admin/program');
    });

    testWidgets('Profil dibuka di atas editor yang berubah: kembali dari Profil tanpa dialog, suntingan tetap', (tester) async {
      final dunia = await _mulai(tester, admin: true, awal: editor);
      await isiKolom(tester, 'Judul', 'Judul yang diubah');
      await tester.pumpAndSettle();
      // Menu akun membuka Profil dengan push; editor tetap terpasang di bawahnya.
      unawaited(_router(tester).push('/profil'));
      await tester.pumpAndSettle();
      // Profil memuat foto akun lewat fungsi yang tidak diprogram di dunia ini; tes ini hanya tentang navigasi.
      dunia.fungsi.ambilTakDiprogram();
      expect(_lokasi(tester), '/profil');
      _router(tester).pop();
      await tester.pumpAndSettle();
      expect(find.text(_judulDialog), findsNothing, reason: 'tanda editor berlingkup rute editor, bukan /profil');
      expect(_lokasi(tester), editor);
      expect(find.text('Judul yang diubah'), findsWidgets);
      expect(_adaTanda(tester), isTrue);
    });
  });
}
