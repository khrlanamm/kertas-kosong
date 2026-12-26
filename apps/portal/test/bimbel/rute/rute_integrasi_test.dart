import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/app.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/bimbel/model_presensi.dart' show Absen;
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/providers_kabar.dart' show pendaftaranKabarSayaProvider;
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/auth/lengkapi_profil.dart';
import 'package:portal/halaman/auth/masuk.dart';
import 'package:portal/halaman/bimbel/admin/langkah_pemantauan.dart';
import 'package:portal/halaman/bimbel/admin/langkah_pendaftar.dart';
import 'package:portal/halaman/bimbel/admin/langkah_penempatan.dart';
import 'package:portal/halaman/bimbel/admin/langkah_peringkat.dart';
import 'package:portal/halaman/bimbel/anggota_shell.dart';
import 'package:portal/widget/kartu_bagian.dart';
import 'package:portal/widget/merek.dart';
import 'package:portal/halaman/siswa/daftar_tryout.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_peringkat.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_pertemuan.dart';
import 'package:portal/halaman/bimbel/daftar/halaman_form_daftar.dart';
import 'package:portal/halaman/bimbel/daftar/halaman_program.dart';
import 'package:portal/halaman/bimbel/peserta/beranda_peserta.dart';
import 'package:portal/halaman/bimbel/peserta/halaman_absen.dart';
import 'package:portal/halaman/bimbel/privasi/halaman_data_saya.dart';
import 'package:portal/halaman/bimbel/tentor/beranda_tentor.dart';
import 'package:portal/halaman/memuat.dart';
import 'package:portal/layanan/auth.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/rute.dart';
import 'package:portal/rute_bimbel/alamat_program.dart';
import 'package:portal/rute_bimbel/rute_path.dart';
import 'package:portal/util/judul_tab.dart' show pasangJudulPeramban;
import 'package:portal/widget/konten.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../privasi/bantu_privasi.dart' show FungsiLamaPalsu;
import 'bantu_rute.dart';

// Uji integrasi rute: GoRouter nyata (`ruteProvider`) dengan semua halaman nyata dan provider diganti palsu. Login digerakkan
// lewat aliran yang dikendalikan tes, jadi pengalihan sesudah masuk, verifikasi email, dan profil berjalan seperti di aplikasi.
//
// Halaman nyata menunggu aliran repo palsu, dan aliran yang belum diisi memuat selamanya (spinner abadi, `pumpAndSettle`
// kehabisan waktu). Karena itu `_Dunia` mengisi semua sumber yang dibaca halaman yang dibuka: keadaan kosong secukupnya untuk
// anggota (`isiKosongAnggota`), admin, dan id program asing yang hanya dipakai sebagai tujuan rute.

/// Akun email dan sandi yang belum memverifikasi emailnya.
class _UserBelumVerifikasi implements User {
  _UserBelumVerifikasi(this.uid);

  @override
  final String uid;

  @override
  String? get email => 'baru@contoh.id';

  @override
  String? get displayName => null;

  @override
  bool get emailVerified => false;

