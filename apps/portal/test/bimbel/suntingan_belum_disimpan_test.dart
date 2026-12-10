import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/auth/masuk.dart';
import 'package:portal/halaman/bimbel/admin/editor_program.dart';
import 'package:portal/halaman/bimbel/banksoal/halaman_editor_soal_saya.dart';
import 'package:portal/layanan/auth.dart';
import 'package:portal/layanan/bimbel/tulis_bank.dart';
import 'package:portal/rute.dart';
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart';

import 'admin/bantu_langkah.dart' show fungsiEditor;
import 'banksoal/bantu_bank.dart';
import 'bantu/fake_fungsi_bimbel.dart';
import 'bantu/fake_repo_bimbel.dart';
import 'bantu/fixture_bimbel.dart';
import 'rute/bantu_rute.dart';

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

class _Dunia {
  final FakeRepoBimbel repo = FakeRepoBimbel()..isiProgramTerbit(const []);
  // Editor program memanggil `kesiapan` saat dibuka; fungsi palsu ketat menolak callable yang belum diprogram.
  final FakeFungsiBimbel fungsi = fungsiEditor();
  final FakeTulisBank tulis = FakeTulisBank();
  final StreamController<User?> _auth = StreamController<User?>.broadcast();
  User? akun;
  Pengguna? profil;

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
Future<_Dunia> _mulai(WidgetTester tester, {bool admin = false, String? awal}) async {
  final dunia = _Dunia();
  addTearDown(dunia.repo.tutup);
  addTearDown(dunia._auth.close);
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
          return Stream<Pengguna?>.value(u == null ? null : dunia.profil);
        }),
        layananAuthProvider.overrideWithValue(_LayananAuthPalsu(dunia)),
        tulisBankProvider.overrideWithValue(dunia.tulis),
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

Future<void> _ubahSoal(WidgetTester tester, [String teks = 'Berapakah 3 + 4?']) async {
  await isiKolom(tester, 'Pertanyaan', teks);
  await tester.pumpAndSettle();
}

Future<void> _jawab(WidgetTester tester, String tombol) async {
  await tester.tap(find.widgetWithText(tombol == 'Batal' ? TextButton : FilledButton, tombol));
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
