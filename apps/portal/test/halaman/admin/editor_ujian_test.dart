import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/admin_shell.dart';
import 'package:portal/halaman/admin/editor_soal.dart';
import 'package:portal/halaman/admin/editor_ujian.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/fungsi.dart';
import 'package:portal/rute.dart';
import 'package:portal/rute_bimbel/rute_path.dart';
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart';
import 'package:portal/widget/bilah_aksi.dart';

import '../../bimbel/bantu/bantu_telusur.dart' show kotakPesan;
import '../../bimbel/bantu/fixture_bimbel.dart' show jamTetap;
import '../../bimbel/rute/bantu_rute.dart';
import 'bantu_tryout.dart';

// Editor tryout admin (Pengaturan, Subtes & soal): suntingan Pengaturan bertahan saat pindah tab dan saat editor soal dibuka,
// tombol Simpan menempel di bawah, dan rute `/admin/ujian/:id` menahan navigasi yang akan membuang suntingan. Rute diambil
// dari `tabelRute()` aplikasi (tanpa kerangka admin kecuali diminta), jadi `onExit` yang diuji sama dengan yang dipakai.

const _judulDialog = 'Buang perubahan?';
const _editor = '/admin/ujian/u1';
final _simpan = find.byKey(const ValueKey('simpan-pengaturan'));

Soal _soal() => const Soal(
  id: 's1',
  subtesId: 'pk',
  urutan: 1,
  tipe: TipeSoal.pg,
  teks: 'Berapakah 2 + 2?',
  opsi: [Opsi('a', '3'), Opsi('b', '4'), Opsi('c', '5')],
  kunciPg: 'b',
);

/// Callable palsu. Seperti di server, tryout yang dihapus hilang dari [_repo] sebelum jawabannya sampai.
class _Fungsi implements LayananFungsi {
  _Fungsi(this._repo);

  final RepoTryoutPalsu _repo;
  final List<String> dihapus = [];

  /// Penolakan server (null = berhasil).
  GalatBimbel? galat;

