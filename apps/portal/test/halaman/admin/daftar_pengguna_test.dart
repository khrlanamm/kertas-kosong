import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider, programAdminProvider, repoBimbelProvider;
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/admin/daftar_pengguna.dart';
import 'package:portal/halaman/admin/pengguna/penyedia_pengguna.dart';
import 'package:portal/halaman/bimbel/admin/kabar/hasil_kabar.dart' show pengunduhByteProvider;
import 'package:portal/layanan/repo.dart';
import 'package:portal/tema.dart' show buatTema;

import '../../bimbel/admin/pendaftar/bantu_seleksi.dart' show pngKecilBase64;
import '../../bimbel/bantu/bantu_telusur.dart' show paragraf, periksaNamaTombol;
import '../../bimbel/bantu/fake_fungsi_bimbel.dart';
import '../../bimbel/bantu/fake_repo_bimbel.dart';
import '../../bimbel/bantu/fixture_bimbel.dart' show UserPalsu, authPalsu, muatFontPortal, temaUji;
import '../../bimbel/rute/bantu_rute.dart';

// Daftar pengguna admin: cari, chip peran berhitungan, ringkasan "Menampilkan X dari Y pengguna." yang mengikuti filter,
// kosong-saring, baris dua lapis (kontak, profil), galat ramah, ubah peran; A-182: Foto Profil terbaru berkelompok, label
// pendaftaran, satu baris filter yang tidak bisa bertentangan, detail, dan ekspor ZIP (xlsx + foto).

class _RepoPeran implements Repo {
  final List<(String, Peran)> peran = [];
  Object? galat;

  @override
  Future<void> aturPeran(String uid, Peran p) async {
    if (galat != null) throw galat!;
    peran.add((uid, p));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _tiga = [
  const Pengguna(
    uid: 'a1',
    nama: 'Ani Admin',
    email: 'ani@contoh.id',
    peran: Peran.admin,
    noHp: '0811',
    instagram: 'ani.admin',
  ),
  const Pengguna(
    uid: 's1',
    nama: 'Budi Siswa',
    email: 'budi@contoh.id',
    peran: Peran.siswa,
    noHp: '0812',
    jenjang: 'sma',
    sekolah: 'SMA Contoh 1',
    kelas: 'XII',
    kota: 'Kota Malang',
  ),
  const Pengguna(uid: 's2', nama: 'Citra Siswa', email: 'citra@contoh.id', peran: Peran.siswa, kota: 'Surabaya', adaFoto: true),
];

final _program = [
  ProgramBimbel(id: 'b1', jenis: JenisProgram.bimbel, judul: 'Bimbel UTBK 2027', status: StatusProgram.terbit),
  ProgramBimbel(id: 'sem', jenis: JenisProgram.seminar, judul: 'Seminar Ayo Kuliah', status: StatusProgram.terbit),
];

final _pendaftaran = [
  PendaftarProgram.dariMap('s2', {'programId': 'b1', 'jenis': 'bimbel', 'peran': 'fasilitator', 'status': 'diterima'}),
  PendaftarProgram.dariMap('s1', {'programId': 'b1', 'jenis': 'bimbel', 'peran': 'peserta', 'status': 'menunggu'}),
  PendaftarProgram.dariMap('s1', {'programId': 'sem', 'jenis': 'seminar', 'status': 'diterima'}),
];

/// Halaman Pengguna di samping editor program palsu, untuk tes yang berpindah halaman.
GoRouter _router() {
  final router = GoRouter(
    initialLocation: '/admin/pengguna',
    routes: [
      GoRoute(path: '/admin/pengguna', builder: (context, state) => const HalamanDaftarPengguna()),
      GoRoute(path: '/admin/program/:id', builder: (context, state) => const Scaffold(body: Text('Editor program'))),
    ],
  );
  addTearDown(router.dispose);
  return router;
}

class _Pasang {
  _Pasang(this.repo, this.fungsi, this.unduhan);

  final _RepoPeran repo;
  final FakeFungsiBimbel fungsi;
  final List<(String, Uint8List)> unduhan;
}

/// Jawab `ambilFoto.akunAdmin`: uid berfoto `s2` dapat PNG kecil, lainnya kosong.
Map<String, Object?> _jawabFoto(Map<String, Object?> data) => {
  'foto': [
    for (final u in (data['uids'] as List).cast<String>())
      u == 's2' ? {'uid': u, 'status': 'ada', 'tipe': 'image/png', 'base64': pngKecilBase64} : {'uid': u, 'status': 'kosong'},
  ],
};

/// [repoProgram]: daftar program dibaca lewat repo palsu ini dan `programAdminProvider` yang asli, seperti di portal. Bawaannya
/// [_program] apa adanya. [router]: pasang lewat rute (lihat [_router]). [akun]: akun yang masuk; [pendaftaran]: pembaca
/// pendaftaran semua program, bawaannya [_pendaftaran]. [jawabFoto]: jawaban `ambilFoto.akunAdmin`.
Future<_Pasang> _pasang(
  WidgetTester tester, {
  List<Override> sumber = const [],
  FakeRepoBimbel? repoProgram,
  GoRouter? router,
  Stream<User?>? akun,
  Future<List<PendaftarProgram>> Function()? pendaftaran,
  Map<String, Object?> Function(Map<String, Object?> data) jawabFoto = _jawabFoto,
  bool tunggu = true,
  double lebar = 1280,
  double tinggi = 800,
  double skala = 1.0,
}) async {
  final repo = _RepoPeran();
  final fungsi = FakeFungsiBimbel()..aturDengan(Kontrak.callableAmbilFoto, jawabFoto, aksi: Kontrak.aksiAmbilFotoAkunAdmin);
  final unduhan = <(String, Uint8List)>[];
  aturLayar(tester, lebar, tinggi);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        repoProvider.overrideWithValue(repo),
        penggunaPalsu(null),
        fungsiBimbelProvider.overrideWithValue(fungsi),
        if (repoProgram == null) ...[
          if (akun == null) authPalsu(null) else authProvider.overrideWith((ref) => akun),
          programAdminProvider.overrideWith((ref) => Stream.value(_program)),
        ] else ...[
          authPalsu('a1'),
          repoBimbelProvider.overrideWithValue(repoProgram),
        ],
        semuaPendaftaranAdminProvider.overrideWith((ref) => pendaftaran == null ? Future.value(_pendaftaran) : pendaftaran()),
        pengunduhByteProvider.overrideWithValue((nama, data, {mime = 'application/octet-stream'}) async => unduhan.add((nama, data))),
        if (sumber.isEmpty) semuaPenggunaProvider.overrideWith((ref) => Stream.value(_tiga)),
        ...sumber,
      ],
      child: router == null
          ? MaterialApp(theme: temaUji, builder: skalaBuilder(skala), home: const HalamanDaftarPengguna())
          : MaterialApp.router(theme: temaUji, builder: skalaBuilder(skala), routerConfig: router),
    ),
  );
  if (tunggu) await tester.pumpAndSettle();
  return _Pasang(repo, fungsi, unduhan);
}

