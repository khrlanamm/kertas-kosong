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
import 'package:portal/data/bimbel/model_presensi.dart' show StatusAbstrak;
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/providers_kabar.dart' show pendaftaranKabarSayaProvider;
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/dialog_stimulus.dart' show bukaDialogStimulus;
import 'package:portal/halaman/admin/editor_soal.dart' show HalamanEditorSoal;
import 'package:portal/halaman/admin/pengguna/detail_pengguna.dart';
import 'package:portal/halaman/admin/pengguna/penyedia_pengguna.dart' show semuaPendaftaranAdminProvider;
import 'package:portal/halaman/auth/masuk.dart';
import 'package:portal/halaman/bimbel/admin/editor_program.dart';
import 'package:portal/halaman/bimbel/admin/langkah_info.dart';
import 'package:portal/halaman/bimbel/admin/pendaftar/panel_detail.dart';
import 'package:portal/halaman/bimbel/banksoal/halaman_editor_soal_saya.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_pertemuan.dart';
import 'package:portal/halaman/bimbel/fasilitator/dialog_geser_jadwal.dart' show DialogGeserJadwal;
import 'package:portal/halaman/bimbel/fasilitator/penyedia_fasilitator.dart' show asalAplikasiProvider;
import 'package:portal/halaman/bimbel/tentor/form_materi.dart';
import 'package:portal/halaman/bimbel/tentor/halaman_kelola_materi.dart';
import 'package:portal/halaman/kabar/formulir_kabar.dart';
import 'package:portal/halaman/kabar/penjaga_kabar.dart';
import 'package:portal/halaman/siswa/pengerjaan.dart';
import 'package:portal/halaman/siswa/profil.dart';
import 'package:portal/layanan/auth.dart';
import 'package:portal/layanan/bimbel/tulis_alumni.dart';
import 'package:portal/layanan/bimbel/tulis_bank.dart';
import 'package:portal/layanan/bimbel/tulis_materi.dart';
import 'package:portal/layanan/bimbel/tulis_pertemuan.dart';
import 'package:portal/layanan/fungsi.dart';
import 'package:portal/layanan/repo.dart';
import 'package:portal/rute.dart';
import 'package:portal/rute_bimbel/rute_path.dart';
import 'package:portal/util/bimbel/layar_nyala.dart' show layarNyalaProvider;
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart';
import 'package:portal/util/judul_tab.dart' show judulTab;
import 'package:portal/widget/bimbel/kode_qr.dart';

import '../halaman/admin/bantu_tryout.dart' show RepoTryoutPalsu;
import 'admin/bantu_langkah.dart' show fungsiEditor;
import 'admin/pendaftar/bantu_seleksi.dart' show buatPeserta;
import 'banksoal/bantu_bank.dart';
import 'bantu/bantu_portal.dart' show pasangPortal;
import 'bantu/bantu_seminar.dart';
import 'bantu/fake_fungsi_bimbel.dart';
import 'bantu/fake_repo_bimbel.dart';
import 'bantu/fixture_bimbel.dart';
import 'bantu/tulis_alumni_palsu.dart';
import 'fasilitator/bantu_fasilitator.dart' as fasil;
import 'kabar/bantu_kabar.dart' show formulirKabar, pendaftarKabar;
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
  bool get daftarLagi => false;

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
  Future<void> simpanProfil(Pengguna p, {required bool baru, Pengguna? sebelum, bool catatSetuju = false}) async {
    disimpan.add(p);
    void cuplikan() => _dunia.ubahProfil(Pengguna.dariMap(p.uid, {...p.keSimpan(), 'email': p.email, 'adaFoto': true}));
    cuplikan();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    Timer.run(cuplikan);
  }

  @override
  Stream<KeadaanPengerjaan?> pantauBatas(String ujianId, String uid, String subtesId) => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Satu subtes berisi satu soal, masih satu jam.