  @override
  Future<void> hapusTryout(String ujianId) async {
    dihapus.add(ujianId);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (galat case final g?) throw g;
    _repo.kirimUjian(null);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Rute `/admin/ujian` beserta anaknya dari tabel rute aplikasi.
GoRoute _ruteTryout() => tabelRute()
    .whereType<ShellRoute>()
    .expand((s) => s.routes)
    .whereType<GoRoute>()
    .firstWhere((r) => r.path == Rute.adminUjian);

late GoRouter _router;
late _Fungsi _fungsi;

/// [kerangka]: di dalam [AdminShell] seperti di portal, yang Scaffold-nya menggambar pesan bawah.
Future<RepoTryoutPalsu> _pasang(WidgetTester tester, {double lebar = 1280, double tinggi = 800, bool kerangka = false}) async {
  final repo = RepoTryoutPalsu([_soal()]);
  addTearDown(repo.tutup);
  _fungsi = _Fungsi(repo);
  _router = GoRouter(
    initialLocation: _editor,
    routes: [
      if (kerangka)
        ShellRoute(
          builder: (context, state, child) => AdminShell(lokasi: state.matchedLocation, child: child),
          routes: [_ruteTryout()],
        )
      else
        _ruteTryout(),
      GoRoute(path: Rute.adminProgram, builder: (context, state) => const Scaffold(body: Text('daftar program'))),
    ],
  );
  await pasangRouter(tester, _router, [
    repoProvider.overrideWithValue(repo),
    fungsiProvider.overrideWithValue(_fungsi),
    penggunaPalsu(null),
    detakProvider.overrideWith((ref) => Stream.value(DateTime.utc(2027, 4, 1))),
    jamTetap(DateTime.utc(2027, 4, 1)),
  ], lebar: lebar, tinggi: tinggi);
  return repo;
}

PenandaSuntingan _penanda(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(suntinganBelumDisimpanProvider);

TextField _kolomJudul(WidgetTester tester) => tester.widget<TextField>(find.widgetWithText(TextField, 'Judul'));

Future<void> _ubahJudul(WidgetTester tester, [String judul = 'Tryout Diubah']) async {
  await tester.enterText(find.widgetWithText(TextField, 'Judul'), judul);
  await tester.pumpAndSettle();
}

Future<void> _ketukTab(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(Tab, label));
  await tester.pumpAndSettle();
}

Future<void> _ke(WidgetTester tester, String lokasi) async {
  _router.go(lokasi);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  testWidgets('ponsel 390x844: Simpan terlihat tanpa menggulir, dengan keterangan keadaan', (tester) async {
    await _pasang(tester, lebar: 390, tinggi: 844);
    expect(find.text('Semua perubahan tersimpan.'), findsOneWidget);
    expect(tester.widget<FilledButton>(_simpan).onPressed, isNull);
    expect(find.descendant(of: _simpan, matching: find.text('Tersimpan')), findsOneWidget);

    await _ubahJudul(tester);
    expect(find.text('Ada perubahan yang belum disimpan.'), findsOneWidget);
    expect(find.descendant(of: _simpan, matching: find.text('Simpan perubahan')), findsOneWidget);
    final kotak = tester.getRect(_simpan);
    expect(kotak.top, greaterThanOrEqualTo(0));
    expect(kotak.bottom, lessThanOrEqualTo(844));
    expect(_simpan.hitTestable(), findsOneWidget, reason: 'tombol bisa diketuk tanpa menggulir');
    expect(tester.takeException(), isNull);
  });

  testWidgets('simpan: data terkirim, keterangan kembali tersimpan, tanda dilepas', (tester) async {
    final repo = await _pasang(tester);
    await _ubahJudul(tester);
    expect(_penanda(tester).adaDi(_editor), isTrue);
    expect(_penanda(tester).adaDi('$_editor/soal/s1'), isFalse, reason: 'lingkup tanda = rute editor tryout');
    await tester.tap(_simpan);
    await tester.pumpAndSettle();
    expect(repo.pembaruan, [
      {'judul': 'Tryout Diubah'},
    ]);
    expect(find.text('Semua perubahan tersimpan.'), findsOneWidget);
    expect(_penanda(tester).ada, isFalse);
  });

  testWidgets('simpan gagal: pesan ramah, perubahan tetap ditandai', (tester) async {
    final repo = await _pasang(tester);
    repo.galatPerbarui = Exception('jaringan putus');
    await _ubahJudul(tester);
    await tester.tap(_simpan);
    await tester.pumpAndSettle();
    expect(find.textContaining('Gagal menyimpan: '), findsOneWidget);
    expect(find.textContaining('Exception'), findsNothing);
    expect(_penanda(tester).adaDi(_editor), isTrue);
  });

  for (final (lebar, tinggi) in const [(390.0, 844.0), (1280.0, 800.0)]) {
    testWidgets('pesan tampil di atas bilah Simpan, bukan menutupinya ($lebar x $tinggi)', (tester) async {
      final repo = await _pasang(tester, lebar: lebar, tinggi: tinggi, kerangka: true);
      // Setiap simpanan berikutnya ditekan selama pesan sebelumnya masih tampil.
      Future<void> simpanLalu(Finder pesan, String sebab) async {
        await tester.tap(_simpan);
        await tester.pumpAndSettle();
        expect(pesan, findsOneWidget);
        final bilah = tester.getTopLeft(find.byType(BilahAksi)).dy;
        expect(kotakPesan(tester).bottom, lessThanOrEqualTo(bilah), reason: sebab);
        expect(kotakPesan(tester).bottom, greaterThan(bilah - 40), reason: '$sebab: tepat di atas bilah, bukan di tengah layar');
      }

      await _ubahJudul(tester, '');
      await simpanLalu(find.text('Judul tidak boleh kosong.'), 'isian salah');
      repo.galatPerbarui = Exception('jaringan putus');
      await _ubahJudul(tester);
      await simpanLalu(find.textContaining('Gagal menyimpan: '), 'gagal menyimpan');
      repo.galatPerbarui = null;
      await simpanLalu(find.text('Pengaturan tersimpan.'), 'tersimpan');
    });
  }

  testWidgets('suntingan Pengaturan bertahan saat pindah ke tab lain lalu kembali', (tester) async {
    await _pasang(tester);
    await _ubahJudul(tester);
    await _ketukTab(tester, 'Subtes & soal');
    expect(find.text('Tambah soal'), findsOneWidget);
    await _ketukTab(tester, 'Pengaturan');
    expect(_kolomJudul(tester).controller!.text, 'Tryout Diubah');
    expect(find.text('Ada perubahan yang belum disimpan.'), findsOneWidget);
  });

  testWidgets('go() dari menu dengan suntingan: dialog; Batal tetap, Buang pindah', (tester) async {
    await _pasang(tester);
    await _ubahJudul(tester);

    await _ke(tester, Rute.adminProgram);
    expect(find.text(_judulDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Batal'));
    await tester.pumpAndSettle();
    expect(_router.state.uri.toString(), _editor);
    expect(_kolomJudul(tester).controller!.text, 'Tryout Diubah');

    await _ke(tester, Rute.adminProgram);
    expect(find.text(_judulDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
    await tester.pumpAndSettle();
    expect(find.text('daftar program'), findsOneWidget);
    expect(find.byType(HalamanEditorUjian), findsNothing);
    expect(_penanda(tester).ada, isFalse);
  });

  testWidgets('langsung ke tryout lain yang sudah pernah dibuka: suntingan yang dibuang tidak terbawa ke sana', (tester) async {
    final repo = await _pasang(tester);
    repo.ujian = ujianContoh(id: 'u2');
    await _ke(tester, '/admin/ujian/u2');
    await _ubahJudul(tester);
    await _ke(tester, _editor);
    await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
    await tester.pumpAndSettle();
    expect(_router.state.uri.path, _editor);
    expect(_kolomJudul(tester).controller!.text, 'Tryout Contoh');
    expect(find.text('Semua perubahan tersimpan.'), findsOneWidget);
    expect(_penanda(tester).ada, isFalse);
  });

  testWidgets('tanpa suntingan: pindah tanpa dialog; pindah tab lewat ?tab= juga tanpa dialog', (tester) async {
    await _pasang(tester);
    await _ke(tester, '$_editor?tab=soal');
    expect(find.text('Tambah soal'), findsOneWidget);
    await _ke(tester, Rute.adminProgram);
    expect(find.text(_judulDialog), findsNothing);
    expect(find.text('daftar program'), findsOneWidget);
  });

  testWidgets('Pengaturan berubah, buka soal, simpan soal: kembali ke ?tab=soal tanpa dialog dan suntingan tetap', (tester) async {
    final repo = await _pasang(tester);
    await _ubahJudul(tester);
    await _ketukTab(tester, 'Subtes & soal');
    await tester.tap(find.text('Berapakah 2 + 2?'));
    await tester.pumpAndSettle();
    expect(find.byType(HalamanEditorSoal), findsOneWidget);
    expect(find.text(_judulDialog), findsNothing, reason: 'membuka rute anak tidak meninggalkan editor tryout');

    await tester.enterText(find.widgetWithText(TextField, 'Pertanyaan').first, 'Berapakah 3 + 3?');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
    await tester.pumpAndSettle();
    expect(repo.disimpan.single.teks, 'Berapakah 3 + 3?');
    expect(find.text(_judulDialog), findsNothing);
    expect(_router.state.uri.path, _editor);
    expect(_router.state.uri.queryParameters['tab'], 'soal');
    expect(find.byType(HalamanEditorSoal), findsNothing);
    expect(find.text('Tambah soal'), findsOneWidget, reason: 'tab Subtes & soal yang terbuka');

    await _ketukTab(tester, 'Pengaturan');
    expect(_kolomJudul(tester).controller!.text, 'Tryout Diubah');
    expect(_penanda(tester).adaDi(_editor), isTrue);
  });

  testWidgets('editor soal dengan suntingan, lalu menu: satu dialog saja', (tester) async {
    await _pasang(tester);
    await _ketukTab(tester, 'Subtes & soal');
    await tester.tap(find.text('Berapakah 2 + 2?'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Pertanyaan').first, 'Diubah');
    await tester.pumpAndSettle();
    await _ke(tester, Rute.adminProgram);
    expect(find.text(_judulDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
    await tester.pumpAndSettle();
    expect(find.text(_judulDialog), findsNothing, reason: 'rute editor tryout tidak bertanya atas suntingan soal');
    expect(find.text('daftar program'), findsOneWidget);
  });

  testWidgets('bacaan yang belum disimpan, lalu menu: satu dialog saja walau Pengaturan juga berubah; Batal mempertahankan tulisannya (A-194)', (tester) async {
    await _pasang(tester);
    await _ubahJudul(tester);
    await _ketukTab(tester, 'Subtes & soal');
    await tester.tap(find.text('Tambah bacaan'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Judul bacaan'), 'Teks tentang sampah plastik');
    await tester.pumpAndSettle();

    await _ke(tester, Rute.adminProgram);
    expect(find.text(_judulDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Batal').last);
    await tester.pumpAndSettle();
    expect(find.text('Teks tentang sampah plastik'), findsOneWidget);

    await _ke(tester, Rute.adminProgram);
    await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
    await tester.pumpAndSettle();
    expect(find.text(_judulDialog), findsNothing);
    expect(find.text('daftar program'), findsOneWidget);
    expect(find.text('Teks tentang sampah plastik'), findsNothing);
    expect(_penanda(tester).ada, isFalse);
  });

  testWidgets('bacaan yang belum disimpan dijaga juga saat Pengaturan tidak berubah; sesudah tersimpan tidak bertanya (A-194)', (tester) async {
    final repo = await _pasang(tester);
    await _ketukTab(tester, 'Subtes & soal');
    await tester.tap(find.text('Tambah bacaan'));
    await tester.pumpAndSettle();
    expect(_penanda(tester).ada, isFalse);
    await tester.enterText(find.widgetWithText(TextField, 'Judul bacaan'), 'Teks 1');
    await tester.pumpAndSettle();
    expect(_penanda(tester).adaDi(_editor), isTrue);
    await tester.enterText(find.byType(TextField).last, 'Isi bacaan satu.');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
    await tester.pumpAndSettle();
    expect(repo.stimulusTersimpan.single.judul, 'Teks 1');
    expect(find.byType(AlertDialog), findsNothing);
    expect(_penanda(tester).ada, isFalse);
  });

  group('hapus tryout', () {
    final tombol = find.widgetWithText(TextButton, 'Hapus tryout');

    Future<void> tekanHapus(WidgetTester tester) async {
      await tester.ensureVisible(tombol);
      await tester.pumpAndSettle();
      await tester.tap(tombol);
      await tester.pumpAndSettle();
    }

    testWidgets('tidak ada dialog buang perubahan, lalu kembali ke daftar dengan pesan walau alirannya kosong lebih dulu', (tester) async {
      await _pasang(tester);
      await _ubahJudul(tester);
      await tekanHapus(tester);
      expect(find.text('Hapus tryout?'), findsOneWidget);
      expect(
        find.text('Tryout "Tryout Contoh" beserta semua soal, bacaan, gambar, dan percobaan admin akan dihapus permanen.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
      await tester.pumpAndSettle(const Duration(milliseconds: 60));
      expect(_fungsi.dihapus, ['u1']);
      expect(find.text(_judulDialog), findsNothing);
      expect(_router.state.uri.toString(), Rute.adminUjian);
      expect(find.byType(HalamanEditorUjian), findsNothing);
      expect(find.text('Tryout tidak ditemukan.'), findsNothing);
      expect(find.text('Tryout dihapus.'), findsOneWidget);
    });

    testWidgets('selama server menghapus, tombolnya mati; ditolak server: alasannya tampil dan suntingan tetap ada', (tester) async {
      await _pasang(tester);
      await _ubahJudul(tester);
      _fungsi.galat = const GalatBimbel(kode: 'failed-precondition', pesan: 'Tryout yang sudah dikerjakan peserta tidak bisa dihapus.');
      await tekanHapus(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
      await tester.pump();
      expect(_fungsi.dihapus, ['u1']);
      expect(find.text('Menghapus tryout...'), findsOneWidget);
      expect(tombol, findsNothing);
      await tester.pumpAndSettle(const Duration(milliseconds: 60));
      expect(find.text('Tryout yang sudah dikerjakan peserta tidak bisa dihapus.'), findsOneWidget);
      expect(tester.widget<TextButton>(tombol).onPressed, isNotNull);
      expect(_router.state.uri.path, _editor);
      expect(_kolomJudul(tester).controller!.text, 'Tryout Diubah');
      expect(_penanda(tester).adaDi(_editor), isTrue);
    });
  });

  testWidgets('galat memuat tryout: pesan ramah, tombol kembali, dan Coba lagi', (tester) async {
    final repo = RepoTryoutPalsu([_soal()]);
    addTearDown(repo.tutup);
    _router = GoRouter(initialLocation: _editor, routes: [_ruteTryout()]);
    addTearDown(_router.dispose);
    var gagal = true;
    aturLayar(tester, 1280, 800);
    await tester.pumpWidget(
      ProviderScope(
        // Tanpa coba ulang otomatis Riverpod: galat tetap tampil sampai tombol Coba lagi diketuk.
        retry: (_, _) => null,
        overrides: [
          repoProvider.overrideWithValue(repo),
          penggunaPalsu(null),
          ujianProvider.overrideWith((ref, id) => gagal ? Stream<Ujian?>.error(Exception('jaringan putus')) : Stream.value(ujianContoh())),
        ],
        child: MaterialApp.router(routerConfig: _router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Exception'), findsNothing);
    expect(find.byType(BackButton), findsOneWidget);
    gagal = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(Tab, 'Pengaturan'), findsOneWidget);
  });
}