  @override
  List<UserInfo> get providerData => [_InfoSandi()];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _InfoSandi implements UserInfo {
  @override
  String get providerId => 'password';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LayananAuthPalsu implements LayananAuth {
  _LayananAuthPalsu(this._dunia);

  final _Dunia _dunia;

  @override
  User? get pengguna => _dunia.akun;

  @override
  bool get baruKeluar => _dunia.tandaKeluar;

  @override
  bool get daftarLagi => false;

  @override
  Future<void> keluar() async => _dunia.keluarLewatTombol();

  @override
  Future<void> keluarTetapKeTujuan() async => _dunia.keluar();

  @override
  final ValueNotifier<KirimVerifikasi> kirimVerifikasiStatus = ValueNotifier(KirimVerifikasi.belumTahu);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Id program yang dipakai tes hanya sebagai tujuan rute dan tidak ada di dunia palsu: halaman pertemuan, QR, program, dan
/// formulir memuat program (dan pertemuannya) dulu, lalu menampilkan keadaan "tidak ditemukan".
const _programAsing = ['p', 'p1', 'prog', 'prog 1'];

/// Keadaan dunia palsu: akun, profil, keanggotaan, dan sumber datanya.
class _Dunia {
  _Dunia() {
    // Daftar program terbit kosong: halaman /daftar nyata memuat data ini.
    repo = FakeRepoBimbel()..isiProgramTerbit(const []);
    for (final id in _programAsing) {
      repo
        ..isiProgram(id, null)
        ..isiPertemuan(id, const []);
    }
    // Profil dan formulir daftar bimbel memuat Foto Profil saat dibuka; jawab "belum ada".
    fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAmbilFoto, const {'ada': false}, aksi: Kontrak.aksiAmbilFotoAkun);
  }

  late final FakeRepoBimbel repo;
  late final FakeFungsiBimbel fungsi;
  final StreamController<User?> _auth = StreamController<User?>.broadcast();
  User? akun;

  /// `LayananAuth.baruKeluar`: hidup sejak tombol Keluar sampai akun berikutnya masuk.
  bool tandaKeluar = false;
  Pengguna? profil;

  /// Bila diisi, pembacaan profil berikutnya baru dijawab sesudah ini selesai, seperti di koneksi lambat.
  Completer<void>? tahanProfil;

  List<Override> get overrides => [
    ...overrideBimbel(repo: repo, fungsi: fungsi, akun: false, sekarang: waktuAktif),
    authProvider.overrideWith((ref) async* {
      yield akun;
      yield* _auth.stream;
    }),
    penggunaProvider.overrideWith((ref) {
      final u = ref.watch(authProvider).value;
      final nilai = u == null ? null : profil;
      final tahan = tahanProfil;
      return tahan == null ? Stream<Pengguna?>.value(nilai) : Stream<Pengguna?>.fromFuture(tahan.future.then((_) => nilai));
    }),
    layananAuthProvider.overrideWithValue(_LayananAuthPalsu(this)),
  ];

  /// Isi data untuk satu orang. [anggota] null berarti bukan anggota; [admin] memberi hak admin.
  void siapkan(User user, {Keanggotaan? anggota, bool admin = false, bool punyaProfil = true, List<Slot> slot = const []}) {
    akun = user;
    profil = punyaProfil ? penggunaContoh(admin: admin, uid: user.uid) : null;
    repo.isiKeanggotaan(user.uid, anggota);
    if (anggota != null) {
      repo
        ..isiProgram(anggota.programId, programContoh())
        ..isiSlot(anggota.programId, slot);
      isiKosongAnggota(repo, anggota);
    }
    if (admin) {
      // Editor program memanggil kesiapan saat dibuka (panel kesiapan); fungsi palsu ketat menolak yang belum diprogram.
      fungsi.atur(Kontrak.callableKelolaProgram, {'tahap': Kontrak.tahapKesiapanMulaiKelas, 'blokir': <Object?>[], 'peringatan': <Object?>[]}, aksi: Kontrak.aksiKelolaProgramKesiapan);
      repo
        ..isiProgramAdmin([programContoh()])
        ..isiProgram(idProgramContoh, programContoh())
        ..isiPertemuan(idProgramContoh, [])
        ..isiSlot(idProgramContoh, [])
        // Langkah Pendaftar, Penempatan, dan Pemantauan di editor program, serta tautan Meet di jadwal dan pertemuan.
        ..isiPendaftarProgram(idProgramContoh, [])
        ..isiMeet(idProgramContoh, [])
        // Bank soal admin: antrean tab pertama (Diajukan) dan layar tinjau yang membaca semua butir.
        ..isiBankSoalStatus(StatusBank.diajukan, [])
        ..isiBankSoalSemua([])
        ..isiBankSoalSatu('s1', null);
    }
  }

  /// Masuk: aliran login mengeluarkan [user].
  void masuk(User user) {
    tandaKeluar = false;
    _auth.add(user);
  }

  void keluar() {
    akun = null;
    _auth.add(null);
  }

  /// Keluar lewat tombol Keluar: router melupakan halaman terakhir.
  void keluarLewatTombol() {
    tandaKeluar = true;
    keluar();
  }

  Future<void> tutup() => _auth.close();
}

Future<_Dunia> _mulai(
  WidgetTester tester, {
  User? user,
  Keanggotaan? anggota,
  bool admin = false,
  bool punyaProfil = true,
  List<Slot> slot = const [],
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  List<Override> tambahan = const [],
}) async {
  final dunia = _Dunia();
  addTearDown(dunia.repo.tutup);
  addTearDown(dunia.tutup);
  if (user != null) dunia.siapkan(user, anggota: anggota, admin: admin, punyaProfil: punyaProfil, slot: slot);
  aturLayar(tester, lebar, tinggi);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (jumlah, galat) => null,
      overrides: [...dunia.overrides, ...tambahan],
      child: Consumer(
        builder: (context, ref, _) => MaterialApp.router(routerConfig: ref.watch(konfigurasiRuteProvider), builder: skalaBuilder(skala)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return dunia;
}

ProviderContainer _wadah(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

GoRouter _router(WidgetTester tester) => _wadah(tester).read(ruteProvider);

String _lokasi(WidgetTester tester) => _router(tester).state.uri.toString();

String _jalur(WidgetTester tester) => _router(tester).state.uri.path;

Future<void> _ke(WidgetTester tester, String lokasi) async {
  _router(tester).go(lokasi);
  await tester.pumpAndSettle();
}

/// Akun palsu yang juga tahu nama tampil (dibaca halaman lengkapi profil).
class _AkunUji extends UserPalsu {
  _AkunUji(super.uid);

  @override
  String? get displayName => 'Pengguna Contoh';

  @override
  String? get photoURL => null;
}

final _peserta = _AkunUji(uidPesertaContoh);
final _tentor = _AkunUji(uidTentorContoh);
final _admin = _AkunUji(uidAdminContoh);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('pembaca Markdown dan rumus tidak diunduh diam-diam di halaman absen (A-229)', () {
    late int diminta;

    setUp(() {
      diminta = 0;
      Konten.aturPemuat(() async => diminta++);
    });
    tearDown(() async {
      Konten.aturPemuat(() async {});
      await Konten.siapkan();
    });

    // Akun yang sudah masuk singgah di /memuat sebelum halaman tujuannya. Aliran login di browser bisa mengeluarkan null lebih dulu.
    for (final (alamat, jumlah) in const [('/absen', 0), ('/absen?p=p&s=x', 0), ('/daftar', 1)]) {
      for (final telat in [false, true]) {
        testWidgets('sudah masuk, halaman pertama $alamat${telat ? ', akunnya datang sesudah null' : ''}: $jumlah kali', (tester) async {
          tester.platformDispatcher.defaultRouteNameTestValue = alamat;
          addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
          aturLayar(tester, 390, 844);
          final dunia = _Dunia();
          addTearDown(dunia.repo.tutup);
          addTearDown(dunia.tutup);
          dunia.siapkan(_peserta);
          if (telat) dunia.akun = null;
          final profil = dunia.tahanProfil = Completer<void>();
          await tester.pumpWidget(ProviderScope(retry: (jumlah, galat) => null, overrides: dunia.overrides, child: const PortalApp()));
          if (telat) {
            dunia.akun = _peserta;
            dunia.masuk(_peserta);
          }
          for (var i = 0; i < 5; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(find.byType(HalamanMemuat), findsOneWidget);
          profil.complete();
          await tester.pumpAndSettle();
          expect(_router(tester).routerDelegate.currentConfiguration.uri.toString(), alamat);
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();
          expect(diminta, jumlah);
        });
      }
    }
  });

  group('alur masuk', () {
    testWidgets('belum masuk: /masuk', (tester) async {
      await _mulai(tester);
      expect(_jalur(tester), '/masuk');
      expect(find.byType(HalamanMasuk), findsOneWidget);
    });

    testWidgets('anggota peserta masuk: /beranda dengan cangkang anggota', (tester) async {
      final dunia = await _mulai(tester);
      dunia.siapkan(_peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      dunia.masuk(_peserta);
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/beranda');
      expect(find.byType(AnggotaShell), findsOneWidget);
      expect(find.byType(BerandaPeserta), findsOneWidget);
      expect(find.byType(HalamanMasuk), findsNothing);
    });

    testWidgets('tentor dengan slot masuk: beranda tentor, menu tentor', (tester) async {
      final dunia = await _mulai(tester);
      dunia.siapkan(_tentor, anggota: anggotaDiterima(PeranProgram.tentor, uid: uidTentorContoh), slot: [slotContoh(nama: 'slot lengkap')]);
      dunia.masuk(_tentor);
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/beranda');
      expect(find.byType(BerandaTentor), findsOneWidget);
      // Beranda tentor punya kartu "Soal saya" sendiri, jadi menu tentor dicari di bilah navigasi.
      expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Soal saya')), findsOneWidget);
    });

    testWidgets('admin masuk: /admin/program', (tester) async {
      final dunia = await _mulai(tester);
      dunia.siapkan(_admin, admin: true);
      dunia.masuk(_admin);
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/admin/program');
      expect(find.text('Program'), findsWidgets);
      expect(find.byType(AnggotaShell), findsNothing);
    });

    testWidgets('bukan anggota masuk: /daftar', (tester) async {
      final dunia = await _mulai(tester);
      dunia.siapkan(_peserta);
      dunia.masuk(_peserta);
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/daftar');
      expect(find.text('Belum ada pendaftaran yang dibuka.'), findsOneWidget);
    });

    testWidgets('sudah masuk saat aplikasi dibuka: langsung ke tujuan menurut peran', (tester) async {
      await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      expect(_jalur(tester), '/beranda');
    });

    testWidgets('keluar dari beranda: kembali ke /masuk', (tester) async {
      final dunia = await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      expect(_jalur(tester), '/beranda');
      dunia.keluar();
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/masuk');
      expect(find.byType(HalamanMasuk), findsOneWidget);
    });

    testWidgets('tombol Keluar melupakan halaman terakhir: akun berikutnya mulai dari berandanya sendiri', (tester) async {
      final dunia = await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      await _ke(tester, '/jadwal');
      dunia.keluarLewatTombol();
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/masuk');

      dunia.siapkan(_tentor, anggota: anggotaDiterima(PeranProgram.tentor));
      dunia.masuk(_tentor);
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/beranda');
    });

    testWidgets('tanda tombol Keluar hilang saat akun berikutnya masuk: sesi yang berakhir sendiri tetap mengingat halaman', (tester) async {
      final dunia = await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      dunia.keluarLewatTombol();
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/masuk');

      dunia.siapkan(_peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      dunia.masuk(_peserta);
      await tester.pumpAndSettle();
      await _ke(tester, '/jadwal');
      dunia.keluar();
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/masuk?ke=%2Fjadwal');
    });

    testWidgets('sesi berakhir tanpa tombol Keluar: halaman terakhir tetap diingat', (tester) async {
      final dunia = await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      await _ke(tester, '/jadwal');
      dunia.keluar();
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/masuk?ke=%2Fjadwal');
    });

    testWidgets('galat membaca keanggotaan: tetap ke /beranda yang menampilkan galat dan Coba lagi', (tester) async {
      final dunia = await _mulai(tester);
      dunia.siapkan(_peserta);
      dunia.repo.gagal(KunciRepo.keanggotaan(uidPesertaContoh), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      dunia.masuk(_peserta);
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/beranda');
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });
  });

  group('tujuan asli terpelihara', () {
    const absen = '/absen?p=prog-uji-2027&s=A_pu_1&k=abcdefghijklmnop';

    testWidgets('/absen lewat masuk: kembali ke alamat QR, token dikirim, lalu alamat diganti tanpa k', (tester) async {
      final dunia = await _mulai(tester);
      await _ke(tester, absen);
      expect(_jalur(tester), '/masuk');
      expect(Uri.parse(_lokasi(tester)).queryParameters['ke'], absen);
      dunia.siapkan(_peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      dunia.fungsi.atur(Kontrak.callableAbsen, {'status': 'berhasil', 'poin': 10, 'lintas': false, 'totalPoin': 40, 'peringkat': 3});
      dunia.masuk(_peserta);
      await tester.pumpAndSettle();
      // Token terbawa lewat gerbang masuk sampai halaman absen. Halaman itu memindahkannya ke memori dan mengganti alamat
      // tanpa k, supaya token tidak tinggal di bilah alamat dan riwayat peramban (kontrak bagian 9).
      expect(_lokasi(tester), '/absen?p=prog-uji-2027&s=A_pu_1');
      final halaman = tester.widget<HalamanAbsen>(find.byType(HalamanAbsen));
      expect(halaman.programId, 'prog-uji-2027');
      expect(halaman.pertemuanId, 'A_pu_1');
      expect(halaman.token, isNull);
      final kiriman = dunia.fungsi.panggilanUntuk(Kontrak.callableAbsen);
      expect(kiriman, hasLength(1), reason: 'dikirim satu kali, dengan token dari alamat QR');
      expect(kiriman.single.data, {'programId': 'prog-uji-2027', 'pertemuanId': 'A_pu_1', 'token': 'abcdefghijklmnop'});
      expect({...dunia.fungsi.kunciPanggilan}..remove(Kontrak.callableWaktuServer), {Kontrak.callableAbsen}, reason: 'tidak ada callable lain yang terpanggil');
    });

    testWidgets('/absen tanpa token (kode 6 digit) juga terjaga', (tester) async {
      final dunia = await _mulai(tester);
      await _ke(tester, '/absen?p=prog-uji-2027&s=A_pu_1');
      dunia.siapkan(_peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      dunia.masuk(_peserta);
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/absen?p=prog-uji-2027&s=A_pu_1');
      expect(tester.widget<HalamanAbsen>(find.byType(HalamanAbsen)).token, isNull);
    });

    testWidgets('/daftar/tentor lewat masuk bagi akun tanpa profil: masuk, lengkapi profil, lalu /daftar/tentor', (tester) async {
      final dunia = await _mulai(tester);
      await _ke(tester, '/daftar/tentor');
      expect(_jalur(tester), '/masuk');
      dunia.siapkan(_peserta, punyaProfil: false);
      dunia.masuk(_peserta);
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/lengkapi-profil');
      expect(Uri.parse(_lokasi(tester)).queryParameters['ke'], '/daftar/tentor');
      // Profil selesai dibuat: provider profil menerima data baru.
      dunia.profil = penggunaContoh();
      _wadah(tester).invalidate(penggunaProvider);
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/daftar/tentor');
      expect(find.text('Pendaftaran tentor belum dibuka'), findsOneWidget);
    });

    testWidgets('profil belum lengkap: ditahan di /lengkapi-profil, Data saya tetap terbuka, lalu ke tujuan', (tester) async {
      final dunia = await _mulai(tester);
      await _ke(tester, '/daftar/tentor');
      dunia.siapkan(_peserta);
      dunia.profil = penggunaContoh(lengkap: false);
      dunia.masuk(_peserta);
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/lengkapi-profil');
      expect(Uri.parse(_lokasi(tester)).queryParameters['ke'], '/daftar/tentor');

      await _ke(tester, '/data-saya');
      expect(_jalur(tester), '/data-saya');

      await _ke(tester, '/daftar/tentor');
      expect(_jalur(tester), '/lengkapi-profil');
      dunia.profil = penggunaContoh();
      _wadah(tester).invalidate(penggunaProvider);
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/daftar/tentor');
    });

    testWidgets('akun tanpa profil: hapus akun terbuka langsung dari gerbang, tautan ke sana juga, dan halaman lain tetap ditahan', (tester) async {
      final dunia = await _mulai(tester);
      dunia.siapkan(_peserta, punyaProfil: false);
      dunia.masuk(_peserta);
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/lengkapi-profil');
      final tombol = find.byKey(const ValueKey('gerbang-data-saya'));
      await tester.ensureVisible(tombol);
      await tester.tap(tombol);
      await tester.pumpAndSettle();
      expect(tester.widget<HalamanDataSaya>(find.byType(HalamanDataSaya)).bagian, 'hapus-akun');

      await _ke(tester, '/data-saya?bagian=hapus-akun');
      expect(find.byType(HalamanDataSaya), findsOneWidget);
      expect(find.textContaining('Profil belum dibuat'), findsOneWidget);
      await _ke(tester, '/profil');
      expect(_jalur(tester), '/lengkapi-profil');
    });

    for (final putus in [false, true]) {
      testWidgets('hapus akun lewat Profil: Data saya tetap terbuka sampai server menjawab, lalu ${putus ? 'pesannya tampil' : 'halaman masuk'}', (tester) async {
        final lama = FungsiLamaPalsu()..tahan = Completer<void>();
        if (putus) lama.galat = const GalatBimbel(kode: 'unavailable', pesan: 'Koneksi terputus.');
        final dunia = await _mulai(tester, user: _peserta, tambahan: [fungsiProvider.overrideWithValue(lama)]);
        await _ke(tester, '/profil');
        final pintu = find.byKey(const ValueKey('profil-hapus-akun'));
        await tester.ensureVisible(pintu);
        await tester.tap(pintu);
        await tester.pumpAndSettle();
        final hapus = find.widgetWithText(FilledButton, 'Hapus akun saya');
        await tester.ensureVisible(hapus);
        await tester.tap(hapus);
        await tester.pumpAndSettle();
        await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'HAPUS');
        await tester.pump();
        await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: hapus));
        await tester.pumpAndSettle();
        expect(lama.hapusDipanggil, 1);

        // Server menghapus dokumen profil jauh sebelum menjawab.
        dunia.profil = null;
        _wadah(tester).invalidate(penggunaProvider);
        await tester.pumpAndSettle();
        expect(find.byType(HalamanLengkapiProfil), findsNothing, reason: 'akun yang sedang dihapus tidak disuruh mengisi profil lagi');
        expect(find.byType(HalamanDataSaya), findsOneWidget);

        lama.tahan!.complete();
        await tester.pumpAndSettle();
        if (putus) {
          expect(find.text('Koneksi terputus. Penghapusan mungkin sudah diproses. Muat ulang halaman untuk memeriksa.'), findsOneWidget);
          expect(_jalur(tester), '/lengkapi-profil', reason: 'gerbang berjalan lagi sesudah server menjawab');
        } else {
          expect(_jalur(tester), '/masuk');
        }
      });
    }

    /// Pilih [butir] di menu Akun.
    Future<void> menuAkun(WidgetTester tester, String butir) async {
      await tester.tap(find.byTooltip('Akun'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PopupMenuItem<String>, butir));
      await tester.pumpAndSettle();
    }

    for (final gagal in [false, true]) {
      testWidgets('keluar dari program lewat Beranda: keanggotaannya hilang sebelum server menjawab, ${gagal ? 'galatnya' : 'pesannya'} tetap tampil', (tester) async {
        final dunia = await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta));
        expect(_jalur(tester), '/beranda');
        await menuAkun(tester, 'Data saya');
        final keluar = find.widgetWithText(OutlinedButton, 'Keluar dari program');
        await tester.ensureVisible(keluar);
        await tester.tap(keluar);
        await tester.pumpAndSettle();
        await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'KELUAR');
        await tester.pump();
        final jawab = dunia.fungsi.tahan(Kontrak.callableKeluarProgram);
        await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
        await tester.pump();

        dunia.repo.isiKeanggotaan(uidPesertaContoh, null);
        await tester.pumpAndSettle();
        expect(_jalur(tester), '/daftar', reason: 'gerbang menutup Beranda beserta Data saya di atasnya');
        expect(find.byType(SnackBar), findsNothing);
        if (gagal) {
          jawab.completeError(const GalatBimbel(kode: 'internal', pesan: 'Server sedang sibuk. Coba lagi.'));
        } else {
          jawab.complete({'keluar': true});
        }
        await tester.pumpAndSettle();
        expect(
          find.text(
            gagal
                ? 'Server sedang sibuk. Coba lagi. Bila pendaftarannya sudah tidak ada di Data saya, hubungi panitia supaya sisa datanya ikut dihapus.'
                : 'Kamu sudah keluar dari program.',
          ),
          findsOneWidget,
        );
      });
    }

    testWidgets('akun tanpa profil: Data saya yang dibuka langsung atau dimuat ulang tidak berubah menjadi formulir profil', (tester) async {
      tester.binding.platformDispatcher.defaultRouteNameTestValue = '/data-saya?bagian=hapus-akun';
      addTearDown(tester.binding.platformDispatcher.clearDefaultRouteNameTestValue);
      final dunia = await _mulai(tester, user: _peserta, punyaProfil: false);
      expect(_lokasi(tester), '/data-saya?bagian=hapus-akun');
      expect(tester.widget<HalamanDataSaya>(find.byType(HalamanDataSaya)).bagian, 'hapus-akun');

      // Dari sana Profil membuka gerbangnya, dan gerbang itu tetap berpindah begitu profilnya lengkap.
      await menuAkun(tester, 'Profil');
      expect(_lokasi(tester), '/lengkapi-profil?ke=%2Fprofil');
      dunia.profil = penggunaContoh();
      _wadah(tester).invalidate(penggunaProvider);
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/profil');
    });

    testWidgets('menu Akun dan lonceng di Data saya selagi profil belum lengkap: kembali ke formulir yang sama, isiannya tetap ada', (tester) async {
      final dunia = await _mulai(tester, tambahan: [pendaftaranKabarSayaProvider.overrideWith((ref) => Stream.value(const []))]);
      dunia.siapkan(_peserta);
      dunia.profil = penggunaContoh(lengkap: false);
      dunia.repo
        ..isiKabarUmum(const [])
        ..isiBacaanKabar(uidPesertaContoh, null);
      dunia.masuk(_peserta);
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/lengkapi-profil');
      final kolom = find.byKey(const ValueKey('profil-instagram'));
      await tester.ensureVisible(kolom);
      await tester.enterText(kolom, 'akun.baru');
      await tester.pumpAndSettle();

      Future<void> bukaDataSaya() async {
        final tombol = find.byKey(const ValueKey('gerbang-data-saya'));
        await tester.ensureVisible(tombol);
        await tester.pumpAndSettle();
        await tester.tap(tombol);
        await tester.pumpAndSettle();
        expect(_jalur(tester), '/data-saya');
      }

      void formulirYangSama(String tujuan) {
        expect(_lokasi(tester), '/lengkapi-profil?ke=${Uri.encodeComponent(tujuan)}');
        expect(find.byType(HalamanLengkapiProfil, skipOffstage: false), findsOneWidget, reason: 'tidak ada formulir kedua');
        expect(find.text('akun.baru'), findsOneWidget);
      }

      await bukaDataSaya();
      await menuAkun(tester, 'Profil');
      formulirYangSama('/profil');
      await bukaDataSaya();
      await menuAkun(tester, 'Sertifikat saya');
      formulirYangSama('/sertifikat');
      await bukaDataSaya();
      await tester.tap(find.byKey(const ValueKey('lonceng-kabar')));
      await tester.pumpAndSettle();
      formulirYangSama('/kabar');
    });

    testWidgets('menu Akun di Data saya tidak menghilangkan tujuan pendaftaran yang dibawa formulir profil', (tester) async {
      const daftar = '/program/$idProgramContoh/daftar/peserta';
      final dunia = await _mulai(tester, tambahan: [pendaftaranKabarSayaProvider.overrideWith((ref) => Stream.value(const []))]);
      dunia.siapkan(_peserta);
      dunia.profil = penggunaContoh(lengkap: false);
      dunia.repo.isiProgram(idProgramContoh, programContoh());
      dunia.masuk(_peserta);
      await _ke(tester, daftar);
      final gerbang = '/lengkapi-profil?ke=${Uri.encodeComponent(daftar)}';
      expect(_lokasi(tester), gerbang);
      for (final butir in ['Profil', 'Sertifikat saya']) {
        final tombol = find.byKey(const ValueKey('gerbang-data-saya'));
        await tester.ensureVisible(tombol);
        await tester.pumpAndSettle();
        await tester.tap(tombol);
        await tester.pumpAndSettle();
        expect(_jalur(tester), '/data-saya');
        await menuAkun(tester, butir);
        expect(_lokasi(tester), gerbang, reason: butir);
        expect(find.byType(HalamanLengkapiProfil, skipOffstage: false), findsOneWidget);
        expect(find.byType(HalamanDataSaya), findsNothing);
      }
    });

    testWidgets('verifikasi email: ke terbawa dan dipakai setelah terverifikasi', (tester) async {
      final dunia = await _mulai(tester);
      dunia.repo.isiProgram(idProgramContoh, null);
      await _ke(tester, '/program/prog-uji-2027/daftar/tentor');
      final belum = _UserBelumVerifikasi(uidPesertaContoh);
      dunia.siapkan(belum);
      dunia.masuk(belum);
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/verifikasi-email');
      expect(Uri.parse(_lokasi(tester)).queryParameters['ke'], '/program/prog-uji-2027/daftar/tentor');
      // Email terverifikasi: akun diganti dan penghitung verifikasi dinaikkan, seperti tombol "Saya sudah verifikasi".
      dunia.akun = _AkunUji(uidPesertaContoh);
      _wadah(tester).read(verifikasiEmailProvider.notifier).naik();
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/program/prog-uji-2027/daftar/tentor');
      expect(find.text('Program tidak ditemukan'), findsOneWidget);
    });

    testWidgets('/pertemuan lewat masuk bagi anggota', (tester) async {
      final dunia = await _mulai(tester);
      await _ke(tester, '/pertemuan/prog-uji-2027/A_pu_1');
      expect(_jalur(tester), '/masuk');
      dunia.siapkan(_peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      dunia.masuk(_peserta);
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/pertemuan/prog-uji-2027/A_pu_1');
    });

    testWidgets('tautan pertemuan dibuka dengan akun tanpa program: dijelaskan, lalu Ganti akun membawa akun anggotanya ke pertemuan itu (A-199)', (tester) async {
      const pertemuan = '/pertemuan/prog-uji-2027/A_pu_1';
      final dunia = await _mulai(tester);
      await _ke(tester, pertemuan);
      dunia.siapkan(_tentor);
      dunia.masuk(_tentor);
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/daftar?ke=${Uri.encodeComponent(pertemuan)}');
      expect(find.text('Halaman tadi hanya untuk peserta, tentor, dan fasilitator program'), findsOneWidget);

      await tester.tap(find.text('Ganti akun'));
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/masuk?ke=${Uri.encodeComponent(pertemuan)}');
      dunia.siapkan(_peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      dunia.masuk(_peserta);
      await tester.pumpAndSettle();
      expect(_lokasi(tester), pertemuan);
      expect(find.byType(HalamanPertemuan), findsOneWidget);
    });

    testWidgets('tujuan jahat di ke diabaikan: ke //evil.com berakhir di beranda', (tester) async {
      final dunia = await _mulai(tester);
      await _ke(tester, '/masuk?ke=${Uri.encodeComponent('//evil.com')}');
      dunia.siapkan(_peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      dunia.masuk(_peserta);
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/beranda');
    });
  });

  group('penjagaan rute', () {
    testWidgets('bukan anggota: rute anggota dan admin dialihkan ke /daftar', (tester) async {
      await _mulai(tester, user: _peserta);
      expect(_jalur(tester), '/daftar');
      for (final lokasi in ['/beranda', '/jadwal', '/perpustakaan', '/peringkat', '/soal-saya', '/soal-saya/s1', '/pertemuan/p/A_pu_1', '/admin/program', '/admin/bank-soal']) {
        await _ke(tester, lokasi);
        expect(_jalur(tester), '/daftar', reason: lokasi);
      }
    });

    testWidgets('bukan anggota: rute terbuka tetap terbuka', (tester) async {
      final dunia = await _mulai(tester, user: _peserta);
      dunia.repo.isiProgram('p1', null);
      for (final lokasi in ['/daftar/tentor', '/program/p1', '/program/p1/daftar/peserta', '/profil', '/data-saya', '/ujian', '/absen?p=p&s=A_pu_1']) {
        await _ke(tester, lokasi);
        expect(_lokasi(tester), lokasi);
      }
    });

    testWidgets('alamat tetap program: slug membuka program dengan id aslinya, alamat id lama tetap berlaku', (tester) async {
      final dunia = await _mulai(tester, user: _peserta);
      for (final MapEntry(key: slug, value: id) in alamatProgram.entries) {
        dunia.repo.isiProgram(id, null);
        await _ke(tester, '/program/$slug');
        expect(_lokasi(tester), '/program/$slug');
        expect(tester.widget<HalamanProgram>(find.byType(HalamanProgram)).programId, id);
        await _ke(tester, '/program/$slug/daftar/tentor');
        expect(_lokasi(tester), '/program/$slug/daftar/tentor');
        expect(tester.widget<HalamanFormDaftar>(find.byType(HalamanFormDaftar)).programId, id);
        await _ke(tester, '/program/$id/daftar/peserta');
        expect(_lokasi(tester), '/program/$id/daftar/peserta');
        expect(tester.widget<HalamanFormDaftar>(find.byType(HalamanFormDaftar)).programId, id);
      }
      // Slug yang tidak dikenal dibaca sebagai id apa adanya (lalu tampil "tidak ditemukan" seperti id asing).
      dunia.repo.isiProgram('bimbel-ayo-kuliah-2099', null);
      await _ke(tester, '/program/bimbel-ayo-kuliah-2099');
      expect(tester.widget<HalamanProgram>(find.byType(HalamanProgram)).programId, 'bimbel-ayo-kuliah-2099');
    });

    testWidgets('anggota: /admin dialihkan ke /beranda, rute anggota terbuka', (tester) async {
      await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      for (final lokasi in ['/admin', '/admin/program', '/admin/bank-soal/s1']) {
        await _ke(tester, lokasi);
        expect(_jalur(tester), '/beranda', reason: lokasi);
      }
      for (final lokasi in ['/jadwal', '/perpustakaan', '/peringkat', '/pertemuan/p/A_pu_1']) {
        await _ke(tester, lokasi);
        expect(_jalur(tester), lokasi, reason: lokasi);
      }
    });

    testWidgets('admin: semua rute tanpa keanggotaan', (tester) async {
      await _mulai(tester, user: _admin, admin: true);
      expect(_jalur(tester), '/admin/program');
      for (final lokasi in ['/admin/bank-soal', '/admin/bank-soal/s1', '/jadwal', '/pertemuan/p/A_pu_1', '/pertemuan/p/A_pu_1/qr', '/daftar']) {
        await _ke(tester, lokasi);
        expect(_jalur(tester), lokasi, reason: lokasi);
      }
      await _ke(tester, '/beranda');
      expect(_jalur(tester), '/admin/program');
    });

    testWidgets('/admin dialihkan ke /admin/program', (tester) async {
      await _mulai(tester, user: _admin, admin: true);
      await _ke(tester, '/admin');
      expect(_jalur(tester), '/admin/program');
    });

    testWidgets('/cbt dan /cbt/* kembali ke / lalu ke beranda', (tester) async {
      await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      await _ke(tester, '/cbt');
      expect(_jalur(tester), '/beranda');
      await _ke(tester, '/cbt/ujian/1');
      expect(_jalur(tester), '/beranda');
    });

    testWidgets('tab asing di editor program: info tampil dan alamat tidak berubah', (tester) async {
      await _mulai(tester, user: _admin, admin: true);
      await _ke(tester, '/admin/program/$idProgramContoh?tab=tidakada');
      expect(find.text('Deskripsi dan syarat'), findsOneWidget);
      expect(_lokasi(tester), '/admin/program/$idProgramContoh?tab=tidakada');
      expect(tester.takeException(), isNull);
    });

    testWidgets('langkah pendaftar, penempatan, pemantauan, dan peringkat tampil lewat tab', (tester) async {
      await _mulai(tester, user: _admin, admin: true);
      final langkah = {
        'pendaftar': find.byType(LangkahPendaftar),
        'penempatan': find.byType(LangkahPenempatan),
        'pemantauan': find.byType(LangkahPemantauan),
        'peringkat': find.byType(LangkahPeringkat),
      };
      for (final e in langkah.entries) {
        await _ke(tester, Rute.adminProgramEditor(idProgramContoh, langkah: e.key));
        expect(e.value, findsOneWidget, reason: e.key);
        for (final lain in langkah.entries.where((x) => x.key != e.key)) {
          expect(lain.value, findsNothing, reason: '${e.key} tidak boleh menampilkan ${lain.key}');
        }
      }
    });
  });

  group('cangkang dan jalur', () {
    testWidgets('rute anggota memakai cangkang; rute tanpa shell tidak', (tester) async {
      await _mulai(tester, user: _tentor, anggota: anggotaDiterima(PeranProgram.tentor, uid: uidTentorContoh), slot: [slotContoh(nama: 'slot lengkap')]);
      for (final lokasi in ['/beranda', '/jadwal', '/perpustakaan', '/peringkat', '/soal-saya', '/ujian']) {
        await _ke(tester, lokasi);
        expect(find.byType(AnggotaShell), findsOneWidget, reason: lokasi);
      }
      for (final lokasi in ['/soal-saya/s1', '/pertemuan/prog/A_pu_1', '/pertemuan/prog/A_pu_1/qr', '/profil', '/data-saya']) {
        await _ke(tester, lokasi);
        expect(find.byType(AnggotaShell), findsNothing, reason: lokasi);
      }
    });

    testWidgets('komponen jalur ter-encode didekode dengan benar oleh router', (tester) async {
      await _mulai(tester, user: _admin, admin: true);
      await _ke(tester, Rute.pertemuan('prog 1', 'A_pu/1'));
      final halaman = tester.widget<HalamanPertemuan>(find.byType(HalamanPertemuan));
      expect(halaman.programId, 'prog 1');
      expect(halaman.pertemuanId, 'A_pu/1');
    });

    testWidgets('menu cangkang menavigasi dengan router nyata', (tester) async {
      await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Peringkat')));
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/peringkat');
      expect(find.byType(HalamanPeringkat), findsOneWidget);
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Beranda')));
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/beranda');
    });

    testWidgets('tryout: daftar di dalam shell, bilah bawah tetap ada dan merek kembali ke beranda', (tester) async {
      await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Tryout')));
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/ujian');
      expect(find.byType(HalamanDaftarTryout), findsOneWidget);
      expect(find.byType(AnggotaShell), findsOneWidget);
      await tester.tap(find.byType(MerekTautan));
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/beranda');
    });

    testWidgets('bukan anggota: /ujian di dalam shell; merek kembali ke /daftar', (tester) async {
      await _mulai(tester, user: _peserta);
      await _ke(tester, '/ujian');
      expect(find.byType(AnggotaShell), findsOneWidget);
      expect(find.byType(HalamanDaftarTryout), findsOneWidget);
      await tester.tap(find.byType(MerekTautan));
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/daftar');
    });
  });

  group('halaman tidak ditemukan', () {
    testWidgets('pesan Indonesia dan tombol Ke beranda', (tester) async {
      await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      await _ke(tester, '/tidak-ada-halaman-ini');
      expect(find.text('Halaman tidak ditemukan'), findsOneWidget);
      await tester.tap(find.text('Ke beranda'));
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/beranda');
    });

    for (final (lebar, tinggi) in [...ukuranLayar, ...ukuranMendatar]) {
      for (final skala in skalaTeks) {
        testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
          await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta), lebar: lebar, tinggi: tinggi, skala: skala);
          await _ke(tester, '/tidak-ada');
          expect(find.text('Halaman tidak ditemukan'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('riwayat browser: gerbang mengganti alamatnya, bukan menambah', () {
    final anggota = anggotaDiterima(PeranProgram.peserta);

    testWidgets('tautan yang dibuka langsung: hanya alamat tujuannya, jadi satu Kembali meninggalkan portal', (tester) async {
      final riwayat = RiwayatPeramban(tester);
      tester.binding.platformDispatcher.defaultRouteNameTestValue = '/jadwal';
      addTearDown(tester.binding.platformDispatcher.clearDefaultRouteNameTestValue);
      await _mulai(tester, user: _peserta, anggota: anggota);
      expect(_lokasi(tester), '/jadwal');
      expect(riwayat.alamat, ['/jadwal']);
    });

    testWidgets('masuk dari /masuk: halaman masuk dan layar memuat tidak tertinggal', (tester) async {
      final riwayat = RiwayatPeramban(tester);
      final dunia = await _mulai(tester);
      expect(riwayat.alamat, ['/masuk']);
      final tahan = dunia.tahanProfil = Completer<void>();
      dunia.siapkan(_peserta, anggota: anggota);
      dunia.masuk(_peserta);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(riwayat.alamat, ['/memuat?ke=%2F'], reason: 'profil belum terbaca');
      tahan.complete();
      await tester.pumpAndSettle();
      expect(riwayat.alamat, ['/beranda']);
    });

    testWidgets('akun baru lewat verifikasi email dan lengkapi profil: yang tersisa hanya tujuan akhirnya', (tester) async {
      final riwayat = RiwayatPeramban(tester);
      final dunia = await _mulai(tester);
      final belum = _UserBelumVerifikasi(uidPesertaContoh);
      dunia.siapkan(belum, punyaProfil: false);
      dunia.masuk(belum);
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/verifikasi-email');
      dunia.akun = _AkunUji(uidPesertaContoh);
      _wadah(tester).read(verifikasiEmailProvider.notifier).naik();
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/lengkapi-profil');
      dunia.profil = penggunaContoh();
      _wadah(tester).invalidate(penggunaProvider);
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/daftar');
      expect(riwayat.alamat, ['/daftar']);
    });

    testWidgets('pindah halaman biasa, juga tepat sesudah pengalihan gerbang, tetap menambah satu alamat', (tester) async {
      final riwayat = RiwayatPeramban(tester);
      final dunia = await _mulai(tester);
      dunia.siapkan(_peserta, anggota: anggota);
      dunia.masuk(_peserta);
      await tester.pumpAndSettle();
      await _ke(tester, '/jadwal');
      expect(riwayat.alamat, ['/beranda', '/jadwal']);
      unawaited(_router(tester).push('/data-saya'));
      await tester.pumpAndSettle();
      expect(riwayat.alamat, hasLength(3));

      await riwayat.kembali(_router(tester));
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/jadwal');
      await riwayat.kembali(_router(tester));
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/beranda');
      expect(riwayat.alamat, ['/beranda']);
    });

    testWidgets('menu halaman yang sedang terbuka ditekan lagi: alamatnya tidak ditulis dua kali', (tester) async {
      final riwayat = RiwayatPeramban(tester);
      await _mulai(tester, user: _peserta, anggota: anggota);
      final menuJadwal = find.descendant(of: find.byType(NavigationBar), matching: find.text('Jadwal'));
      for (var i = 0; i < 3; i++) {
        await tester.tap(menuJadwal);
        await tester.pumpAndSettle();
      }
      expect(riwayat.alamat, ['/beranda', '/jadwal']);
    });

    // Alamat lama yang ditolak gerbang dulu ditambah alamat tujuannya, jadi Kembali berikutnya membuka alamat lama itu lagi.
    group('Kembali ke alamat lama yang sekarang ditolak gerbang: diganti, jadi Kembali berikutnya tidak terkunci di halaman yang sama', () {
      Future<void> kembali(WidgetTester tester, RiwayatPeramban riwayat) async {
        await riwayat.kembali(_router(tester));
        await tester.pumpAndSettle();
      }

      testWidgets('peserta yang dikeluarkan dari program', (tester) async {
        final riwayat = RiwayatPeramban(tester);
        final dunia = await _mulai(tester, user: _peserta, anggota: anggota);
        await _ke(tester, '/perpustakaan');
        unawaited(_router(tester).push('/data-saya'));
        await tester.pumpAndSettle();
        await _ke(tester, '/jadwal');
        dunia.repo.isiKeanggotaan(uidPesertaContoh, null);
        await tester.pumpAndSettle();
        expect(riwayat.alamat, ['/beranda', '/perpustakaan', '/data-saya', '/daftar?ke=%2Fjadwal']);

        // Data saya boleh dibuka tanpa program, tetapi halaman Perpustakaan di bawahnya tidak.
        await kembali(tester, riwayat);
        expect(_lokasi(tester), '/daftar?ke=%2Fperpustakaan');
        expect(riwayat.alamat, ['/beranda', '/perpustakaan', '/daftar?ke=%2Fperpustakaan']);
        await kembali(tester, riwayat);
        expect(riwayat.alamat, ['/beranda', '/daftar?ke=%2Fperpustakaan']);
        await kembali(tester, riwayat);
        expect(_lokasi(tester), '/daftar');
        expect(riwayat.alamat, ['/daftar'], reason: 'Kembali berikutnya meninggalkan portal');
        expect(riwayat.judul, ['Pendaftaran | Portal Ayo Kuliah']);
      });

      testWidgets('sesudah Keluar', (tester) async {
        final riwayat = RiwayatPeramban(tester);
        final dunia = await _mulai(tester, user: _peserta, anggota: anggota);
        await _ke(tester, '/jadwal');
        dunia.keluarLewatTombol();
        await tester.pumpAndSettle();
        expect(riwayat.alamat, ['/beranda', '/masuk']);
        await kembali(tester, riwayat);
        expect(find.byType(HalamanMasuk), findsOneWidget);
        expect(riwayat.alamat, ['/masuk']);
        expect(riwayat.judul, ['Masuk | Portal Ayo Kuliah']);
      });

      testWidgets('keluar dari akun tanpa profil lewat Data saya, lalu masuk dengan akun yang benar', (tester) async {
        final riwayat = RiwayatPeramban(tester);
        final dunia = await _mulai(tester, user: _tentor, punyaProfil: false);
        expect(_jalur(tester), '/lengkapi-profil');
        unawaited(_router(tester).push('/data-saya'));
        await tester.pumpAndSettle();
        dunia.keluarLewatTombol();
        await tester.pumpAndSettle();
        dunia.siapkan(_peserta, anggota: anggota);
        dunia.masuk(_peserta);
        await tester.pumpAndSettle();
        expect(riwayat.alamat, ['/lengkapi-profil', '/beranda']);
        await kembali(tester, riwayat);
        expect(_lokasi(tester), '/beranda');
        expect(riwayat.alamat, ['/beranda']);
        expect(riwayat.judul, ['Beranda | Portal Ayo Kuliah']);
      });
    });
  });

  testWidgets('judul tab browser menyebut halaman yang tampil', (tester) async {
    final judul = <String>[];
    final asli = pasangJudulPeramban;
    pasangJudulPeramban = judul.add;
    addTearDown(() => pasangJudulPeramban = asli);
    await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta));
    expect(judul.last, 'Beranda | Portal Ayo Kuliah');
    unawaited(_router(tester).push('/data-saya'));
    await tester.pumpAndSettle();
    expect(judul.last, 'Data saya | Portal Ayo Kuliah');
    _router(tester).pop();
    await tester.pumpAndSettle();
    expect(judul.last, 'Beranda | Portal Ayo Kuliah');
    await _ke(tester, '/tidak-ada');
    expect(judul.last, 'Portal Ayo Kuliah');
  });

  group('profil dimuat ulang', () {
    testWidgets('"Coba lagi" di Data saya: bagian yang gagal dimuat ulang di tempat, profil yang sudah terbaca tidak dibaca ulang', (tester) async {
      final dunia = await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      final kunci = KunciRepo.absenSaya(idProgramContoh, uidPesertaContoh);
      dunia.repo.gagal(kunci, FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
      unawaited(_router(tester).push('/data-saya'));
      await tester.pumpAndSettle();
      final cobaLagi = find.descendant(of: find.byWidgetPredicate((w) => w is KartuBagian && w.judul == 'Riwayat hadir'), matching: find.text('Coba lagi'));
      expect(cobaLagi, findsOneWidget);

      dunia
        ..tahanProfil = Completer<void>()
        ..repo.isi(kunci, const <Absen>[]);
      await tester.ensureVisible(cobaLagi);
      await tester.tap(cobaLagi);
      await tester.pumpAndSettle();
      expect(_wadah(tester).read(penggunaProvider).isLoading, isFalse);
      expect(_lokasi(tester), '/data-saya');
      expect(cobaLagi, findsNothing);
    });

    testWidgets('profil akun yang sama dibaca ulang: halaman yang terbuka tetap terbuka', (tester) async {
      final dunia = await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      unawaited(_router(tester).push('/data-saya'));
      await tester.pumpAndSettle();
      expect(find.byType(HalamanDataSaya), findsOneWidget);

      final tahan = dunia.tahanProfil = Completer<void>();
      _wadah(tester).invalidate(penggunaProvider);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(_wadah(tester).read(penggunaProvider).isLoading, isTrue, reason: 'server belum menjawab');
      expect(_lokasi(tester), '/data-saya');
      expect(find.byType(HalamanMemuat), findsNothing);
      expect(find.byType(HalamanDataSaya), findsOneWidget);

      tahan.complete();
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/data-saya');
    });

    testWidgets('akun berganti: profil akun yang baru tetap ditunggu di /memuat, bukan dikira belum punya profil', (tester) async {
      final dunia = await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      dunia.keluarLewatTombol();
      await tester.pumpAndSettle();
      expect(_lokasi(tester), '/masuk');

      final tahan = dunia.tahanProfil = Completer<void>();
      dunia.siapkan(_tentor, anggota: anggotaDiterima(PeranProgram.tentor, uid: uidTentorContoh));
      dunia.masuk(_tentor);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(_jalur(tester), '/memuat');
      expect(find.byType(HalamanMemuat), findsOneWidget);
      tahan.complete();
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/beranda');
    });
  });

  group('router tidak membocorkan pendengar', () {
    testWidgets('setelah ProviderScope dibuang, perubahan login tidak melempar apa pun', (tester) async {
      final dunia = await _mulai(tester, user: _peserta, anggota: anggotaDiterima(PeranProgram.peserta));
      expect(_jalur(tester), '/beranda');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      dunia.keluar();
      dunia.masuk(_peserta);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('perubahan keanggotaan memutakhirkan tujuan: pendaftaran dibatalkan di beranda menuju /daftar', (tester) async {
      final dunia = await _mulai(tester, user: _peserta, anggota: anggotaMenunggu(PeranProgram.peserta));
      expect(_jalur(tester), '/beranda');
      expect(find.text('Pendaftaranmu sedang ditinjau panitia'), findsOneWidget);
      dunia.repo.isiKeanggotaan(uidPesertaContoh, null);
      await tester.pumpAndSettle();
      expect(_jalur(tester), '/daftar');
    });
  });
}