class _FungsiTryout implements LayananFungsi {
  @override
  Future<DataPengerjaan> mulaiSubtes(String ujianId, String subtesId, {bool lanjutSaja = false, Duration batas = const Duration(seconds: 60)}) async => DataPengerjaan(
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

/// Pasang aplikasi dengan router aplikasinya sebagai [anggota] (bawaan: tentor) atau admin, lalu buka [awal]. Dengan [kabar],
/// penjaga popup kabar ikut terpasang seperti di aplikasi yang sebenarnya.
Future<_Dunia> _mulai(
  WidgetTester tester, {
  bool admin = false,
  Keanggotaan? anggota,
  bool kabar = false,
  double lebar = 390,
  double tinggi = 844,
  DateTime? sekarang,
  String? awal,
  Repo? repoLama,
  List<Override> tambahan = const [],
}) async {
  final dunia = _Dunia();
  addTearDown(dunia.repo.tutup);
  addTearDown(dunia._auth.close);
  addTearDown(dunia._profil.close);
  final a = anggota ?? _tentor();
  final uid = admin ? uidAdminContoh : a.uid;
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
    dunia.repo
      ..isiKeanggotaan(uid, a)
      ..isiProgram(idProgramContoh, programContoh());
    isiKosongAnggota(dunia.repo, a);
  }
  if (kabar) {
    dunia.repo
      ..isiKabarUmum(const [])
      ..isiKabarProgram(idProgramContoh, const [])
      ..isiJawabanSaya(idProgramContoh, uid, const [])
      ..isiBacaanKabar(uid, null);
  }
  aturLayar(tester, lebar, tinggi);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (jumlah, galat) => null,
      overrides: [
        ...overrideBimbel(repo: dunia.repo, fungsi: dunia.fungsi, akun: false, sekarang: sekarang ?? waktuAktif),
        authProvider.overrideWith((ref) async* {
          yield dunia.akun;
          yield* dunia._auth.stream;
        }),
        penggunaProvider.overrideWith((ref) {
          final u = ref.watch(authProvider).value;
          return u == null ? Stream<Pengguna?>.value(null) : dunia.pantauProfil();
        }),
        layananAuthProvider.overrideWithValue(_LayananAuthPalsu(dunia)),
        repoProvider.overrideWithValue(repoLama ?? dunia.repoLama),
        tulisBankProvider.overrideWithValue(dunia.tulis),
        if (kabar) pendaftaranKabarSayaProvider.overrideWith((ref) => Stream.value([pendaftarKabar()])),
        ...tambahan,
      ],
      child: Consumer(
        builder: (context, ref, _) {
          final router = ref.watch(ruteProvider);
          return MaterialApp.router(
            routerConfig: ref.watch(konfigurasiRuteProvider),
            builder: kabar ? (context, child) => PenjagaKabar(router: router, child: child!) : null,
          );
        },
      ),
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

/// Back peramban ke [sebelum] selagi [isian] belum disimpan: bertanya sekali. Batal mempertahankan isiannya, Buang pindah.
Future<void> _backBertanya(WidgetTester tester, {required RouteInformation sebelum, required Finder isian}) async {
  final di = _lokasi(tester);
  expect(isian, findsWidgets);
  expect(_adaTanda(tester), isTrue);
  await _keEntri(tester, sebelum);
  expect(find.text(_judulDialog), findsOneWidget);
  await _jawab(tester, 'Batal');
  expect(find.text(_judulDialog), findsNothing);
  expect(_lokasi(tester), di);
  expect(isian, findsWidgets, reason: 'isiannya tidak hilang');

  await _keEntri(tester, sebelum);
  expect(find.text(_judulDialog), findsOneWidget);
  await _jawab(tester, 'Buang');
  expect(find.text(_judulDialog), findsNothing, reason: 'tidak bertanya dua kali');
  expect(_lokasi(tester), sebelum.uri.toString());
  expect(isian, findsNothing);
  expect(_adaTanda(tester), isFalse);
}

/// Back peramban ke [sebelum] tanpa isian yang belum disimpan: langsung pindah, dialog yang terbuka ikut tertutup.
Future<void> _backLangsung(WidgetTester tester, RouteInformation sebelum) async {
  expect(_adaTanda(tester), isFalse);
  await _keEntri(tester, sebelum);
  expect(find.text(_judulDialog), findsNothing);
  expect(find.byType(AlertDialog), findsNothing);
  expect(_lokasi(tester), sebelum.uri.toString());
}

/// Back peramban ke [sebelum] saat [selesaikan] (jawaban server) belum datang, lalu jawabannya datang selagi pertanyaannya
/// masih terbuka: isiannya sudah tersimpan, jadi dialog dan pertanyaannya ikut tertutup dan halamannya tetap.
Future<void> _backSelagiMenyimpan(WidgetTester tester, {required RouteInformation sebelum, required VoidCallback selesaikan, required String pesan}) async {
  final di = _lokasi(tester);
  await _router(tester).routeInformationProvider.didPushRouteInformation(sebelum);
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(find.text(_judulDialog), findsOneWidget);
  selesaikan();
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  expect(find.text(_judulDialog), findsNothing);
  expect(find.byType(AlertDialog), findsNothing);
  expect(find.text(pesan), findsOneWidget);
  expect(_lokasi(tester), di);
  expect(_adaTanda(tester), isFalse);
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

  test('LapisanTerbuka: hanya yang terbuka di alamat itu, dan yang dipasang terakhir ditutup lebih dulu', () {
    final l = LapisanTerbuka();
    final terbuka = {'bawah', 'atas'};
    for (final nama in ['bawah', 'atas']) {
      l.pasang(nama, lingkup: '/admin/pengguna', terbuka: () => terbuka.contains(nama), tutup: () => terbuka.remove(nama));
    }
    expect(l.adaDi('/admin/program/p1'), isFalse);
    l.tutupDi('/admin/program/p1');
    expect(terbuka, {'bawah', 'atas'});

    expect(l.adaDi('/admin/pengguna'), isTrue);
    l.tutupDi('/admin/pengguna');
    expect(terbuka, {'bawah'});
    l.lepas('bawah');
    expect(l.adaDi('/admin/pengguna'), isFalse, reason: 'yang masih terpasang sudah tertutup');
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
      final riwayat = RiwayatPeramban(tester);
      final dunia = await _mulai(
        tester,
        awal: '/soal-saya',
        tambahan: [
          fungsiProvider.overrideWithValue(_FungsiTryout()),
          ujianProvider.overrideWith((ref, id) => Stream<Ujian?>.value(null)),
        ],
      );
      await _dorong(tester, lokasi);
      expect(find.byType(HalamanPengerjaan), findsOneWidget);
      expect(_wadah(tester).read(pengerjaanBerjalanProvider).ada, isTrue);

      dunia.repo.isiProgram(idProgramContoh, programContohKonsultasi());
      await tester.pumpAndSettle();
      expect(find.text(judul), findsNothing);
      expect(_lokasi(tester), lokasi);

      final sebelum = riwayat.alamat;
      await riwayat.kembali(_router(tester));
      await tester.pumpAndSettle();
      expect(find.text(judul), findsOneWidget);
      await _jawab(tester, 'Batal');
      expect(_lokasi(tester), lokasi);
      expect(riwayat.alamat, sebelum);
      expect(riwayat.judul.last, 'Mengerjakan tryout | Portal Ayo Kuliah');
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
      expect(_lokasi(tester), '${Rute.daftar}?ke=%2Fsoal-saya', reason: 'halaman daftar menjelaskan kenapa halamannya tertutup (A-199)');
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

      testWidgets('Back peramban lalu Batal: alamat dan judul tab kembali ke Profil', (tester) async {
        final riwayat = RiwayatPeramban(tester);
        await bukaProfil(tester, Rute.profil);
        await _ubahInstagram(tester, 'akun.baru');
        final [...alamat, _] = riwayat.alamat;
        final [...judul, _] = riwayat.judul;
        for (var i = 0; i < 2; i++) {
          await riwayat.kembali(_router(tester));
          await tester.pumpAndSettle();
          await _jawab(tester, 'Batal');
          expect(riwayat.alamat, [...alamat, Rute.profil]);
          expect(riwayat.judul, [...judul, 'Profil | Portal Ayo Kuliah']);
        }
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

  // Halaman-halaman ini dulu tidak punya onExit sama sekali (A-194).
  group('Beranda fasilitator', () {
    const tulisan = 'Bahas bab 1 sampai 3.';

    /// Jadwal lalu Beranda, dengan satu pertemuan mendatang di kelas fasilitator ini. `sebelum` = entri riwayat Jadwal.
    Future<({fasil.PenulisPalsu penulis, RouteInformation sebelum})> buka(WidgetTester tester) async {
      final penulis = fasil.PenulisPalsu();
      final p = fasil.buatPertemuan(fase: 2, mulai: DateTime.utc(2027, 3, 20, 1), selesai: DateTime.utc(2027, 3, 20, 3));
      final dunia = await _mulai(
        tester,
        anggota: fasil.keanggotaanFasilitator(),
        awal: Rute.jadwal,
        tambahan: [penulisPertemuanProvider.overrideWithValue(penulis)],
      );
      dunia.repo
        ..isiSlot(idProgramContoh, [fasil.buatSlot()])
        ..isiPertemuan(idProgramContoh, [p])
        ..isiAbsenPertemuan(idProgramContoh, p.id, const [])
        ..isiAbstrakPertemuan(idProgramContoh, p.id, const []);
      await tester.pumpAndSettle();
      final sebelum = _entri(tester);
      await _ke(tester, Rute.beranda);
      return (penulis: penulis, sebelum: sebelum);
    }

    testWidgets('Back peramban selagi menulis catatan pertemuan bertanya dulu', (tester) async {
      final u = await buka(tester);
      await ketuk(tester, find.text('Pasang rekaman'));
      await isiKolom(tester, 'Catatan pertemuan', tulisan);
      await _backBertanya(tester, sebelum: u.sebelum, isian: find.text(tulisan));
      expect(u.penulis.rekaman, isEmpty);
    });

    testWidgets('tanpa tulisan baru: Back peramban langsung pindah', (tester) async {
      final u = await buka(tester);
      await ketuk(tester, find.text('Pasang rekaman'));
      expect(find.byType(AlertDialog), findsOneWidget);
      await _backLangsung(tester, u.sebelum);
    });

    testWidgets('Back peramban selagi catatannya disimpan: sesudah tersimpan pertanyaannya hilang sendiri', (tester) async {
      final u = await buka(tester);
      final tahan = u.penulis.tahan = Completer<void>();
      await ketuk(tester, find.text('Pasang rekaman'));
      await isiKolom(tester, 'Catatan pertemuan', tulisan);
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pump();
      await _backSelagiMenyimpan(tester, sebelum: u.sebelum, selesaikan: tahan.complete, pesan: 'Rekaman dan catatan disimpan.');
      expect(u.penulis.rekaman.single.catatan, tulisan);
    });

    testWidgets('Geser jadwal: Back peramban selagi menulis alasan bertanya dulu', (tester) async {
      final u = await buka(tester);
      await ketuk(tester, find.byKey(const ValueKey('geser-A_pu_2')));
      expect(find.byType(DialogGeserJadwal), findsOneWidget);
      expect(_adaTanda(tester), isFalse);
      await tester.enterText(find.byKey(const Key('geser-alasan')), 'Bentrok dengan ujian sekolah.');
      await tester.pumpAndSettle();
      await _backBertanya(tester, sebelum: u.sebelum, isian: find.text('Bentrok dengan ujian sekolah.'));
    });
  });

  group('formulir kabar', () {
    const tulisan = 'Kelas daring lebih sering.';
    final saran = find.descendant(of: find.byKey(const ValueKey('pertanyaan-saran')), matching: find.byType(TextField));

    /// Peserta di Jadwal lalu di Beranda, dan satu formulir terbit. [popup]: formulirnya muncul sendiri di atas Beranda; tanpa itu
    /// dibuka dari halaman Kabar. `sebelum` = entri riwayat halaman sebelum formulirnya terbuka.
    Future<({_Dunia dunia, RouteInformation sebelum})> buka(WidgetTester tester, {bool popup = true}) async {
      final dunia = await _mulai(tester, anggota: anggotaDiterima(PeranProgram.peserta), kabar: true, awal: Rute.jadwal);
      final jadwal = _entri(tester);
      await _ke(tester, Rute.beranda);
      final beranda = _entri(tester);
      if (!popup) await _dorong(tester, Rute.kabar);
      dunia.repo.isiKabarProgram(idProgramContoh, [formulirKabar('f1', mulai: DateTime.utc(2027, 3, 10), popup: popup)]);
      await tester.pumpAndSettle();
      if (!popup) await ketuk(tester, find.widgetWithText(FilledButton, 'Isi formulir'));
      expect(find.byType(DialogFormulirKabar), findsOneWidget);
      return (dunia: dunia, sebelum: popup ? jadwal : beranda);
    }

    Future<void> jawab(WidgetTester tester) async {
      await tester.ensureVisible(saran);
      await tester.enterText(saran, tulisan);
      await tester.pumpAndSettle();
    }

    for (final popup in [true, false]) {
      testWidgets('Back peramban selagi mengisi bertanya dulu: ${popup ? 'popup di Beranda' : 'dibuka dari halaman Kabar'}', (tester) async {
        final u = await buka(tester, popup: popup);
        await jawab(tester);
        await _backBertanya(tester, sebelum: u.sebelum, isian: find.text(tulisan));
        expect(find.byType(DialogFormulirKabar), findsNothing, reason: 'formulirnya ditunda sampai portal dibuka lagi');
      });
    }

    testWidgets('belum ada jawaban: Back peramban langsung pindah', (tester) async {
      final u = await buka(tester);
      await _backLangsung(tester, u.sebelum);
    });

    testWidgets('Back peramban selagi jawabannya dikirim: sesudah terkirim pertanyaannya hilang sendiri dan tidak bertanya lagi', (tester) async {
      final u = await buka(tester);
      final kirim = u.dunia.fungsi.tahan(Kontrak.callableKelolaKabar, aksi: Kontrak.aksiKelolaKabarJawab);
      await jawab(tester);
      await ketuk(tester, find.text('Tidak'));
      await ketuk(tester, find.widgetWithText(FilledButton, 'Kirim jawaban'));
      await _backSelagiMenyimpan(
        tester,
        sebelum: u.sebelum,
        selesaikan: () => kirim.complete({'dikirim': true, 'diperbaruiMs': 1}),
        pesan: 'Jawabanmu sudah terkirim.',
      );
      await _backLangsung(tester, u.sebelum);
    });

    test('setiap halaman tempat formulir bisa terbuka menjaga isiannya dari Back peramban', () {
      final ditemukan = <String>{};
      void telusuri(List<RouteBase> rute, String induk) {
        for (final r in rute) {
          final jalur = r is GoRoute ? (r.path.startsWith('/') ? r.path : '$induk/${r.path}') : induk;
          final awalan = rutePopupKabar.where((a) => jalur == a || jalur.startsWith('$a/')).firstOrNull;
          if (r is GoRoute && awalan != null) {
            ditemukan.add(awalan);
            expect(r.onExit, isNotNull, reason: jalur);
          }
          telusuri(r.routes, jalur);
        }
      }

      telusuri(tabelRute(), '');
      expect(ditemukan, rutePopupKabar.toSet());
    });
  });

  // Kembali dari halaman induk ke anaknya, atau ke halaman yang tadi dibuka di atasnya: go_router menganggap halaman ini tetap
  // terbuka dan tidak memanggil onExit-nya, padahal dialog di atasnya ditutup. Terjadi sesudah tombol kembali bilah atas dipakai:
  // tombol itu menambah entri riwayat, jadi Kembali browser berikutnya membuka lagi halaman yang baru ditinggalkan.
  group('halaman ini tetap terbuka di bawah tujuannya', () {
    /// Kembali browser selagi dialog berisi [isian]: bertanya sekali, dan riwayatnya utuh sesudah Batal maupun Buang.
    Future<void> kembaliBertanya(WidgetTester tester, RiwayatPeramban riwayat, Finder isian, String tujuan) async {
      final di = _lokasi(tester);
      final alamat = riwayat.alamat;
      expect(alamat.sublist(alamat.length - 2), [tujuan, di]);
      expect(isian, findsWidgets);
      for (final jawaban in ['Batal', 'Buang']) {
        await riwayat.kembali(_router(tester));
        await tester.pumpAndSettle();
        expect(find.text(_judulDialog), findsOneWidget, reason: jawaban);
        expect(_lokasi(tester), di, reason: 'halamannya belum berganti');
        await _jawab(tester, jawaban);
        expect(find.text(_judulDialog), findsNothing, reason: 'tidak bertanya dua kali');
        if (jawaban == 'Batal') {
          expect(isian, findsWidgets, reason: 'isiannya tidak hilang');
          expect(riwayat.alamat, alamat);
          expect(riwayat.judul.last, judulTab(Uri.parse(di)));
        }
      }
      expect(_lokasi(tester), tujuan);
      expect(isian, findsNothing);
      expect(_adaTanda(tester), isFalse);
      expect(riwayat.alamat, alamat.sublist(0, alamat.length - 1));
    }

    group('editor tryout', () {
      const editor = '/admin/ujian/u1';
      const soal = '$editor/soal/s1';

      Future<void> buka(WidgetTester tester, {required String tab}) async {
        final repo = RepoTryoutPalsu(const [
          Soal(id: 's1', subtesId: 'pk', urutan: 1, tipe: TipeSoal.pg, teks: 'Berapakah 2 + 2?', opsi: [Opsi('a', '3'), Opsi('b', '4')], kunciPg: 'b'),
        ]);
        addTearDown(repo.tutup);
        await _mulai(tester, admin: true, lebar: 1280, repoLama: repo, awal: '$editor?tab=$tab');
        await _ke(tester, soal);
        expect(find.byType(HalamanEditorSoal), findsOneWidget);
        await _ke(tester, '$editor?tab=$tab');
      }

      testWidgets('bacaan yang sedang ditulis: Kembali ke editor soal bertanya dulu', (tester) async {
        final riwayat = RiwayatPeramban(tester);
        await buka(tester, tab: 'soal');
        await ketuk(tester, find.text('Tambah bacaan'));
        await isiKolom(tester, 'Judul bacaan', 'Bacaan tentang laut');
        await tester.pumpAndSettle();
        await kembaliBertanya(tester, riwayat, find.text('Bacaan tentang laut'), soal);
      });

      testWidgets('dialog tanpa tulisan: Kembali langsung membuka editor soal', (tester) async {
        final riwayat = RiwayatPeramban(tester);
        await buka(tester, tab: 'soal');
        await ketuk(tester, find.text('Tambah bacaan'));
        await riwayat.kembali(_router(tester));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(_lokasi(tester), soal);
      });

      testWidgets('Pengaturan yang belum disimpan tidak hilang di bawah editor soal, jadi tidak ditanyakan', (tester) async {
        final riwayat = RiwayatPeramban(tester);
        await buka(tester, tab: 'pengaturan');
        await isiKolom(tester, 'Judul', 'Tryout Diubah');
        await tester.pumpAndSettle();
        expect(_adaTanda(tester), isTrue);
        await riwayat.kembali(_router(tester));
        await tester.pumpAndSettle();
        expect(find.text(_judulDialog), findsNothing);
        expect(_lokasi(tester), soal);
        await _ke(tester, '$editor?tab=pengaturan');
        expect(find.text('Tryout Diubah'), findsWidgets);
        expect(_adaTanda(tester), isTrue);
      });
    });

    group('survei popup', () {
      const tulisan = 'Kelas daring lebih sering.';
      final saran = find.descendant(of: find.byKey(const ValueKey('pertanyaan-saran')), matching: find.byType(TextField));

      Future<_Dunia> mulai(WidgetTester tester, String awal) =>
          _mulai(tester, anggota: anggotaDiterima(PeranProgram.peserta), kabar: true, awal: awal);

      Future<void> isiSurvei(WidgetTester tester, _Dunia dunia) async {
        dunia.repo.isiKabarProgram(idProgramContoh, [formulirKabar('f1', mulai: DateTime.utc(2027, 3, 10), popup: true)]);
        await tester.pumpAndSettle();
        expect(find.byType(DialogFormulirKabar), findsOneWidget);
        await tester.ensureVisible(saran);
        await tester.enterText(saran, tulisan);
        await tester.pumpAndSettle();
      }

      testWidgets('di halaman program: Kembali ke formulir pendaftaran bertanya dulu', (tester) async {
        const program = '/program/$idProgramContoh';
        final riwayat = RiwayatPeramban(tester);
        final dunia = await mulai(tester, program);
        await _ke(tester, '$program/daftar/peserta');
        await _ke(tester, program);
        await isiSurvei(tester, dunia);
        await kembaliBertanya(tester, riwayat, find.text(tulisan), '$program/daftar/peserta');
      });

      testWidgets('di Beranda: Kembali ke halaman Kabar yang tadi ditutup bertanya dulu', (tester) async {
        final riwayat = RiwayatPeramban(tester);
        final dunia = await mulai(tester, Rute.beranda);
        await _dorong(tester, Rute.kabar);
        _router(tester).pop();
        await tester.pumpAndSettle();
        await isiSurvei(tester, dunia);
        await kembaliBertanya(tester, riwayat, find.text(tulisan), Rute.kabar);
      });

      testWidgets('halamannya sendiri hasil push: Kembali ke halaman di atasnya bertanya dulu', (tester) async {
        final riwayat = RiwayatPeramban(tester);
        final dunia = await mulai(tester, Rute.beranda);
        await _dorong(tester, Rute.kabar);
        await _dorong(tester, Rute.sertifikat);
        _router(tester).pop();
        await tester.pumpAndSettle();
        await isiSurvei(tester, dunia);
        await kembaliBertanya(tester, riwayat, find.text(tulisan), Rute.sertifikat);
      });
    });

    testWidgets('detail pendaftar di ponsel: Kembali hanya menutup detailnya, bukan membuka lagi Profil yang tadi ditutup', (tester) async {
      final riwayat = RiwayatPeramban(tester);
      final editor = Rute.adminProgramEditor(idProgramContoh, langkah: 'pendaftar');
      final dunia = await _mulai(tester, admin: true, tinggi: 1600, awal: Rute.adminProgram);
      dunia.repo
        ..isiPendaftarProgram(idProgramContoh, [buatPeserta('p1')])
        ..isiCatatanInternal(idProgramContoh, 'p1', null);
      dunia.fungsi.atur(Kontrak.callableAmbilFoto, const {'ada': false}, aksi: Kontrak.aksiAmbilFotoAkun);
      await _ke(tester, editor);
      await _dorong(tester, Rute.profil);
      _router(tester).pop();
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const ValueKey('baris-p1')));
      expect(find.byType(PanelDetailPendaftar), findsOneWidget);

      await riwayat.kembali(_router(tester));
      await tester.pumpAndSettle();
      expect(find.byType(PanelDetailPendaftar), findsNothing);
      expect(_lokasi(tester), editor);
      await riwayat.kembali(_router(tester));
      await tester.pumpAndSettle();
      expect(_lokasi(tester), Rute.profil);
    });

    testWidgets('penjaganya terpasang di aplikasinya (PortalApp)', (tester) async {
      final riwayat = RiwayatPeramban(tester);
      final router = await pasangPortal(tester, [
        GoRoute(
          path: '/induk',
          builder: (context, state) => Consumer(
            builder: (context, ref, _) => Scaffold(
              body: TextButton(onPressed: () => bukaDialogStimulus(context, ref, ujianId: 'u1', subtesId: 'pk'), child: const Text('Buka dialog')),
            ),
          ),
          routes: [GoRoute(path: 'anak', builder: (context, state) => const Scaffold(body: Text('halaman anak')))],
        ),
      ]);
      for (final alamat in ['/induk/anak', '/induk']) {
        router.go(alamat);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Buka dialog'));
      await tester.pumpAndSettle();
      await isiKolom(tester, 'Judul bacaan', 'Bacaan tentang laut');
      await tester.pumpAndSettle();
      await riwayat.kembali(router);
      await tester.pumpAndSettle();
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Buang');
      expect(find.text('halaman anak'), findsOneWidget);
      expect(find.text('Bacaan tentang laut'), findsNothing);
    });
  });

  testWidgets('Alumni: Back peramban selagi mengisi data alumni bertanya dulu', (tester) async {
    final tulis = TulisAlumniPalsu();
    final dunia = await _mulai(tester, admin: true, awal: Rute.adminProgram, tambahan: [tulisAlumniProvider.overrideWithValue(tulis)]);
    dunia.repo.isiAlumni(const []);
    final sebelum = _entri(tester);
    await _ke(tester, Rute.adminAlumni);
    await ketuk(tester, find.text('Tambah alumni'));
    await isiKolom(tester, 'Kampus', 'Universitas Contoh Jaya');
    await tester.pumpAndSettle();
    await _backBertanya(tester, sebelum: sebelum, isian: find.text('Universitas Contoh Jaya'));
    expect(tulis.log, isEmpty);

    await _ke(tester, Rute.adminAlumni);
    await ketuk(tester, find.text('Tambah alumni'));
    await _backLangsung(tester, sebelum);
  });

  group('layar QR absen', () {
    final p = fasil.buatPertemuan(
      fase: 2,
      mulai: DateTime.utc(2027, 3, 15, 4),
      selesai: DateTime.utc(2027, 3, 15, 6),
      absenDibuka: true,
      absenSampai: DateTime.utc(2027, 3, 15, 6),
      bukaKe: 1,
    );
    final lokasi = Rute.qrAbsen(idProgramContoh, p.id);
    final catatan = find.widgetWithText(TextField, 'Catatan untuk Budi S. (boleh kosong)');
    final bonus = find.widgetWithText(TextField, 'Bonus');

    /// Layar QR pertemuan yang absennya sedang dibuka, di atas Beranda. `sebelum` = entri riwayat Beranda.
    Future<({_Dunia dunia, RouteInformation sebelum})> buka(WidgetTester tester) async {
      final dunia = await _mulai(
        tester,
        anggota: fasil.keanggotaanFasilitator(),
        awal: Rute.jadwal,
        tambahan: [
          layarNyalaProvider.overrideWithValue(fasil.LayarNyalaPalsu()),
          asalAplikasiProvider.overrideWithValue(fasil.asalUji),
        ],
      );
      dunia.repo
        ..isiSlot(idProgramContoh, [fasil.buatSlot()])
        ..isiPertemuan(idProgramContoh, [p])
        ..isiAbsenPertemuan(idProgramContoh, p.id, [fasil.buatAbsen('uid-peserta-2', pertemuanId: p.id)])
        ..isiAbstrakPertemuan(idProgramContoh, p.id, [fasil.buatAbstrak('uid-peserta-1', pertemuanId: p.id)])
        ..isiPeringkat(idProgramContoh, [fasil.buatSkor('uid-peserta-1', 'Budi S.'), fasil.buatSkor('uid-peserta-2', 'Siti A.')]);
      dunia.fungsi.atur(
        Kontrak.callableKodeAbsen,
        fasil.jawabanKode(sekarangMs: waktuAktif.millisecondsSinceEpoch, absenSampaiMs: p.absenSampai!.millisecondsSinceEpoch),
      );
      await _ke(tester, Rute.beranda);
      final sebelum = _entri(tester);
      await _dorong(tester, lokasi);
      expect(find.byType(KodeQr), findsOneWidget);
      return (dunia: dunia, sebelum: sebelum);
    }

    void diLayarQr(WidgetTester tester, {required bool bersama}) {
      expect(find.text(_judulDialog), findsNothing);
      expect(_lokasi(tester), lokasi);
      expect(find.byType(KodeQr), findsOneWidget);
      expect(find.text('Tutup absen'), bersama ? findsNothing : findsOneWidget);
      expect(find.byTooltip('Keluar dari mode layar bersama'), bersama ? findsOneWidget : findsNothing);
    }

    testWidgets('Back peramban di Mode layar bersama hanya menutup mode itu; Back berikutnya kembali ke Beranda', (tester) async {
      final u = await buka(tester);
      await ketuk(tester, find.text('Mode layar bersama'));
      diLayarQr(tester, bersama: true);
      // Dokumen program berubah selagi layarnya dibagikan: modenya tetap.
      u.dunia.repo.isiProgram(idProgramContoh, programContohKonsultasi());
      await tester.pumpAndSettle();
      diLayarQr(tester, bersama: true);

      await _keEntri(tester, u.sebelum);
      diLayarQr(tester, bersama: false);
      await _keEntri(tester, u.sebelum);
      expect(_lokasi(tester), Rute.beranda);
      expect(find.byType(KodeQr), findsNothing);
    });

    testWidgets('Back peramban di Mode layar bersama: judul tab tetap menyebut layar QR', (tester) async {
      final riwayat = RiwayatPeramban(tester);
      await buka(tester);
      final judul = riwayat.judul;
      expect(judul.last, judulTab(Uri.parse(lokasi)));
      await ketuk(tester, find.text('Mode layar bersama'));
      await riwayat.kembali(_router(tester));
      await tester.pumpAndSettle();
      diLayarQr(tester, bersama: false);
      expect(riwayat.judul, judul);
    });

    testWidgets('keluar akun di Mode layar bersama: langsung ke halaman masuk', (tester) async {
      final u = await buka(tester);
      await ketuk(tester, find.text('Mode layar bersama'));
      u.dunia.keluar();
      await tester.pumpAndSettle();
      expect(_router(tester).state.uri.path, Rute.masukHalaman);
      expect(find.byType(HalamanMasuk), findsOneWidget);
    });

    testWidgets('bonus belum disimpan di Mode layar bersama: Back pertama menutup mode, Back kedua bertanya', (tester) async {
      final u = await buka(tester);
      await tester.ensureVisible(bonus);
      await tester.enterText(bonus, '3');
      await tester.pumpAndSettle();
      await ketuk(tester, find.text('Mode layar bersama'));
      await _router(tester).routeInformationProvider.didPushRouteInformation(u.sebelum);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        // Daftar hadirnya dibangun lagi dengan bonus terisi: yang sudah hadir tidak dianggap baru datang.
        expect(find.textContaining('hadir baru ada di baris paling bawah'), findsNothing);
      }
      await tester.pumpAndSettle();
      diLayarQr(tester, bersama: false);
      expect(tester.widget<TextField>(bonus).controller?.text, '3');
      await _backBertanya(tester, sebelum: u.sebelum, isian: find.text('Bonus 1 peserta belum disimpan.'));
    });

    testWidgets('bonus belum disimpan tetap bisa disimpan sesudah Mode layar bersama ditutup', (tester) async {
      final u = await buka(tester);
      u.dunia.fungsi.atur(Kontrak.callableKelolaPresensi, {'diperbarui': 1}, aksi: Kontrak.aksiKelolaPresensiBonus);
      await tester.ensureVisible(bonus);
      await tester.enterText(bonus, '3');
      await tester.pumpAndSettle();
      await ketuk(tester, find.text('Mode layar bersama'));
      await tester.tap(find.byTooltip('Keluar dari mode layar bersama'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan bonus (1)'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(u.dunia.fungsi.panggilanUntuk(Kontrak.callableKelolaPresensi, aksi: Kontrak.aksiKelolaPresensiBonus), hasLength(1));
      expect(find.text('Bonus disimpan untuk 1 peserta.'), findsOneWidget);
      await _backLangsung(tester, u.sebelum);
    });

    testWidgets('bonus dan catatan peninjau sekaligus: tombol kembali bertanya satu kali, dan Batal tetap menjaga keduanya', (tester) async {
      final u = await buka(tester);
      await tester.ensureVisible(bonus);
      await tester.enterText(bonus, '3');
      await tester.ensureVisible(catatan);
      await tester.enterText(catatan, 'Ringkas lagi.');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Batal');
      diLayarQr(tester, bersama: false);
      expect(find.text('Ringkas lagi.'), findsOneWidget);
      // Catatannya dihapus lagi: bonusnya sendiri tetap ditanyakan, lewat Back peramban maupun tombol kembali.
      await tester.enterText(catatan, '');
      await tester.pumpAndSettle();
      await _keEntri(tester, u.sebelum);
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Batal');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Buang bonus yang belum disimpan?'), findsOneWidget);
      await _jawab(tester, 'Buang');
      expect(find.byType(KodeQr), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('catatan peninjau abstrak tidak hilang selama Mode layar bersama, dan Back sesudahnya bertanya', (tester) async {
      final u = await buka(tester);
      await tester.ensureVisible(catatan);
      await tester.enterText(catatan, 'Tambahkan contoh soalnya.');
      await tester.pumpAndSettle();
      await ketuk(tester, find.text('Mode layar bersama'));
      expect(_adaTanda(tester), isTrue, reason: 'browser tetap bertanya sebelum tabnya ditutup');
      await tester.tap(find.byTooltip('Keluar dari mode layar bersama'));
      await tester.pumpAndSettle();
      diLayarQr(tester, bersama: false);
      await _backBertanya(tester, sebelum: u.sebelum, isian: find.text('Tambahkan contoh soalnya.'));
    });

    testWidgets('catatan peninjau di bagian "Sudah ditinjau" tetap dijaga sesudah bagian itu dilipat', (tester) async {
      final u = await buka(tester);
      u.dunia.repo.isiAbstrakPertemuan(idProgramContoh, p.id, [
        fasil.buatAbstrak('uid-peserta-1', pertemuanId: p.id, status: StatusAbstrak.ditolak, catatan: 'Terlalu pendek.'),
      ]);
      await tester.pumpAndSettle();
      final lipat = find.text('Sudah ditinjau (1)');
      await ketuk(tester, lipat);
      await tester.ensureVisible(catatan);
      await tester.enterText(catatan, 'Terlalu pendek, tambahkan contoh.');
      await tester.pumpAndSettle();
      await ketuk(tester, lipat);
      expect(catatan, findsNothing);
      expect(_adaTanda(tester), isTrue);
      await _keEntri(tester, u.sebelum);
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Batal');
      await ketuk(tester, lipat);
      expect(find.text('Terlalu pendek, tambahkan contoh.'), findsOneWidget);
    });

    testWidgets('abstrak yang catatannya sedang ditulis hilang dari daftar: tidak ada lagi yang ditanyakan', (tester) async {
      final u = await buka(tester);
      await tester.ensureVisible(catatan);
      await tester.enterText(catatan, 'Ringkas lagi.');
      await tester.pumpAndSettle();
      expect(_adaTanda(tester), isTrue);
      u.dunia.repo.isiAbstrakPertemuan(idProgramContoh, p.id, []);
      await tester.pumpAndSettle();
      await _backLangsung(tester, u.sebelum);
    });

    testWidgets('abstrak yang baru ditinjau sampai sebelum jawaban server: catatannya sudah tersimpan, jadi tidak ditanyakan', (tester) async {
      final u = await buka(tester);
      final jawaban = u.dunia.fungsi.tahan(Kontrak.callableKelolaAbstrak, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      await tester.ensureVisible(catatan);
      await tester.enterText(catatan, 'Ringkas lagi. ');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Tolak'));
      await tester.tap(find.text('Tolak'));
      await tester.pump();
      u.dunia.repo.isiAbstrakPertemuan(idProgramContoh, p.id, [
        fasil.buatAbstrak('uid-peserta-1', pertemuanId: p.id, status: StatusAbstrak.ditolak, catatan: 'Ringkas lagi.'),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Sudah ditinjau (1)'), findsOneWidget);
      jawaban.complete({'poin': 0});
      await tester.pumpAndSettle();
      expect(_adaTanda(tester), isFalse);

      // Peserta mengirim ulang selagi layarnya masih terbuka: kolomnya kosong, bukan berisi catatan penolakan tadi.
      u.dunia.repo.isiAbstrakPertemuan(idProgramContoh, p.id, [fasil.buatAbstrak('uid-peserta-1', pertemuanId: p.id)]);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(catatan).controller?.text, '');
      await _backLangsung(tester, u.sebelum);
    });

    testWidgets('catatan peninjau abstrak: Back peramban bertanya dulu', (tester) async {
      final u = await buka(tester);
      await tester.ensureVisible(catatan);
      await tester.enterText(catatan, 'Ringkas lagi dengan bahasamu sendiri.');
      await tester.pumpAndSettle();
      await _backBertanya(tester, sebelum: u.sebelum, isian: find.text('Ringkas lagi dengan bahasamu sendiri.'));
    });

    testWidgets('catatan peninjau abstrak: tombol kembali bertanya, dan sesudah ditinjau tidak bertanya lagi', (tester) async {
      final u = await buka(tester);
      u.dunia.fungsi.atur(Kontrak.callableKelolaAbstrak, {'poin': 0}, aksi: Kontrak.aksiKelolaAbstrakTinjau);
      await tester.ensureVisible(catatan);
      await tester.enterText(catatan, 'Ringkas lagi.');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Batal');
      expect(find.text('Ringkas lagi.'), findsOneWidget);
      await ketuk(tester, find.text('Tolak'));
      expect(find.text('Abstrak Budi S. ditolak.'), findsOneWidget);
      await _backLangsung(tester, u.sebelum);
    });
  });

  testWidgets('layar QR seminar: Back peramban di Mode layar bersama hanya menutup mode itu', (tester) async {
    const lokasi = '${Rute.adminProgram}/$idSeminar/qr';
    final dunia = await _mulai(
      tester,
      admin: true,
      sekarang: sekarangSeminar,
      awal: Rute.adminProgram,
      tambahan: [
        layarNyalaProvider.overrideWithValue(fasil.LayarNyalaPalsu()),
        asalAplikasiProvider.overrideWithValue(fasil.asalUji),
      ],
    );
    dunia.repo
      ..isiProgram(idSeminar, seminarContoh())
      ..isiPendaftarProgram(idSeminar, pendaftarSeminarContoh());
    dunia.fungsi.atur(
      Kontrak.callableKodeAbsen,
      fasil.jawabanKode(sekarangMs: sekarangSeminar.millisecondsSinceEpoch, absenSampaiMs: DateTime.utc(2027, 3, 6, 5).millisecondsSinceEpoch),
    );
    final sebelum = _entri(tester);
    await _dorong(tester, lokasi);
    await ketuk(tester, tombolBank('Mode layar bersama'));
    expect(find.byTooltip('Keluar dari mode layar bersama'), findsOneWidget);

    await _keEntri(tester, sebelum);
    expect(_lokasi(tester), lokasi);
    expect(find.byTooltip('Keluar dari mode layar bersama'), findsNothing);
    expect(find.byType(KodeQr), findsOneWidget);
    await _backLangsung(tester, sebelum);
  });

  // Detail yang memenuhi layar ponsel terasa seperti halaman sendiri: Back menutupnya lebih dulu, bukan meninggalkan halaman di
  // belakangnya (A-194). Di layar lebar bentuknya dialog biasa dan Back tetap meninggalkan halamannya.
  group('detail pengguna', () {
    final cari = find.descendant(of: find.byKey(const ValueKey('cari-pengguna')), matching: find.byType(TextField));

    Future<RouteInformation> buka(WidgetTester tester, {double lebar = 390}) async {
      final dunia = await _mulai(
        tester,
        admin: true,
        lebar: lebar,
        awal: Rute.adminProgram,
        tambahan: [
          semuaPenggunaProvider.overrideWith((ref) => Stream.value([penggunaContoh(uid: 's1', nama: 'Siti Contoh'), penggunaContoh(uid: 's2', nama: 'Tono Contoh')])),
          semuaPendaftaranAdminProvider.overrideWith((ref) async => [buatPeserta('s1', nama: 'Siti Contoh')]),
        ],
      );
      dunia.fungsi.aturDengan(
        Kontrak.callableAmbilFoto,
        (data) => {
          'foto': [
            for (final uid in data['uids'] as List) {'uid': uid, 'status': 'kosong'},
          ],
        },
        aksi: Kontrak.aksiAmbilFotoAkunAdmin,
      );
      dunia.repo
        ..isiPendaftarProgram(idProgramContoh, [buatPeserta('s1', nama: 'Siti Contoh')])
        ..isiCatatanInternal(idProgramContoh, 's1', null);
      final sebelum = _entri(tester);
      await _ke(tester, Rute.adminPengguna);
      await tester.enterText(cari, 'siti');
      await tester.pumpAndSettle();
      await ketuk(tester, find.text('Siti Contoh'));
      expect(find.byType(DetailPengguna), findsOneWidget);
      return sebelum;
    }

    testWidgets('ponsel: Back peramban menutup detail dan kata carinya tetap; Back berikutnya meninggalkan halaman', (tester) async {
      final sebelum = await buka(tester);
      await _keEntri(tester, sebelum);
      expect(find.byType(DetailPengguna), findsNothing);
      expect(_lokasi(tester), Rute.adminPengguna);
      expect(tester.widget<TextField>(cari).controller!.text, 'siti');
      await _keEntri(tester, sebelum);
      expect(_lokasi(tester), Rute.adminProgram);
    });

    testWidgets('ponsel: pendaftaran di detail membuka orangnya di editor program; Back menutupnya, Back berikutnya ke hasil pencarian tadi (A-213)', (tester) async {
      await buka(tester);
      final pengguna = _entri(tester);
      await ketuk(tester, find.byIcon(Icons.chevron_right).last);
      expect(find.byType(DetailPengguna), findsNothing);
      final editor = Rute.adminProgramEditor(idProgramContoh, langkah: 'pendaftar', bagian: 'peserta/s1');
      expect(_lokasi(tester), editor);
      expect(find.byType(PanelDetailPendaftar), findsOneWidget);

      await _keEntri(tester, pengguna);
      expect(find.byType(PanelDetailPendaftar), findsNothing);
      expect(_lokasi(tester), editor);
      await _keEntri(tester, pengguna);
      expect(_lokasi(tester), Rute.adminPengguna);
      expect(tester.widget<TextField>(cari).controller!.text, 'siti');
      expect(find.text('Tono Contoh'), findsNothing);
    });

    testWidgets('layar lebar: Back peramban meninggalkan halaman', (tester) async {
      final sebelum = await buka(tester, lebar: 1280);
      await _backLangsung(tester, sebelum);
      expect(find.byType(DetailPengguna), findsNothing);
    });
  });

  group('panel detail pendaftar', () {
    const catatan = 'Lengkapi nama sekolahmu.';

    /// Panel pendaftar p1 di editor program, dengan catatan yang belum disimpan. Kembaliannya entri riwayat daftar program.
    Future<RouteInformation> buka(WidgetTester tester, {double lebar = 390}) async {
      // Tinggi: daftarnya dibangun malas, dan di ponsel uji (huruf lebar) barisnya di bawah layar pertama.
      final dunia = await _mulai(tester, admin: true, lebar: lebar, tinggi: 1600, awal: Rute.adminProgram);
      dunia.repo
        ..isiPendaftarProgram(idProgramContoh, [buatPeserta('p1')])
        ..isiCatatanInternal(idProgramContoh, 'p1', null);
      final sebelum = _entri(tester);
      await _ke(tester, Rute.adminProgramEditor(idProgramContoh, langkah: 'pendaftar'));
      await ketuk(tester, find.byKey(const ValueKey('baris-p1')));
      expect(find.byType(PanelDetailPendaftar), findsOneWidget);
      await isiKolom(tester, 'Catatan untuk pendaftar', catatan);
      await tester.pumpAndSettle();
      expect(_adaTanda(tester), isTrue);
      return sebelum;
    }

    testWidgets('ponsel: Back peramban bertanya "Buang catatan?" sekali, lalu hanya menutup panelnya', (tester) async {
      final sebelum = await buka(tester);
      final editor = _lokasi(tester);
      await _keEntri(tester, sebelum);
      expect(find.text('Buang catatan?'), findsOneWidget);
      expect(find.text(_judulDialog), findsNothing);
      // Pertanyaannya sendiri lapisan paling atas: Back menutupnya, sama dengan Batal.
      await _keEntri(tester, sebelum);
      expect(find.text('Buang catatan?'), findsNothing);
      expect(find.text(catatan), findsOneWidget);

      await _keEntri(tester, sebelum);
      await _jawab(tester, 'Buang');
      expect(find.byType(PanelDetailPendaftar), findsNothing);
      expect(_lokasi(tester), editor);
      expect(_adaTanda(tester), isFalse);
      await _backLangsung(tester, sebelum);
    });

    testWidgets('layar lebar: Back peramban bertanya sebelum meninggalkan editor', (tester) async {
      final sebelum = await buka(tester, lebar: 1280);
      await _backBertanya(tester, sebelum: sebelum, isian: find.text(catatan));
    });
  });

  // Langkah editor hanya berbeda di `?tab=`, jadi onExit rutenya tidak dipanggil: editornya sendiri yang menjaga.
  group('Kembali ke langkah sebelumnya di editor program', () {
    const info = '/admin/program/$idProgramContoh';

    testWidgets('detail pendaftar di ponsel: Kembali hanya menutup detailnya; Kembali berikutnya baru ke langkah sebelumnya', (tester) async {
      final riwayat = RiwayatPeramban(tester);
      final dunia = await _mulai(tester, admin: true, tinggi: 1600, awal: info);
      dunia.repo
        ..isiPendaftarProgram(idProgramContoh, [buatPeserta('p1')])
        ..isiCatatanInternal(idProgramContoh, 'p1', null);
      await ketuk(tester, find.byKey(const ValueKey('langkah-pendaftar')));
      final langkah = _lokasi(tester);
      expect(riwayat.judul.last, judulTab(Uri.parse(langkah)));
      await ketuk(tester, find.byKey(const ValueKey('baris-p1')));
      expect(find.byType(PanelDetailPendaftar), findsOneWidget);

      await riwayat.kembali(_router(tester));
      await tester.pumpAndSettle();
      expect(find.byType(PanelDetailPendaftar), findsNothing);
      expect(_lokasi(tester), langkah);
      expect(find.byKey(const ValueKey('baris-p1')), findsOneWidget);
      expect(riwayat.judul.last, 'Admin: Pendaftar | Portal Ayo Kuliah');

      await riwayat.kembali(_router(tester));
      await tester.pumpAndSettle();
      expect(_lokasi(tester), info);
      expect(find.byKey(const ValueKey('baris-p1')), findsNothing);
      expect(find.byType(LangkahInfo), findsOneWidget);
    });

    testWidgets('dialog berisian: bertanya dulu; Batal mempertahankan dialog dan langkahnya, Buang menutup dialognya', (tester) async {
      await _mulai(
        tester,
        admin: true,
        awal: info,
        tambahan: [semuaPenggunaProvider.overrideWith((ref) => Stream.value(const []))],
      );
      final sebelum = _entri(tester);
      await ketuk(tester, find.byKey(const ValueKey('langkah-sertifikat')));
      final langkah = _lokasi(tester);
      await ketuk(tester, find.text('Tambahan'));
      await ketuk(tester, tombolBank('Tambah sertifikat tambahan'));
      final nama = find.byKey(const ValueKey('tambahan-nama'));
      await tester.enterText(nama, 'Dr. Andi Contoh');
      await tester.pumpAndSettle();

      await _keEntri(tester, sebelum);
      expect(find.text('Pindah langkah?'), findsOneWidget);
      await _jawab(tester, 'Batal');
      expect(find.text('Dr. Andi Contoh'), findsOneWidget);
      expect(_lokasi(tester), langkah);

      await _keEntri(tester, sebelum);
      await _jawab(tester, 'Buang dan pindah');
      expect(nama, findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      expect(_lokasi(tester), info);
      expect(find.byType(LangkahInfo), findsOneWidget);
      expect(_adaTanda(tester), isFalse);
    });

    testWidgets('dialog tanpa tulisan ikut tertutup, tidak mengambang di langkah lain', (tester) async {
      await _mulai(
        tester,
        admin: true,
        awal: info,
        tambahan: [semuaPenggunaProvider.overrideWith((ref) => Stream.value(const []))],
      );
      final sebelum = _entri(tester);
      await ketuk(tester, find.byKey(const ValueKey('langkah-sertifikat')));
      await ketuk(tester, find.text('Tambahan'));
      await ketuk(tester, tombolBank('Tambah sertifikat tambahan'));
      expect(find.byKey(const ValueKey('tambahan-nama')), findsOneWidget);
      await _backLangsung(tester, sebelum);
      expect(find.byKey(const ValueKey('tambahan-nama')), findsNothing);
      expect(find.byType(LangkahInfo), findsOneWidget);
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

    testWidgets('Batal sesudah menu ditekan: riwayat browser tetap, jadi satu Back sudah bertanya lagi', (tester) async {
      final riwayat = RiwayatPeramban(tester);
      await _mulai(tester, admin: true, awal: editor);
      await isiKolom(tester, 'Judul', 'Judul yang diubah');
      await tester.pumpAndSettle();
      expect(riwayat.alamat, ['/admin/program', editor]);
      for (var i = 0; i < 3; i++) {
        await _ke(tester, '/admin/ujian');
        await _jawab(tester, 'Batal');
      }
      expect(riwayat.alamat, ['/admin/program', editor]);
      await riwayat.kembali(_router(tester));
      await tester.pumpAndSettle();
      expect(find.text(_judulDialog), findsOneWidget);
      await _jawab(tester, 'Buang');
      expect(riwayat.alamat, ['/admin/program']);
      expect(riwayat.judul, ['Admin: Program | Portal Ayo Kuliah']);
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

    testWidgets('Pesan penerimaan: Back peramban selagi menulis bertanya dulu, dan sekali saja walau langkahnya juga berubah', (tester) async {
      final dunia = await _mulai(tester, admin: true, awal: '/admin/program');
      dunia.repo.isiKabarProgramAdmin(idProgramContoh, const []);
      final sebelum = _entri(tester);
      await _ke(tester, Rute.adminProgramEditor(idProgramContoh, langkah: 'pendaftaran'));
      await isiKolom(tester, 'Kuota peserta (${Kontrak.batasKuotaMin} sampai ${Kontrak.batasKuotaMaks})', '41');
      await tester.pumpAndSettle();
      expect(_adaTanda(tester), isTrue, reason: 'langkah Pendaftaran sendiri sudah berubah');
      await ketuk(tester, find.byKey(const ValueKey('buat-penerimaan-peserta')));
      await tester.enterText(find.byKey(const ValueKey('judul-penerimaan')), 'Selamat bergabung di kelas');
      await tester.pumpAndSettle();
      await _backBertanya(tester, sebelum: sebelum, isian: find.text('Selamat bergabung di kelas'));
    });

    testWidgets('Sertifikat tambahan: Back peramban selagi mengisi bertanya dulu', (tester) async {
      final dunia = await _mulai(
        tester,
        admin: true,
        awal: '/admin/program',
        tambahan: [semuaPenggunaProvider.overrideWith((ref) => Stream.value(const []))],
      );
      dunia.fungsi
        ..atur(Kontrak.callableKelolaKabar, {'jenis': 'bimbel', 'terpotong': false, 'calon': const []}, aksi: Kontrak.aksiKelolaKabarSertifikatCalon)
        ..atur(Kontrak.callableKelolaKabar, {'terpotong': false, 'sertifikat': const []}, aksi: Kontrak.aksiKelolaKabarSertifikatDaftar);
      final sebelum = _entri(tester);
      await _ke(tester, Rute.adminProgramEditor(idProgramContoh, langkah: 'sertifikat'));
      await ketuk(tester, find.text('Tambahan'));
      await ketuk(tester, tombolBank('Tambah sertifikat tambahan'));
      expect(_adaTanda(tester), isFalse);
      await tester.enterText(find.byKey(const ValueKey('tambahan-nama')), 'Dr. Andi Contoh');
      await tester.pumpAndSettle();
      await _backBertanya(tester, sebelum: sebelum, isian: find.text('Dr. Andi Contoh'));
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