Finder _chip(String kunci) => find.byKey(ValueKey('filter-$kunci'));

/// Label chip filter (teks pertama di dalam chip).
String _label(WidgetTester tester, String kunci) => tester.widget<Text>(find.descendant(of: _chip(kunci), matching: find.byType(Text)).first).data!;

/// Angka akun di satu pilihan menu yang sedang terbuka.
String _jumlah(WidgetTester tester, String item) =>
    tester.widget<Text>(find.descendant(of: find.byKey(ValueKey(item)), matching: find.byType(Text)).last).data!;

/// Buka menu [chip]. Di ponsel chip yang belum aktif baru tampil sesudah filternya dibuka.
Future<void> _buka(WidgetTester tester, String chip) async {
  if (_chip(chip).evaluate().isEmpty) {
    await tester.tap(_chip('buka'));
    await tester.pumpAndSettle();
  }
  await tester.tap(_chip(chip));
  await tester.pumpAndSettle();
}

Future<void> _pilih(WidgetTester tester, String chip, String item) async {
  await _buka(tester, chip);
  await tester.tap(find.byKey(ValueKey(item)));
  await tester.pumpAndSettle();
}

/// Ketuk Ekspor lalu [pilihan] di dialognya.
Future<void> _ekspor(WidgetTester tester, String pilihan) async {
  await tester.tap(find.byKey(const ValueKey('ekspor-pengguna')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(pilihan));
  await tester.pumpAndSettle();
}

Future<void> _cari(WidgetTester tester, String teks) async {
  await tester.enterText(find.byKey(const ValueKey('cari-pengguna')), teks);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await muatFontPortal();
  });

  testWidgets('menu Program: terbaru dulu, dan status selain terbit disebut supaya judul yang sama bisa dibedakan', (tester) async {
    ProgramBimbel bimbel(String id, String judul, StatusProgram status, int tahun) =>
        ProgramBimbel(id: id, jenis: JenisProgram.bimbel, judul: judul, status: status, dibuat: DateTime.utc(tahun));
    final repoProgram = FakeRepoBimbel()
      ..isiProgramAdmin([
        bimbel('a-lama', 'Bimbel Ayo Kuliah 2025', StatusProgram.selesai, 2025),
        bimbel('b-terbit', 'Bimbel Ayo Kuliah 2027', StatusProgram.terbit, 2026),
        bimbel('c-draf', 'Bimbel Ayo Kuliah 2027', StatusProgram.draf, 2027),
      ]);
    addTearDown(repoProgram.tutup);
    temaUji = buatTema();
    addTearDown(() => temaUji = null);
    await _pasang(tester, repoProgram: repoProgram, lebar: 360, tinggi: 740);
    await _buka(tester, 'program');
    Finder label(String id) => find.descendant(of: find.byKey(ValueKey('filter-program-$id')), matching: find.byType(Text)).first;
    expect(tester.widget<Text>(label('c-draf')).data, 'Bimbel Ayo Kuliah 2027 (draf)');
    expect(tester.widget<Text>(label('b-terbit')).data, 'Bimbel Ayo Kuliah 2027');
    expect(tester.widget<Text>(label('a-lama')).data, 'Bimbel Ayo Kuliah 2025 (selesai)');
    final y = [for (final id in ['c-draf', 'b-terbit', 'a-lama']) tester.getTopLeft(label(id)).dy];
    expect(y, orderedEquals([...y]..sort()));
    for (final id in ['c-draf', 'a-lama']) {
      expect(paragraf(tester, label(id)).didExceedMaxLines, isFalse, reason: 'status di ujung judul terpotong di ponsel');
    }
    await tester.tap(label('c-draf'));
    await tester.pumpAndSettle();
    expect(_label(tester, 'program'), 'Program: Bimbel Ayo Kuliah 2027 (draf)');
  });

  testWidgets('satu baris filter; menu peran akun berhitungan; ringkasan mengikuti filter', (tester) async {
    await _pasang(tester);
    expect(find.text('Cari nama, kontak, sekolah, kota'), findsOneWidget);
    expect(find.textContaining('Saringan'), findsNothing);
    expect(find.byType(ExpansionTile), findsNothing, reason: 'tidak ada panel filter kedua');
    expect(_label(tester, 'peran-akun'), 'Peran akun');
    expect(find.text('Menampilkan 3 dari 3 pengguna.'), findsOneWidget);

    await _buka(tester, 'peran-akun');
    expect(_jumlah(tester, 'filter-peran-akun-semua'), '3');
    expect(_jumlah(tester, 'filter-peran-akun-siswa'), '2');
    expect(_jumlah(tester, 'filter-peran-akun-admin'), '1');
    await tester.tap(find.byKey(const ValueKey('filter-peran-akun-siswa')));
    await tester.pumpAndSettle();
    expect(_label(tester, 'peran-akun'), 'Peran akun: Anggota', reason: 'tentor dan fasilitator juga termasuk');
    await _buka(tester, 'peran-akun');
    await tester.tap(find.byKey(const ValueKey('filter-peran-akun-admin')));
    await tester.pumpAndSettle();
    expect(_label(tester, 'peran-akun'), 'Peran akun: Admin');
    expect(find.text('Ani Admin'), findsOneWidget);
    expect(find.text('Budi Siswa'), findsNothing);
    expect(find.text('Menampilkan 1 dari 3 pengguna.'), findsOneWidget);

    // Hapus lewat tombol x di chip.
    await tester.tap(find.byTooltip('Hapus filter Peran akun'));
    await tester.pumpAndSettle();
    expect(_label(tester, 'peran-akun'), 'Peran akun');
    expect(find.text('Menampilkan 3 dari 3 pengguna.'), findsOneWidget);
  });

  testWidgets('cari: angka menu dan ringkasan ikut; tidak cocok lalu Tampilkan semua', (tester) async {
    await _pasang(tester);
    await _cari(tester, 'malang');
    expect(find.text('Budi Siswa'), findsOneWidget);
    expect(find.text('Citra Siswa'), findsNothing);
    expect(find.text('Menampilkan 1 dari 3 pengguna.'), findsOneWidget);
    await _buka(tester, 'peran-akun');
    expect(_jumlah(tester, 'filter-peran-akun-semua'), '1');
    expect(_jumlah(tester, 'filter-peran-akun-admin'), '0');
    await tester.tap(find.byKey(const ValueKey('filter-peran-akun-admin')));
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada yang cocok'), findsOneWidget);
    await tester.tap(find.text('Tampilkan semua'));
    await tester.pumpAndSettle();
    expect(find.text('Menampilkan 3 dari 3 pengguna.'), findsOneWidget);
    expect(_label(tester, 'peran-akun'), 'Peran akun');
  });

  testWidgets('subjudul dua baris: kontak lalu profil', (tester) async {
    await _pasang(tester);
    expect(find.text('budi@contoh.id · 0812'), findsOneWidget);
    expect(find.text('Siswa SMA · SMA Contoh 1 · Kelas XII · Kota Malang'), findsOneWidget);
    expect(find.text('ani@contoh.id · 0811 · @ani.admin'), findsOneWidget);
    expect(find.text('citra@contoh.id'), findsOneWidget);
    expect(find.text('Surabaya'), findsOneWidget);
  });

  testWidgets('tinggal di luar negeri: kartu menulis kota tinggalnya, bukan kota asalnya (A-213)', (tester) async {
    await _pasang(tester, sumber: [
      semuaPenggunaProvider.overrideWith(
        (ref) => Stream.value(const [
          Pengguna(uid: 'l1', nama: 'Jose', email: 'jose@contoh.id', peran: Peran.siswa, negara: 'Malaysia', kotaLuar: 'Kuala Lumpur', kota: 'Kabupaten Gresik'),
          Pengguna(uid: 'l2', nama: 'Lama', email: 'lama@contoh.id', peran: Peran.siswa, negara: 'Jepang', kota: 'Kota Batu'),
        ]),
      ),
    ]);
    expect(find.text('Kuala Lumpur, Malaysia'), findsOneWidget);
    expect(find.text('Jepang'), findsOneWidget, reason: 'akun lama tanpa kota luar negeri');
    expect(find.textContaining('Kabupaten Gresik'), findsNothing);
    expect(find.textContaining('Kota Batu'), findsNothing);
  });

  for (final lebar in [390.0, 1280.0]) {
    testWidgets('pembaca layar, lebar $lebar: menu peran akun menyebut orangnya (A-205)', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester, lebar: lebar, tinggi: 1600);
      periksaNamaTombol(['Peran akun Ani Admin\nAdmin', 'Peran akun Budi Siswa\nAnggota', 'Peran akun Citra Siswa\nAnggota']);
      final menu = find.semantics.byLabel('Peran akun Budi Siswa\nAnggota');
      tester.semantics.tap(menu);
      await tester.pumpAndSettle();
      expect(find.text('Admin'), findsWidgets, reason: 'menunya terbuka');
      semantik.dispose();
    });
  }

  testWidgets('ubah peran: konfirmasi, simpan; galat tampil ramah', (tester) async {
    final repo = (await _pasang(tester)).repo;
    await tester.tap(find.byType(DropdownButton<Peran>).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Admin').last);
    await tester.pumpAndSettle();
    expect(find.text('Jadikan admin?'), findsOneWidget);
    // Email ikut tertulis supaya tidak salah orang, dan isinya menyebut data pribadi yang terbuka (A-222).
    expect(
      find.text(
        'Budi Siswa (budi@contoh.id) akan bisa melihat dan mengunduh data pribadi dan foto semua akun, mengelola semua program, pendaftar, '
        'tryout, bank soal, dan kabar, serta mengubah peran akun lain. Jadikan admin hanya panitia yang memerlukannya.\n\n'
        'Berandanya menjadi panel admin. Bila ia juga memegang kelas, tautan Meet, rekaman, dan materinya diatur dari halaman pertemuan lewat langkah Pemantauan.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Ubah peran'));
    await tester.pumpAndSettle();
    expect(repo.peran.single, ('s1', Peran.admin));
    expect(find.text('Peran Budi Siswa diubah.'), findsOneWidget);

    repo.galat = Exception('permission-denied');
    await tester.tap(find.byType(DropdownButton<Peran>).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Admin').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Ubah peran'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Gagal mengubah peran: '), findsOneWidget);
    expect(find.textContaining('Exception'), findsNothing);
  });

  group('admin menjadi anggota biasa (A-213)', () {
    Future<void> jadikanAnggota(WidgetTester tester, int urutan) async {
      await tester.ensureVisible(find.byType(DropdownButton<Peran>).at(urutan));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<Peran>).at(urutan));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anggota').last);
      await tester.pumpAndSettle();
    }

    testWidgets('satu-satunya admin ditolak, tanpa dialog dan tanpa menulis apa pun', (tester) async {
      final repo = (await _pasang(tester, akun: Stream.value(UserPalsu('a1')))).repo;
      await jadikanAnggota(tester, 0);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Kamu satu-satunya admin. Jadikan orang lain admin dulu.'), findsOneWidget);
      expect(repo.peran, isEmpty);
      expect(tester.widget<DropdownButton<Peran>>(find.byType(DropdownButton<Peran>).first).value, Peran.admin);
    });

    testWidgets('ada admin lain: dialog seperti biasa, dan akun sendiri disebut akibatnya', (tester) async {
      final repo = (await _pasang(
        tester,
        akun: Stream.value(UserPalsu('a1')),
        sumber: [semuaPenggunaProvider.overrideWith((ref) => Stream.value([..._tiga, const Pengguna(uid: 'a2', nama: 'Dodi Admin', email: 'dodi@contoh.id', peran: Peran.admin)]))],
      )).repo;
      await jadikanAnggota(tester, 0);
      expect(find.text('Jadikan anggota biasa?'), findsOneWidget, reason: 'tentor dan fasilitator juga termasuk');
      expect(find.text('Ani Admin tidak lagi bisa membuka panel admin. Ini akun kamu sendiri, dan hanya admin lain yang bisa mengembalikannya.'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(repo.peran, isEmpty);

      await jadikanAnggota(tester, 3);
      expect(find.text('Dodi Admin tidak lagi bisa membuka panel admin.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Ubah peran'));
      await tester.pumpAndSettle();
      expect(repo.peran.single, ('a2', Peran.siswa));
    });
  });

  testWidgets('galat memuat: pesan ramah dan Coba lagi', (tester) async {
    var gagal = true;
    await _pasang(tester, sumber: [
      semuaPenggunaProvider.overrideWith((ref) => gagal ? Stream<List<Pengguna>>.error(Exception('unavailable')) : Stream.value(_tiga)),
    ]);
    expect(find.textContaining('Exception'), findsNothing);
    gagal = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Ani Admin'), findsOneWidget);
  });

  testWidgets('kosong: Belum ada pengguna', (tester) async {
    await _pasang(tester, sumber: [semuaPenggunaProvider.overrideWith((ref) => Stream.value(const <Pengguna>[]))]);
    expect(find.text('Belum ada pengguna'), findsOneWidget);
    expect(find.text('Akun yang sudah melengkapi profil tampil di sini.'), findsOneWidget);
  });

  testWidgets('tidak ada yang cocok: menyebut akun yang belum selesai mendaftar (A-213)', (tester) async {
    await _pasang(tester);
    await _cari(tester, 'tidak ada orangnya');
    expect(
      find.text('Coba kata lain atau hapus filter. Akun yang belum selesai mendaftar (email belum diverifikasi atau profil belum diisi) tidak tampil di sini.'),
      findsOneWidget,
    );
  });

  testWidgets('Foto Profil terbaru: hanya akun berfoto, satu panggilan akunAdmin; label pendaftaran per akun', (tester) async {
    final p = await _pasang(tester);
    final panggil = p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkunAdmin);
    expect(panggil.length, 1);
    expect(panggil.single.data['uids'], ['s2']);
    expect(find.bySemanticsLabel('Foto profil Citra Siswa'), findsOneWidget);
    expect(find.text('Bimbel UTBK 2027 · Fasilitator · Diterima'), findsOneWidget);
    expect(find.text('Seminar Ayo Kuliah · Seminar · Diterima'), findsOneWidget);
    expect(find.text('Bimbel UTBK 2027 · Peserta · Menunggu verifikasi'), findsOneWidget);
  });

  // Satu gangguan jaringan dulu membuat sepuluh orang tampak belum berfoto sampai halamannya ditutup.
  group('foto yang gagal dimuat (A-213)', () {
    testWidgets('gagal sekali: dicoba lagi dengan sendirinya', (tester) async {
      var sisa = 1;
      final p = await _pasang(tester, jawabFoto: (data) => sisa-- > 0 ? throw Exception('unavailable') : _jawabFoto(data));
      expect(find.bySemanticsLabel('Foto profil Citra Siswa'), findsOneWidget);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto).length, 2);
    });

    testWidgets('gagal terus: ditandai, tidak seperti yang belum berfoto, dan bisa dicoba lagi di detailnya', (tester) async {
      var gagal = true;
      final p = await _pasang(tester, jawabFoto: (data) => gagal ? throw Exception('unavailable') : _jawabFoto(data));
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto).length, 2);
      expect(find.bySemanticsLabel('Foto Citra Siswa gagal dimuat'), findsOneWidget);
      expect(find.byIcon(Icons.sync_problem), findsOneWidget);

      await tester.tap(find.text('Citra Siswa'));
      await tester.pumpAndSettle();
      expect(find.text('Foto gagal dimuat.'), findsOneWidget);
      gagal = false;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Foto gagal dimuat.'), findsNothing);
      expect(find.descendant(of: find.byType(Dialog), matching: find.bySemanticsLabel('Foto profil Citra Siswa')), findsOneWidget);
      expect(find.byIcon(Icons.sync_problem), findsNothing, reason: 'kartunya ikut');

      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Budi Siswa'));
      await tester.pumpAndSettle();
      expect(find.text('Foto gagal dimuat.'), findsNothing, reason: 'belum punya foto');
    });

    testWidgets('halaman ditutup selagi menunggu: tidak dicoba lagi', (tester) async {
      final p = await _pasang(tester, jawabFoto: (_) => throw Exception('unavailable'), tunggu: false);
      await tester.pump(const Duration(milliseconds: 100));
      int panggilan() => p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto).length;
      expect(panggilan(), 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      expect(panggilan(), 1);
    });
  });

  testWidgets('filter program: fasilitator di satu program bimbel', (tester) async {
    await _pasang(tester);
    await _buka(tester, 'program');
    expect(find.text('Bimbel'), findsOneWidget, reason: 'judul kelompok');
    expect(_jumlah(tester, 'filter-program-b1'), '2');
    expect(_jumlah(tester, 'filter-program-seminar'), '1');
    expect(_jumlah(tester, 'filter-program-belum'), '1');
    await tester.tap(find.byKey(const ValueKey('filter-program-b1')));
    await tester.pumpAndSettle();
    expect(_label(tester, 'program'), 'Program: Bimbel UTBK 2027');
    expect(find.text('Menampilkan 2 dari 3 pengguna.'), findsOneWidget);
    // Filter program menyembunyikan label pendaftaran program lain.
    expect(find.text('Seminar Ayo Kuliah · Seminar · Diterima'), findsNothing);

    await _pilih(tester, 'peran-program', 'filter-peran-program-fasilitator');
    expect(find.text('Menampilkan 1 dari 3 pengguna.'), findsOneWidget);
    expect(find.text('Citra Siswa'), findsOneWidget);
    expect(find.text('Ekspor (1)'), findsOneWidget);
    expect(_label(tester, 'peran-program'), 'Peran: Fasilitator');

    await tester.tap(find.byKey(const ValueKey('filter-hapus-semua')));
    await tester.pumpAndSettle();
    expect(find.text('Menampilkan 3 dari 3 pengguna.'), findsOneWidget);
    expect(find.byKey(const ValueKey('filter-hapus-semua')), findsNothing);
  });

  testWidgets('filter tidak bisa bertentangan: seminar tanpa peran, peran menyempitkan ke bimbel, belum mendaftar tanpa status', (tester) async {
    await _pasang(tester);
    // Peran dipilih saat semua program: lingkup ikut menjadi semua bimbel.
    await _pilih(tester, 'peran-program', 'filter-peran-program-peserta');
    expect(_label(tester, 'program'), 'Program: Semua bimbel');
    expect(find.text('Budi Siswa'), findsOneWidget);

    // Pilih seminar: chip peran hilang dan peran yang tadi dipilih ikut terhapus.
    await _pilih(tester, 'program', 'filter-program-sem');
    expect(_label(tester, 'program'), 'Program: Seminar Ayo Kuliah');
    expect(_chip('peran-program'), findsNothing);
    expect(find.text('Menampilkan 1 dari 3 pengguna.'), findsOneWidget);

    // Belum mendaftar: status pendaftaran tidak berarti, chipnya hilang.
    await _pilih(tester, 'status-pendaftaran', 'filter-status-pendaftaran-diterima');
    await _pilih(tester, 'program', 'filter-program-belum');
    expect(_label(tester, 'program'), 'Belum mendaftar program');
    expect(_chip('status-pendaftaran'), findsNothing);
    expect(_chip('peran-program'), findsNothing);
    expect(find.text('Ani Admin'), findsOneWidget);
    expect(find.text('Menampilkan 1 dari 3 pengguna.'), findsOneWidget);
  });

  testWidgets('filter akun: pendidikan, jenis kelamin, foto', (tester) async {
    await _pasang(tester);
    await _pilih(tester, 'foto', 'filter-foto-ada');
    expect(_label(tester, 'foto'), 'Foto profil: ada');
    expect(find.text('Citra Siswa'), findsOneWidget);
    expect(find.text('Menampilkan 1 dari 3 pengguna.'), findsOneWidget);
    await _pilih(tester, 'jenjang', 'filter-jenjang-sma');
    expect(find.text('Tidak ada yang cocok'), findsOneWidget);
  });

  testWidgets('filter "Belum diisi": akun yang jenis kelamin atau status pendidikannya kosong (A-213)', (tester) async {
    await _pasang(tester, sumber: [
      semuaPenggunaProvider.overrideWith(
        (ref) => Stream.value(const [
          Pengguna(uid: 'lengkap', nama: 'Lengkap', email: 'a@contoh.id', peran: Peran.siswa, jenjang: 'sma', jenisKelamin: 'perempuan'),
          Pengguna(uid: 'lama', nama: 'Akun Lama', email: 'b@contoh.id', peran: Peran.siswa, jenjang: 's1'),
          Pengguna(uid: 'kosong', nama: 'Profil Kosong', email: 'c@contoh.id', peran: Peran.siswa),
        ]),
      ),
    ]);
    await _buka(tester, 'jenis-kelamin');
    expect(_jumlah(tester, 'filter-jenis-kelamin-kosong'), '2');
    await tester.tap(find.byKey(const ValueKey('filter-jenis-kelamin-kosong')));
    await tester.pumpAndSettle();
    expect(_label(tester, 'jenis-kelamin'), 'Jenis kelamin: belum diisi');
    expect(find.text('Lengkap'), findsNothing);
    expect(find.text('Akun Lama'), findsOneWidget);
    await _pilih(tester, 'jenjang', 'filter-jenjang-kosong');
    expect(_label(tester, 'jenjang'), 'Pendidikan: belum diisi');
    expect(find.text('Akun Lama'), findsNothing);
    expect(find.text('Profil Kosong'), findsOneWidget);
    for (final f in ['Jenis kelamin', 'Status pendidikan']) {
      await tester.tap(find.byTooltip('Hapus filter $f'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Menampilkan 3 dari 3 pengguna.'), findsOneWidget);
  });

  testWidgets('menu yang dibuka dengan mouse: Escape menutupnya, panah bawah dan Enter memilih (A-213)', (tester) async {
    await _pasang(tester);
    await tester.tap(_chip('program'), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('filter-program-b1')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('filter-program-b1')), findsNothing);
    expect(_label(tester, 'program'), 'Program', reason: 'filternya tidak berubah');

    // Panah berpindah dari pilihan yang sedang berlaku, tidak ke tombol halaman yang tertutup menunya.
    for (final harapan in ['Foto profil: ada', 'Foto profil: belum ada']) {
      await tester.tap(_chip('foto'), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      for (final tombol in [LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.enter]) {
        await tester.sendKeyEvent(tombol);
        await tester.pumpAndSettle();
      }
      expect(_label(tester, 'foto'), harapan);
    }
  });

  // Tujuh chip memakan lima baris di 390 px, jadi kartu pertama dulu baru mulai di tengah layar.
  group('ponsel: filter dilipat (A-213)', () {
    const semuaChip = ['peran-akun', 'program', 'peran-program', 'status-pendaftaran', 'jenjang', 'jenis-kelamin', 'foto'];

    testWidgets('390 x 844: dua kartu terlihat tanpa menggulir', (tester) async {
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      await _pasang(tester, lebar: 390, tinggi: 844);
      for (final k in semuaChip) {
        expect(_chip(k), findsNothing, reason: k);
      }
      // Menu bawah admin memakai 80 dp dari layar itu.
      expect(tester.getRect(find.byKey(const ValueKey('pengguna-s1'))).bottom, lessThanOrEqualTo(844 - 80));
      expect(find.text('Cari nama, kontak, sekolah, kota'), findsOneWidget);
      expect(paragraf(tester, find.text('Cari nama, kontak, sekolah, kota')).didExceedMaxLines, isFalse);
    });

    testWidgets('dibuka, dipilih, lalu ditutup: chip yang aktif tetap tampil dan bisa dihapus', (tester) async {
      await _pasang(tester, lebar: 390, tinggi: 844);
      await tester.tap(find.text('Filter'));
      await tester.pumpAndSettle();
      for (final k in semuaChip) {
        expect(_chip(k), findsOneWidget, reason: k);
      }
      await _pilih(tester, 'program', 'filter-program-b1');
      await tester.tap(find.text('Tutup filter'));
      await tester.pumpAndSettle();
      expect(_label(tester, 'program'), 'Program: Bimbel UTBK 2027');
      for (final k in semuaChip.where((k) => k != 'program')) {
        expect(_chip(k), findsNothing, reason: k);
      }
      expect(find.text('Menampilkan 2 dari 3 pengguna.'), findsOneWidget);
      // Chip yang aktif langsung bisa diganti tanpa membuka semuanya.
      await _pilih(tester, 'program', 'filter-program-sem');
      expect(find.text('Menampilkan 1 dari 3 pengguna.'), findsOneWidget);
      await tester.tap(find.byTooltip('Hapus filter Program'));
      await tester.pumpAndSettle();
      expect(_chip('program'), findsNothing);
      expect(find.text('Menampilkan 3 dari 3 pengguna.'), findsOneWidget);
    });

    testWidgets('layar lebar: semua chip langsung tampil, tanpa tombol Filter', (tester) async {
      await _pasang(tester);
      expect(_chip('buka'), findsNothing);
      for (final k in semuaChip) {
        expect(_chip(k), findsOneWidget, reason: k);
      }
    });
  });

  group('kembali dari satu pendaftaran (A-213)', () {
    testWidgets('alamatnya menunjuk orang dan perannya; pencarian dan filter masih sama sesudah kembali', (tester) async {
      final router = _router();
      await _pasang(tester, router: router);
      await _cari(tester, 'siswa');
      await _pilih(tester, 'peran-program', 'filter-peran-program-fasilitator');
      await _pilih(tester, 'program', 'filter-program-b1');
      await tester.tap(find.text('Citra Siswa'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Bimbel UTBK 2027'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bimbel UTBK 2027'));
      await tester.pumpAndSettle();
      expect(find.text('Editor program'), findsOneWidget);
      expect(router.state.uri.toString(), '/admin/program/b1?tab=pendaftar&bagian=fasilitator%2Fs2');

      router.go('/admin/pengguna');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'siswa');
      expect(_label(tester, 'program'), 'Program: Bimbel UTBK 2027');
      expect(_label(tester, 'peran-program'), 'Peran: Fasilitator');
      expect(find.text('Menampilkan 1 dari 3 pengguna.'), findsOneWidget);
      expect(find.text('Citra Siswa'), findsOneWidget);
      expect(find.text('Budi Siswa'), findsNothing);

      // "Tampilkan semua" juga mengosongkan yang diingat.
      await _cari(tester, 'tidak ada orangnya');
      await tester.tap(find.text('Tampilkan semua'));
      await tester.pumpAndSettle();
      router.go('/admin/program/b1');
      await tester.pumpAndSettle();
      router.go('/admin/pengguna');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      expect(find.text('Menampilkan 3 dari 3 pengguna.'), findsOneWidget);
    });

    testWidgets('akun lain tidak mewarisi pencarian dan filternya', (tester) async {
      final akun = StreamController<User?>();
      // Tidak ditunggu: close() baru selesai bila alirannya sempat didengar.
      addTearDown(() => unawaited(akun.close()));
      akun.add(UserPalsu('admin1'));
      final router = _router();
      await _pasang(tester, router: router, akun: akun.stream);
      await _cari(tester, 'budi');
      await _pilih(tester, 'peran-akun', 'filter-peran-akun-siswa');
      router.go('/admin/program/b1');
      await tester.pumpAndSettle();
      akun.add(UserPalsu('admin2'));
      await tester.pumpAndSettle();
      router.go('/admin/pengguna');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      expect(_label(tester, 'peran-akun'), 'Peran akun');
      expect(find.text('Menampilkan 3 dari 3 pengguna.'), findsOneWidget);
    });

    for (final (pilihan, cocok, tidak) in [('filter-program-b1', 'Budi Siswa', 'Ani Admin'), ('filter-program-belum', 'Ani Admin', 'Budi Siswa')]) {
      testWidgets('$pilihan: selama pendaftaran dibaca ulang tidak ada kartu dan tidak ditulis "Tidak ada yang cocok"', (tester) async {
        final baca = <Completer<List<PendaftarProgram>>>[];
        final router = _router();
        await _pasang(tester, router: router, pendaftaran: () {
          baca.add(Completer());
          if (baca.length == 1) baca.first.complete(_pendaftaran);
          return baca.last.future;
        });
        await _pilih(tester, 'program', pilihan);
        router.go('/admin/program/b1');
        await tester.pumpAndSettle();
        router.go('/admin/pengguna');
        await tester.pumpAndSettle();
        void belumBisaDinilai() {
          expect(find.text('Tidak ada yang cocok'), findsNothing);
          expect(find.textContaining('Menampilkan '), findsNothing);
          expect(find.textContaining('Ekspor ('), findsNothing);
          expect(find.text(cocok), findsNothing);
          expect(find.text(tidak), findsNothing);
        }

        expect(find.text('Memuat pendaftaran program...'), findsOneWidget);
        belumBisaDinilai();
        baca.last.completeError(Exception('unavailable'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Pendaftaran program gagal dimuat: '), findsOneWidget);
        belumBisaDinilai();
        await tester.tap(find.text('Coba lagi'));
        await tester.pump();
        baca.last.complete(_pendaftaran);
        await tester.pumpAndSettle();
        expect(find.text(cocok), findsOneWidget);
        expect(find.text(tidak), findsNothing);
      });
    }

    testWidgets('waktu bacanya ditulis, dan Muat ulang membaca pendaftaran yang baru masuk (A-203)', (tester) async {
      var dibaca = 0;
      Completer<List<PendaftarProgram>>? tunda;
      await _pasang(tester, pendaftaran: () async {
        dibaca++;
        return dibaca == 1 ? const [] : await (tunda = Completer<List<PendaftarProgram>>()).future;
      });
      final waktu = find.textContaining(RegExp(r'^Pendaftaran dibaca pukul \d\d\.\d\d WIB\.$'));
      expect(waktu, findsOneWidget);
      expect(find.text('Ekspor (3)'), findsOneWidget);
      await _pilih(tester, 'program', 'filter-program-belum');
      expect(find.text('Menampilkan 3 dari 3 pengguna.'), findsOneWidget, reason: 'belum satu pun terbaca mendaftar');

      await tester.tap(find.text('Muat ulang'));
      await tester.pump();
      await tester.pump();
      expect(dibaca, 2);
      expect(find.text('Memuat pendaftaran program...'), findsOneWidget);
      expect(waktu, findsNothing);
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('ekspor-pengguna'))).onPressed, isNull);
      tunda!.complete(_pendaftaran);
      await tester.pumpAndSettle();
      expect(waktu, findsOneWidget);
      expect(find.text('Menampilkan 1 dari 3 pengguna.'), findsOneWidget);
    });

    testWidgets('tanpa filter pendaftaran, akunnya langsung tampil selagi pendaftaran dibaca', (tester) async {
      final tunda = Completer<List<PendaftarProgram>>();
      await _pasang(tester, pendaftaran: () => tunda.future);
      expect(find.text('Memuat pendaftaran program...'), findsOneWidget);
      expect(find.text('Budi Siswa'), findsOneWidget);
      expect(find.text('Menampilkan 3 dari 3 pengguna.'), findsOneWidget);
      tunda.complete(_pendaftaran);
      await tester.pumpAndSettle();
      expect(find.text('Memuat pendaftaran program...'), findsNothing);
    });
  });

  testWidgets('ketuk kartu: detail profil dan pendaftaran', (tester) async {
    await _pasang(tester);
    await tester.tap(find.text('Budi Siswa'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Pendaftaran (2)'), findsOneWidget);
    expect(find.text('SMA Contoh 1'), findsWidgets);
    expect(find.text('Belum ada foto profil'), findsOneWidget);
    expect(find.descendant(of: find.byType(Dialog), matching: find.text('Anggota')), findsOneWidget);
    await tester.tap(find.byTooltip('Tutup'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('ekspor: ZIP berisi xlsx dan foto akun berfoto, nama berkas dirujuk di lembar', (tester) async {
    final p = await _pasang(tester);
    await _ekspor(tester, 'Data dan foto (ZIP)');
    expect(p.unduhan.length, 1);
    expect(p.unduhan.single.$1, matches(RegExp(r'^data-pengguna-\d{4}-\d{2}-\d{2}\.zip$')));
    final arsip = ZipDecoder().decodeBytes(p.unduhan.single.$2);
    expect(arsip.files.map((f) => f.name), ['data-pengguna.xlsx', 'foto/0003_citra-siswa.png']);
    final xlsx = ZipDecoder().decodeBytes(arsip.findFile('data-pengguna.xlsx')!.content as List<int>);
    final lembar = String.fromCharCodes(xlsx.findFile('xl/worksheets/sheet1.xml')!.content as List<int>);
    expect(lembar, contains('HYPERLINK(&quot;foto/0003_citra-siswa.png&quot;'));
    expect(find.text('Ekspor 3 pengguna dengan 1 foto siap diunduh.'), findsOneWidget);
  });

  // Satu pengambilan foto yang gagal dulu membuang semua foto yang sudah terambil, dan data tidak bisa diekspor tanpa foto.
  group('ekspor saat foto gagal atau tidak diperlukan (A-213)', () {
    List<Pengguna> berfoto(int n) => [for (var i = 1; i <= n; i++) Pengguna(uid: 'f$i', nama: 'Orang $i', email: 'o$i@contoh.id', peran: Peran.siswa, adaFoto: true)];
    Map<String, Object?> semuaAda(Map<String, Object?> data) => {
      'foto': [for (final u in data['uids'] as List) {'uid': u, 'status': 'ada', 'tipe': 'image/png', 'base64': pngKecilBase64}],
    };
    List<String> uids(Map<String, Object?> data) => (data['uids'] as List).cast<String>();

    /// Halaman dengan [n] akun berfoto. Yang dikembalikan kedua: uid tiap panggilan foto sesudah avatar di layar dimuat.
    /// [gagal] menentukan panggilan ekspor yang gagal.
    Future<(_Pasang, List<List<String>>)> pasang(WidgetTester tester, int n, {required bool Function(List<String> uids) gagal}) async {
      final p = await _pasang(tester, sumber: [semuaPenggunaProvider.overrideWith((ref) => Stream.value(berfoto(n)))], jawabFoto: semuaAda);
      final panggilan = <List<String>>[];
      p.fungsi.aturDengan(Kontrak.callableAmbilFoto, (data) {
        panggilan.add(uids(data));
        if (gagal(panggilan.last)) throw Exception('unavailable');
        return semuaAda(data);
      }, aksi: Kontrak.aksiAmbilFotoAkunAdmin);
      return (p, panggilan);
    }

    /// Lewati jeda sebelum mencoba lagi: 4 detik (1 + 3) per kelompok yang gagal terus. Tidak lebih lama, supaya pesannya masih tampil.
    Future<void> tungguUlang(WidgetTester tester, int detik) async {
      for (var i = 0; i < detik; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pumpAndSettle();
    }

    /// Isi lembar Pengguna di berkas xlsx [byte].
    String lembarPengguna(List<int> byte) => utf8.decode(ZipDecoder().decodeBytes(byte).findFile('xl/worksheets/sheet1.xml')!.content as List<int>);

    testWidgets('satu kelompok gagal dua kali lalu berhasil: semua foto ada', (tester) async {
      var sisa = 2;
      final (p, panggilan) = await pasang(tester, 12, gagal: (u) => u.first == 'f11' && sisa-- > 0);
      await _ekspor(tester, 'Data dan foto (ZIP)');
      await tungguUlang(tester, 5);
      expect([for (final u in panggilan) u.first], ['f1', 'f11', 'f11', 'f11'], reason: 'dua kali dicoba lagi');
      expect(ZipDecoder().decodeBytes(p.unduhan.single.$2).files.length, 13);
      expect(find.text('Ekspor 12 pengguna dengan 12 foto siap diunduh.'), findsOneWidget);
    });

    testWidgets('satu kelompok gagal terus: ekspornya tetap jadi, dan yang kurang ditandai', (tester) async {
      final (p, panggilan) = await pasang(tester, 25, gagal: (u) => u.first == 'f11');
      await _ekspor(tester, 'Data dan foto (ZIP)');
      await tungguUlang(tester, 5);
      expect([for (final u in panggilan) u.first], ['f1', 'f11', 'f11', 'f11', 'f21']);
      final arsip = ZipDecoder().decodeBytes(p.unduhan.single.$2);
      expect(arsip.files.where((f) => f.name.startsWith('foto/')).length, 15);
      final lembar = lembarPengguna(arsip.findFile('data-pengguna.xlsx')!.content as List<int>);
      expect('gagal diambil</t>'.allMatches(lembar).length, 10);
      expect(find.text('Ekspor 25 pengguna dengan 15 foto siap diunduh. 10 foto gagal diambil, lihat kolom File foto.'), findsOneWidget);
    });

    testWidgets('koneksi mati: sesudah dua kelompok gagal berturut-turut sisanya tidak dicoba', (tester) async {
      final (p, panggilan) = await pasang(tester, 45, gagal: (_) => true);
      await _ekspor(tester, 'Data dan foto (ZIP)');
      await tungguUlang(tester, 9);
      expect([for (final u in panggilan) u.first], ['f1', 'f1', 'f1', 'f11', 'f11', 'f11']);
      expect('gagal diambil</t>'.allMatches(lembarPengguna(ZipDecoder().decodeBytes(p.unduhan.single.$2).findFile('data-pengguna.xlsx')!.content as List<int>)).length, 45);
      expect(find.text('Ekspor 45 pengguna dengan 0 foto siap diunduh. 45 foto gagal diambil, lihat kolom File foto.'), findsOneWidget);
    });

    testWidgets('Batal selagi menunggu percobaan berikutnya: tidak ada yang diunduh', (tester) async {
      final (p, panggilan) = await pasang(tester, 25, gagal: (u) => u.first == 'f11');
      await tester.tap(find.byKey(const ValueKey('ekspor-pengguna')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Data dan foto (ZIP)'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 250));
      }
      expect(find.text('Mengambil foto 10/25'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tungguUlang(tester, 20);
      expect(panggilan.length, 2);
      expect(p.unduhan, isEmpty);
      expect(find.textContaining('siap diunduh'), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('Data saja: berkas Excel tanpa mengambil foto; kolom File foto tetap memberi tahu siapa yang punya', (tester) async {
      final (p, panggilan) = await pasang(tester, 25, gagal: (_) => true);
      await _ekspor(tester, 'Data saja (Excel)');
      expect(panggilan, isEmpty);
      expect(p.unduhan.single.$1, matches(RegExp(r'^data-pengguna-\d{4}-\d{2}-\d{2}\.xlsx$')));
      expect('>ada</t>'.allMatches(lembarPengguna(p.unduhan.single.$2)).length, 25);
      expect(find.text('Ekspor 25 pengguna siap diunduh.'), findsOneWidget);
    });

    testWidgets('tanpa akun berfoto: langsung berkas Excel, tanpa pertanyaan', (tester) async {
      final p = await _pasang(tester);
      await _pilih(tester, 'foto', 'filter-foto-belum');
      await tester.tap(find.byKey(const ValueKey('ekspor-pengguna')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(p.unduhan.single.$1, endsWith('.xlsx'));
      expect(lembarPengguna(p.unduhan.single.$2), isNot(contains('>ada</t>')));
      expect(find.text('Ekspor 2 pengguna siap diunduh.'), findsOneWidget);
    });

    testWidgets('Batal di pilihannya: tidak terjadi apa-apa', (tester) async {
      final p = await _pasang(tester);
      final awal = p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto).length;
      await _ekspor(tester, 'Batal');
      expect(find.byType(AlertDialog), findsNothing);
      expect(p.unduhan, isEmpty);
      expect(p.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto).length, awal);
    });

    for (final (lebar, tinggi) in ukuranLayar) {
      testWidgets('pilihannya utuh di $lebar x $tinggi, skala teks 2', (tester) async {
        await _pasang(tester, lebar: lebar, tinggi: tinggi, skala: 2);
        await tester.ensureVisible(find.byKey(const ValueKey('ekspor-pengguna')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('ekspor-pengguna')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (final t in ['Data dan foto (ZIP)', 'Data saja (Excel)', 'Batal']) {
          await tester.ensureVisible(find.text(t));
          await tester.pumpAndSettle();
          expect(find.text(t).hitTestable(), findsOneWidget, reason: t);
          expect(paragraf(tester, find.text(t)).didExceedMaxLines, isFalse, reason: t);
        }
      });
    }
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        await _pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
        expect(tester.takeException(), isNull);
        await _pilih(tester, 'program', 'filter-program-b1');
        await _pilih(tester, 'peran-program', 'filter-peran-program-fasilitator');
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (lebar >= 600) return;
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 4000));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tutup filter'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'dilipat lagi dengan dua chip aktif');
      });
    }
  }
}
