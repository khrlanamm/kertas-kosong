import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Consumer;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/data/wilayah.dart';
import 'package:portal/halaman/auth/lengkapi_profil.dart';
import 'package:portal/halaman/siswa/profil.dart';
import 'package:portal/layanan/batas_tulis.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/repo.dart';
import 'package:portal/rute_bimbel/rute_path.dart';
import 'package:portal/tema.dart' show buatTema;
import 'package:portal/util/bimbel/draf_form.dart';
import 'package:portal/util/versi_portal.dart';
import 'package:portal/widget/bilah_atas.dart';
import 'package:portal/widget/bimbel/foto_akun.dart' show KolomFotoProfil, fotoAkunProvider, pesanFotoProfilBesar;
import 'package:portal/widget/form_profil.dart';

import '../bantu/bantu_telusur.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../daftar/bantu_daftar.dart' show fotoAkunAda, fotoAkunKosong, penggunaLengkap, pngKecil, siapkanLokal;
import '../rute/bantu_rute.dart';
import 'bantu_privasi.dart';

/// Formulir pendaftaran palsu: tombol membuka Profil di atasnya (push) dengan tujuan kembali ke sini.
const String _form = '/program/p1/daftar/peserta';

GoRouter _router({String lokasi = '/profil'}) => GoRouter(
  initialLocation: lokasi,
  routes: [
    GoRoute(path: '/profil', builder: (context, state) => HalamanProfil(ke: state.uri.queryParameters['ke'])),
    GoRoute(path: Rute.lengkapiProfil, builder: (context, state) => const HalamanLengkapiProfil()),
    GoRoute(
      path: _form,
      builder: (context, state) => Scaffold(
        body: Column(
          children: [
            const Text('Formulir palsu'),
            Consumer(builder: (context, ref, _) => Text(ref.watch(fotoAkunProvider).value?.bytes == null ? 'Tanpa foto' : 'Ada foto')),
            TextButton(onPressed: () => context.push(Rute.profilKe(_form)), child: const Text('Buka profil')),
          ],
        ),
      ),
    ),
    for (final p in ['/data-saya', '/beranda', '/masuk'])
      GoRoute(path: p, builder: (context, state) => Scaffold(appBar: AppBar(), body: Center(child: Text('tujuan $p')))),
  ],
);

/// Pengganti [Repo]: hanya `simpanProfil` yang hidup; mencatat semua argumennya.
class _RepoProfil implements Repo {
  _RepoProfil(this.urutan);

  /// Catatan bersama urutan penyimpanan (dokumen dulu, baru foto).
  final List<String> urutan;
  final List<({Pengguna profil, bool baru, Pengguna? sebelum, bool catatSetuju})> disimpan = [];
  Object? galat;

  /// Diisi: simpanannya baru dijawab server lewat ini.
  Completer<void>? server;

  @override
  Future<void> simpanProfil(Pengguna p, {required bool baru, Pengguna? sebelum, bool catatSetuju = false}) async {
    if (galat != null) throw galat!;
    urutan.add('dokumen');
    disimpan.add((profil: p, baru: baru, sebelum: sebelum, catatSetuju: catatSetuju));
    if (server != null) await batasiTulis(server!.future);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

typedef _Pasangan = ({GoRouter router, FungsiLamaPalsu lama, AuthLayananPalsu auth, _RepoProfil repo, FakeFungsiBimbel fungsi});

/// Daftar negara yang cukup panjang untuk dicari.
const Wilayah _wilayahBanyakNegara = Wilayah(
  provinsi: {
    'Jawa Timur': ['Kota Contoh', 'Kabupaten Contoh'],
  },
  negara: ['Afganistan', 'Amerika Serikat', 'Australia', 'Belanda', 'Côte d’Ivoire', 'Jepang', 'Malaysia', 'Mesir', 'Singapura', 'Turki'],
);

/// Jam tes: 1 Februari 2027.
final DateTime _kini = DateTime.utc(2027, 2, 1, 5);

Future<_Pasangan> _pasang(
  WidgetTester tester, {
  bool admin = false,
  Pengguna? pengguna,
  Stream<Pengguna?>? aliranPengguna,
  String lokasi = '/profil',
  Map<String, Object?>? fotoAkun,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  Override? wilayah,
  bool asetAsli = false,
  bool tunggu = true,
  DateTime? sekarang,
  PenyimpanDrafMemori? draf,
}) async {
  final urutan = <String>[];
  final lama = FungsiLamaPalsu();
  final auth = AuthLayananPalsu();
  final repo = _RepoProfil(urutan);
  final fungsi = FakeFungsiBimbel()
    ..atur(Kontrak.callableAmbilFoto, fotoAkun ?? fotoAkunAda, aksi: Kontrak.aksiAmbilFotoAkun)
    ..atur(Kontrak.callableAmbilFoto, {'dicatat': true}, aksi: Kontrak.aksiAmbilFotoLaporGagal);
  final router = _router(lokasi: lokasi);
  await pasangRouter(
    tester,
    router,
    [
      if (aliranPengguna != null) penggunaProvider.overrideWith((ref) => aliranPengguna) else penggunaPalsu(pengguna ?? penggunaContoh(admin: admin)),
      authPalsu(uidSaya),
      fungsiProvider.overrideWithValue(lama),
      layananAuthProvider.overrideWithValue(auth),
      repoProvider.overrideWithValue(repo),
      fungsiBimbelProvider.overrideWithValue(fungsi),
      if (!asetAsli) wilayah ?? wilayahProvider.overrideWith((ref) => wilayahContoh),
      jamTetap(sekarang ?? _kini),
      penyimpanDrafProvider.overrideWithValue(draf ?? PenyimpanDrafMemori()),
    ],
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
    tunggu: tunggu,
  );
  return (router: router, lama: lama, auth: auth, repo: repo, fungsi: fungsi);
}

String _lokasi(GoRouter r) => r.routerDelegate.currentConfiguration.last.matchedLocation;

Future<void> _ketuk(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _kunci(String k) => find.byKey(ValueKey(k));

Future<void> _isi(WidgetTester tester, String kunci, String teks) async {
  final f = _kunci(kunci);
  await tester.ensureVisible(f);
  await tester.enterText(f, teks);
  await tester.pumpAndSettle();
}

/// Pilih [nilai] di dropdown, atau di dialog negara, yang dibuka lewat kolom berkunci [kunci].
Future<void> _pilih(WidgetTester tester, String kunci, String nilai) async {
  await _ketuk(tester, _kunci(kunci));
  await tester.tap(find.text(nilai).last);
  await tester.pumpAndSettle();
}

Future<void> _simpan(WidgetTester tester) => _ketuk(tester, _kunci('tombol-simpan-profil'));

/// Isi semua kolom wajib akun baru di Lengkapi profil. Fotonya dari akun ([fotoAkunAda]).
Future<void> _isiAkunBaru(WidgetTester tester) async {
  await _isi(tester, 'profil-nama', 'Rani Contoh');
  await _ketuk(tester, _kunci('profil-jenis-kelamin-${Kontrak.jenisKelaminPerempuan}'));
  await _isi(tester, 'profil-nohp', '081234567890');
  await _isi(tester, 'profil-instagram', 'rani.contoh');
  await _ketuk(tester, _kunci('profil-tanggal-lahir-'));
  await tester.enterText(find.descendant(of: find.byType(DatePickerDialog), matching: find.byType(TextFormField)), '20012005');
  await _ketuk(tester, find.text('OK'));
  await _pilih(tester, 'profil-provinsi', 'Jawa Timur');
  await _pilih(tester, 'profil-kota', 'Kota Contoh');
  await _isi(tester, 'profil-alamat', 'Jalan Contoh Nomor 1');
  await _isi(tester, 'profil-kodepos', '61155');
  await _ketuk(tester, _kunci('profil-jenjang-${Kontrak.jenjangSma}'));
  await _isi(tester, 'profil-sekolah', 'SMA Contoh 1');
  await _pilih(tester, 'profil-kelas', 'XII');
  await _isi(tester, 'profil-minat-jurusan-0', 'Kedokteran');
  await _isi(tester, 'profil-minat-kampus-0', 'Universitas Airlangga');
  await _ketuk(tester, _kunci('profil-setuju-data'));
}

/// Isi kolom teks berkunci [kunci].
String _teksKolom(WidgetTester tester, String kunci) => tester.widget<TextFormField>(_kunci(kunci)).controller!.text;

/// Pesan galat [pesan] tampil di dalam isian berkunci [kunci].
Finder _galatDi(String kunci, String pesan) => find.descendant(of: _kunci(kunci), matching: find.text(pesan));

const GalatBimbel _putus = GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);

/// Tekan simpan tanpa menunggu jeda kiriman ulang.
Future<void> _ketukSimpan(WidgetTester tester) async {
  await tester.ensureVisible(_kunci('tombol-simpan-profil'));
  await tester.pumpAndSettle();
  await tester.tap(_kunci('tombol-simpan-profil'));
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
}

/// Simpan dan tunggu semua kiriman ulang foto habis.
Future<void> _simpanSampaiGagal(WidgetTester tester) async {
  await _ketukSimpan(tester);
  await tester.pump(const Duration(seconds: 2));
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

/// Tekan simpan dan tunggu sampai [batasTulis] lewat. Server baru menjawab lewat hasilnya.
Future<Completer<void>> _tunda(WidgetTester tester, _Pasangan h) async {
  h.fungsi.atur(Kontrak.callableAmbilFoto, {'disinkron': 0}, aksi: Kontrak.aksiAmbilFotoAkunSimpan);
  final server = h.repo.server = Completer<void>();
  await _ketukSimpan(tester);
  await tester.pump(batasTulis);
  await tester.pump();
  return server;
}

/// Tunggu animasi pindah halaman; pumpAndSettle tidak pernah selesai selama tombol simpan berputar.
Future<void> _tungguPindah(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Tekan tombol kembali selagi tombol simpan masih berputar.
Future<void> _kembali(WidgetTester tester) async {
  await tester.tap(find.byType(BackButton));
  await _tungguPindah(tester);
}

const String _dipulihkan = 'Isianmu yang belum disimpan dipulihkan.';

/// Isi penyimpanan tab sesudah halamannya dimuat ulang browser: berbeda dari menutup halaman, formulir lama tidak sempat membuang
/// drafnya.
PenyimpanDrafMemori _muatUlang(PenyimpanDrafMemori draf) => PenyimpanDrafMemori(Map.of(draf.isi));

/// Pilih foto profil baru.
Future<void> _pilihFoto(WidgetTester tester) async {
  tester.widget<KolomFotoProfil>(find.byType(KolomFotoProfil)).onPilih((bytes: pngKecil, lebar: 1, tinggi: 1, tipe: 'image/png'));
  await tester.pumpAndSettle();
}

/// Profil yang disimpan [h] sampai di server, seperti yang terbaca sesudahnya.
Pengguna _yangTersimpan(_Pasangan h) => Pengguna.dariMap(uidSaya, {...h.repo.disimpan.last.profil.keSimpan(), 'adaFoto': true});

/// Pilih [butir] di menu Akun.
Future<void> _menuAkun(WidgetTester tester, String butir) async {
  await tester.tap(find.byTooltip('Akun'));
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byType(PopupMenuItem<String>), matching: find.text(butir)));
  await tester.pumpAndSettle();
}

List<PanggilanFungsi> _kirimanFoto(_Pasangan h) => h.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkunSimpan);

List<Map<String, Object?>> _laporan(_Pasangan h) => [
  for (final p in h.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoLaporGagal)) p.data,
];

/// Pesan validasi tampil di formulir.
Future<void> _adaPesan(WidgetTester tester, List<String> daftar) async {
  for (final pesan in daftar) {
    expect(find.text(pesan, skipOffstage: false), findsWidgets, reason: pesan);
  }
}

/// Tema dan font portal, untuk tes yang mengukur teks.
void _pakaiTemaPortal() {
  temaUji = buatTema();
  addTearDown(() => temaUji = null);
}

void main() {
  setUpAll(() async {
    await siapkanLokal();
    await muatFontPortal();
  });

  test('versi portal bawaan adalah dev bila tidak diisi saat build', () {
    expect(versiPortal, 'dev');
  });

  testWidgets('menampilkan versi portal, tautan Data saya, menu akun, dan tombol kembali', (tester) async {
    await _pasang(tester);
    expect(find.text('Profil'), findsWidgets);
    expect(find.text('Versi portal'), findsOneWidget);
    expect(find.text(versiPortal), findsOneWidget);
    expect(find.text('Data saya'), findsOneWidget);
    expect(find.byType(MenuAkun), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    expect(find.text('Simpan perubahan'), findsOneWidget);
    expect(find.text('Keluar'), findsOneWidget);
    expect(find.text('Hapus akun dan data saya'), findsOneWidget);
    // Label jenis akun mengikuti status di profil.
    expect(find.text('Siswa SMA'), findsWidgets);
    // Tanpa tujuan kembali: tidak ada tombol ke formulir.
    expect(find.text('Kembali ke formulir'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tautan Data saya membuka /data-saya', (tester) async {
    final h = await _pasang(tester);
    await _ketuk(tester, find.text('Data saya'));
    expect(h.router.state.uri.path, '/data-saya');
  });

  testWidgets('kembali tanpa riwayat menuju beranda', (tester) async {
    final h = await _pasang(tester);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(h.router.state.uri.path, '/beranda');
  });

  group('perubahan belum disimpan', () {
    testWidgets('kembali dengan perubahan: konfirmasi; Batal tetap di sini, Buang pergi', (tester) async {
      final h = await _pasang(tester);
      await _isi(tester, 'profil-instagram', 'akun.baru');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(h.router.state.uri.path, '/profil');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
      await tester.pumpAndSettle();
      expect(h.router.state.uri.path, '/beranda');
    });

    testWidgets('mengganti jenis kelamin juga dihitung perubahan', (tester) async {
      await _pasang(tester);
      await _ketuk(tester, _kunci('profil-jenis-kelamin-${Kontrak.jenisKelaminLakiLaki}'));
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsOneWidget);
    });

    testWidgets('kembali tanpa perubahan atau sesudah tersimpan: tanpa konfirmasi', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap());
      await _isi(tester, 'profil-instagram', 'akun.baru');
      await _simpan(tester);
      expect(h.repo.disimpan, hasLength(1));
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsNothing);
      expect(h.router.state.uri.path, '/beranda');
    });
  });

  group('tombol Keluar', () {
    final tombol = <String, Future<void> Function(WidgetTester)>{
      'di menu Akun': (t) => _menuAkun(t, 'Keluar'),
      'di bawah formulir': (t) => _ketuk(t, find.widgetWithText(OutlinedButton, 'Keluar')),
    };
    for (final MapEntry(key: nama, value: tekan) in tombol.entries) {
      testWidgets('$nama dengan perubahan: bertanya; Batal membiarkan isian, Keluar mengeluarkan akun sekali', (tester) async {
        final h = await _pasang(tester);
        await _isi(tester, 'profil-instagram', 'akun.baru');
        await tekan(tester);
        expect(find.text('Keluar tanpa menyimpan?'), findsOneWidget);
        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();
        expect(h.auth.keluarDipanggil, 0);
        expect(find.text('akun.baru'), findsOneWidget);

        await tekan(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Keluar'));
        await tester.pumpAndSettle();
        expect(h.auth.keluarDipanggil, 1);
      });

      testWidgets('$nama selagi ada simpanan yang belum terkirim: bertanya, karena keluar menghapusnya', (tester) async {
        final h = await _pasang(tester);
        tulisanTertunda.value = 1;
        addTearDown(() => tulisanTertunda.value = 0);
        await tekan(tester);
        expect(find.text('Ada perubahan yang belum terkirim ke server. Keluar sekarang akan menghapusnya.'), findsOneWidget);
        await tester.tap(find.text('Batal'));
        await tester.pumpAndSettle();
        expect(h.auth.keluarDipanggil, 0);

        await tekan(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Keluar'));
        await tester.pumpAndSettle();
        expect(h.auth.keluarDipanggil, 1);
      });

      testWidgets('$nama tanpa perubahan: langsung keluar', (tester) async {
        final h = await _pasang(tester);
        await tekan(tester);
        expect(find.byType(AlertDialog), findsNothing);
        expect(h.auth.keluarDipanggil, 1);
      });
    }
  });

  testWidgets('menu Akun > Profil di halaman Profil: tidak membuka halaman kedua, isian tetap', (tester) async {
    final h = await _pasang(tester);
    await _isi(tester, 'profil-instagram', 'akun.baru');
    await _menuAkun(tester, 'Profil');
    expect(h.router.routerDelegate.currentConfiguration.matches, hasLength(1));
    expect(find.text('akun.baru'), findsOneWidget);

    await _menuAkun(tester, 'Data saya');
    expect(_lokasi(h.router), '/data-saya');
    expect(h.router.routerDelegate.currentConfiguration.matches, hasLength(2));
  });

  testWidgets('hapus akun membuka blok Hapus akun saya di Data saya, tanpa dialog dan tanpa memanggil fungsi', (tester) async {
    final h = await _pasang(tester);
    expect(find.textContaining('Penghapusannya ada di halaman Data saya'), findsOneWidget);
    await _ketuk(tester, find.text('Hapus akun dan data saya'));
    expect(find.text('Hapus akun?'), findsNothing);
    expect(h.router.state.uri.toString(), '/data-saya?bagian=hapus-akun');
    expect(h.lama.hapusDipanggil, 0);
    expect(h.auth.keluarDipanggil, 0);
  });

  testWidgets('admin tidak melihat tombol hapus akun tetapi tetap melihat versi dan Data saya', (tester) async {
    await _pasang(tester, admin: true);
    expect(find.text('Hapus akun dan data saya'), findsNothing);
    expect(find.text('Versi portal'), findsOneWidget);
    expect(find.text('Data saya'), findsOneWidget);
  });

  group('isian per status dan domisili', () {
    testWidgets('profil lengkap tersimpan apa adanya, tanpa persetujuan ulang dan tanpa mengirim foto', (tester) async {
      final h = await _pasang(tester);
      expect(_kunci('profil-setuju-data'), findsNothing);
      expect(_kunci('profil-setuju-wali'), findsNothing);
      expect(_kunci('profil-atribusi-wilayah'), findsOneWidget);
      await _simpan(tester);

      final s = h.repo.disimpan.single;
      expect(s.baru, isFalse);
      expect(s.catatSetuju, isFalse);
      expect(s.profil.keSimpan(), penggunaContoh().keSimpan());
      expect(h.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkunSimpan), isEmpty);
      expect(find.text('Profil tersimpan.'), findsOneWidget);
      expect(_lokasi(h.router), '/profil');
    });

    testWidgets('Instagram: tautan atau @ yang ditempel disimpan sebagai username; kosong dan tidak sah ditolak', (tester) async {
      final h = await _pasang(tester);
      await _isi(tester, 'profil-instagram', '');
      await _simpan(tester);
      expect(h.repo.disimpan, isEmpty);
      await _adaPesan(tester, ['Username Instagram wajib diisi.']);

      await _isi(tester, 'profil-instagram', 'nama dengan spasi');
      await _simpan(tester);
      expect(h.repo.disimpan, isEmpty);

      await _isi(tester, 'profil-instagram', 'https://www.instagram.com/Rani.Contoh/?igsh=abc123def456');
      await _simpan(tester);
      expect(h.repo.disimpan.single.profil.instagram, 'rani.contoh');
      expect(h.repo.disimpan.single.profil.keSimpan()['instagram'], 'rani.contoh');
    });

    testWidgets('jenis kelamin: akun lama tanpa isian dibuka tanpa galat, wajib dipilih saat menyimpan (A-176)', (tester) async {
      final lama = penggunaContoh();
      final tanpa = Pengguna.dariMap(lama.uid, {...lama.keSimpan(), 'email': lama.email, 'adaFoto': true}..remove('jenisKelamin'));
      expect(tanpa.jenisKelamin, isEmpty);
      final h = await _pasang(tester, pengguna: tanpa);
      expect(_kunci('profil-jenis-kelamin'), findsOneWidget);
      expect(find.text('Pilih jenis kelamin.', skipOffstage: false), findsNothing, reason: 'tidak ditandai sebelum menyimpan');
      expect(find.text('Laki-laki'), findsOneWidget);
      expect(find.text('Perempuan'), findsOneWidget);

      await _simpan(tester);
      expect(h.repo.disimpan, isEmpty);
      await _adaPesan(tester, ['Pilih jenis kelamin.']);

      await _ketuk(tester, _kunci('profil-jenis-kelamin-${Kontrak.jenisKelaminLakiLaki}'));
      expect(find.text('Pilih jenis kelamin.', skipOffstage: false), findsNothing);
      await _simpan(tester);
      final p = h.repo.disimpan.single.profil;
      expect(p.jenisKelamin, Kontrak.jenisKelaminLakiLaki);
      expect(p.keSimpan()['jenisKelamin'], 'lakiLaki');
    });

    testWidgets('jenis kelamin tersimpan terpilih dan bisa diganti', (tester) async {
      final h = await _pasang(tester);
      final perempuan = tester.widget<RadioGroup<String>>(
        find.ancestor(of: _kunci('profil-jenis-kelamin-${Kontrak.jenisKelaminPerempuan}'), matching: find.byType(RadioGroup<String>)),
      );
      expect(perempuan.groupValue, Kontrak.jenisKelaminPerempuan);
      await _ketuk(tester, _kunci('profil-jenis-kelamin-${Kontrak.jenisKelaminLakiLaki}'));
      await _simpan(tester);
      expect(h.repo.disimpan.single.profil.jenisKelamin, Kontrak.jenisKelaminLakiLaki);
    });

    testWidgets('nomor dirapikan, minat bisa ditambah', (tester) async {
      final h = await _pasang(tester);
      await _isi(tester, 'profil-nohp', '+62 812-3456-7899');
      await _ketuk(tester, _kunci('profil-tambah-minat'));
      await _isi(tester, 'profil-minat-jurusan-1', 'Farmasi');
      await _isi(tester, 'profil-minat-kampus-1', 'UGM');
      await _simpan(tester);
      final p = h.repo.disimpan.single.profil;
      expect(p.noHp, '081234567899');
      expect([for (final m in p.minat) m.keMap()], [
        {'kampus': 'Universitas Contoh', 'jurusan': 'Teknik Contoh'},
        {'kampus': 'UGM', 'jurusan': 'Farmasi'},
      ]);
    });

    testWidgets('semua kolom wajib: profil yang hanya bernama tidak tersimpan', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaContoh(lengkap: false), fotoAkun: fotoAkunKosong);
      await _simpan(tester);
      expect(h.repo.disimpan, isEmpty);
      await _adaPesan(tester, [
        'Foto profil wajib diunggah.',
        'Pilih jenis kelamin.',
        'Pilih provinsi.',
        'Pilih statusmu.',
        'Centang persetujuan untuk melanjutkan.',
      ]);
    });

    group('daftar wilayah belum termuat', () {
      const pesan = 'Domisili belum bisa dipilih karena daftar wilayah belum termuat. Tunggu sebentar atau tekan Coba lagi.';

      /// Seperti [_ketuk] tanpa `pumpAndSettle`: batang tunggu daftar wilayah tidak pernah diam.
      Future<void> ketuk(WidgetTester tester, Finder f) async {
        await tester.ensureVisible(f);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(f);
        await tester.pump(const Duration(milliseconds: 300));
      }

      Override tidakSelesai() => wilayahProvider.overrideWith((ref) => Completer<Wilayah>().future);

      testWidgets('pindah ke luar negeri: tidak disimpan, pesannya terlihat, ada Coba lagi', (tester) async {
        final h = await _pasang(tester, wilayah: tidakSelesai(), tunggu: false);
        await tester.pump(const Duration(milliseconds: 300));
        await ketuk(tester, _kunci('profil-domisili-luar'));
        await ketuk(tester, _kunci('tombol-simpan-profil'));
        expect(h.repo.disimpan, isEmpty);
        expect(find.text(pesan, skipOffstage: false), findsOneWidget);
        expect(find.text('Coba lagi', skipOffstage: false), findsOneWidget);
      });

      testWidgets('profil dengan domisili tersimpan tetap bisa disimpan', (tester) async {
        final h = await _pasang(tester, wilayah: tidakSelesai(), tunggu: false);
        await tester.pump(const Duration(milliseconds: 300));
        await ketuk(tester, _kunci('tombol-simpan-profil'));
        expect(h.repo.disimpan.single.profil.provinsi, 'Jawa Timur');
      });

      testWidgets('Coba lagi memuat ulang aset yang tadi gagal', (tester) async {
        var gagal = true;
        const aset = {'assets/wilayah.json': '{"Jawa Timur":["Kabupaten Gresik"]}', 'assets/negara.json': '["Malaysia"]'};
        tester.binding.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', (pesanAset) async {
          final kunci = utf8.decode(pesanAset!.buffer.asUint8List(pesanAset.offsetInBytes, pesanAset.lengthInBytes));
          final isi = aset[kunci];
          return gagal || isi == null ? null : ByteData.sublistView(Uint8List.fromList(utf8.encode(isi)));
        });
        addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', null));
        // Provider asli: pemuatan asetnya yang diuji.
        await _pasang(tester, asetAsli: true, tunggu: false);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Daftar wilayah gagal dimuat.', skipOffstage: false), findsOneWidget);

        gagal = false;
        await ketuk(tester, find.text('Coba lagi', skipOffstage: false));
        await tester.pumpAndSettle();
        expect(_kunci('profil-provinsi'), findsOneWidget);
      });
    });

    testWidgets('tinggal di luar negeri: negara, kota, nomor internasional, dan alamat Indonesia', (tester) async {
      final h = await _pasang(tester);
      expect(_kunci('profil-negara'), findsNothing);
      await _ketuk(tester, _kunci('profil-domisili-luar'));
      expect(find.text('Alamat di Indonesia'), findsOneWidget);
      await _simpan(tester);
      expect(h.repo.disimpan, isEmpty);
      await _adaPesan(tester, ['Pilih negara tempat tinggalmu.']);

      await _pilih(tester, 'profil-negara', 'Malaysia');
      await _isi(tester, 'profil-kota-luar', 'Kuala Lumpur');
      await _isi(tester, 'profil-nohp', '+60 12-345 6789');
      await _simpan(tester);
      final p = h.repo.disimpan.single.profil;
      expect(p.negara, 'Malaysia');
      expect(p.kotaLuar, 'Kuala Lumpur');
      expect(p.noHp, '+60123456789');
      expect(p.provinsi, 'Jawa Timur');
      expect(p.kodePos, '61155');
    });

    testWidgets('negara dipilih lewat dialog dengan pencarian; menutup dialog tidak mengubah pilihan', (tester) async {
      final h = await _pasang(tester, wilayah: wilayahProvider.overrideWith((ref) => _wilayahBanyakNegara));
      await _ketuk(tester, _kunci('profil-domisili-luar'));
      await _ketuk(tester, _kunci('profil-negara'));
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Afganistan'), findsOneWidget);
      // Di ponsel kotak cari tidak langsung terfokus, supaya daftarnya terlihat dulu.
      expect(tester.widget<TextField>(_kunci('cari-negara')).autofocus, isFalse);

      await tester.enterText(_kunci('cari-negara'), '  cote d\'iv');
      await tester.pumpAndSettle();
      expect(find.text('Côte d’Ivoire'), findsOneWidget);
      expect(find.text('Afganistan'), findsNothing);
      await tester.enterText(_kunci('cari-negara'), 'tidak ada negaranya');
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada negara yang cocok dengan pencarian.'), findsOneWidget);
      await tester.tap(find.byTooltip('Tutup daftar negara'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(find.descendant(of: _kunci('profil-negara'), matching: find.text('Pilih negara')), findsOneWidget);

      await _ketuk(tester, _kunci('profil-negara'));
      expect(tester.widget<TextField>(_kunci('cari-negara')).controller!.text, isEmpty);
      await tester.enterText(_kunci('cari-negara'), 'SINGA');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Singapura'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: _kunci('profil-negara'), matching: find.text('Singapura')), findsOneWidget);
      await _isi(tester, 'profil-kota-luar', 'Singapura');
      await _isi(tester, 'profil-nohp', '+6591234567');
      await _simpan(tester);
      expect(h.repo.disimpan.single.profil.negara, 'Singapura');

      // Dibuka lagi: pilihan sekarang ditandai.
      await _ketuk(tester, _kunci('profil-negara'));
      expect(tester.widget<ListTile>(find.widgetWithText(ListTile, 'Singapura')).selected, isTrue);
      await tester.tap(find.byTooltip('Tutup daftar negara'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: _kunci('profil-negara'), matching: find.text('Singapura')), findsOneWidget);
    });

    testWidgets('dialog negara tetap bisa dipakai saat keyboard ponsel terbuka', (tester) async {
      await _pasang(tester, lebar: 360, tinggi: 640, skala: 2.0, wilayah: wilayahProvider.overrideWith((ref) => _wilayahBanyakNegara));
      await _ketuk(tester, _kunci('profil-domisili-luar'));
      await _ketuk(tester, _kunci('profil-negara'));
      await tester.tap(_kunci('cari-negara'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getBottomLeft(_kunci('cari-negara')).dy, lessThan(340));
      await tester.enterText(_kunci('cari-negara'), 'malay');
      await tester.pumpAndSettle();
      final hasil = find.widgetWithText(ListTile, 'Malaysia');
      expect(tester.getBottomLeft(hasil).dy, lessThanOrEqualTo(340));
      await tester.tap(hasil);
      await tester.pumpAndSettle();
      expect(find.descendant(of: _kunci('profil-negara'), matching: find.text('Malaysia')), findsOneWidget);
    });

    testWidgets('negara tersimpan yang tidak ada di daftar dianggap belum dipilih', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap(negara: 'Atlantis', kotaLuar: 'Kota Laut', noHp: '+60123456789'));
      expect(find.descendant(of: _kunci('profil-negara'), matching: find.text('Pilih negara')), findsOneWidget);
      await _simpan(tester);
      expect(h.repo.disimpan, isEmpty);
      await _adaPesan(tester, ['Pilih negara tempat tinggalmu.']);
    });

    testWidgets('S2 meminta kuliah S1 dan S2; isian sekolah tidak ikut disimpan', (tester) async {
      final h = await _pasang(tester);
      await _ketuk(tester, _kunci('profil-jenjang-${Kontrak.jenjangS2}'));
      expect(_kunci('profil-sekolah'), findsNothing);
      await _simpan(tester);
      expect(h.repo.disimpan, isEmpty);

      for (final awalan in ['s1', 's2']) {
        await _isi(tester, 'profil-$awalan-kampus', 'Universitas $awalan');
        await _isi(tester, 'profil-$awalan-fakultas', 'Fakultas $awalan');
        await _isi(tester, 'profil-$awalan-prodi', 'Prodi $awalan');
        await _isi(tester, 'profil-$awalan-tahun', awalan == 's1' ? '2020' : '2025');
      }
      await _simpan(tester);
      final p = h.repo.disimpan.single.profil;
      expect(p.jenjang, Kontrak.jenjangS2);
      expect(p.s1!.keMap(), {'kampus': 'Universitas s1', 'fakultas': 'Fakultas s1', 'prodi': 'Prodi s1', 'tahunMasuk': '2020'});
      expect(p.s2!.tahunMasuk, '2025');
      expect(p.keSimpan().keys, isNot(contains('sekolah')));
      expect(p.keSimpan().keys, isNot(contains('minat')));
    });

    testWidgets('gap year meminta tahun lulus, bukan kelas', (tester) async {
      final h = await _pasang(tester);
      await _ketuk(tester, _kunci('profil-jenjang-${Kontrak.jenjangGapYear}'));
      expect(_kunci('profil-kelas'), findsNothing);
      await _isi(tester, 'profil-tahun-lulus', '2026');
      await _simpan(tester);
      final p = h.repo.disimpan.single.profil;
      expect(p.tahunLulus, '2026');
      expect(p.keSimpan().keys, isNot(contains('kelas')));
    });

    testWidgets('di bawah 18 tahun: izin orang tua wajib dicentang', (tester) async {
      // Belum pernah mencentang izin.
      final anak = Pengguna.dariMap(uidSaya, {...penggunaLengkap(tanggalLahir: '2010-05-17').keSimpan(), 'setujuWali': false, 'adaFoto': true});
      final h = await _pasang(tester, pengguna: anak);
      expect(find.text(teksIzinWaliProfil), findsOneWidget);
      await _simpan(tester);
      expect(h.repo.disimpan, isEmpty);
      await _adaPesan(tester, ['Centang izin orang tua atau wali untuk melanjutkan.']);
      await _ketuk(tester, _kunci('profil-setuju-wali'));
      await _simpan(tester);
      expect(h.repo.disimpan.single.profil.setujuWali, isTrue);
      expect(h.repo.disimpan.single.catatSetuju, isTrue, reason: 'waktu izin orang tua dicatat');
      await _isi(tester, 'profil-instagram', 'akun.baru');
      await _simpan(tester);
      expect(h.repo.disimpan.last.catatSetuju, isFalse, reason: 'izinnya sudah tercatat');
    });

    testWidgets('kebijakan berganti versi: persetujuan data diminta lagi', (tester) async {
      final lama = Pengguna.dariMap(uidSaya, {...penggunaContoh().keSimpan(), 'versiPersetujuan': '2025-01-01', 'adaFoto': true});
      final h = await _pasang(tester, pengguna: lama);
      await _simpan(tester);
      expect(h.repo.disimpan, isEmpty);
      await _ketuk(tester, _kunci('profil-setuju-data'));
      await _simpan(tester);
      expect(h.repo.disimpan.single.profil.versiPersetujuan, Kontrak.versiKebijakan);
      expect(h.repo.disimpan.single.catatSetuju, isTrue);
      // Sudah tersimpan: tidak diminta lagi, dan simpan berikutnya tidak mengganti waktunya.
      expect(_kunci('profil-setuju-data'), findsNothing);
      await _isi(tester, 'profil-instagram', 'akun.baru');
      await _simpan(tester);
      expect(h.repo.disimpan.last.catatSetuju, isFalse);
    });

    testWidgets('akun baru: dokumen dibuat beserta waktu persetujuannya', (tester) async {
      final h = await _pasang(tester, aliranPengguna: Stream.value(null), lokasi: Rute.lengkapiProfil);
      h.fungsi.atur(Kontrak.callableAmbilFoto, {'disinkron': 0}, aksi: Kontrak.aksiAmbilFotoAkunSimpan);
      await _isiAkunBaru(tester);
      await _simpan(tester);
      final s = h.repo.disimpan.single;
      expect((s.baru, s.sebelum, s.catatSetuju), (true, null, true));
      expect(s.profil.setujuData, isTrue);
      expect(_kirimanFoto(h), hasLength(1));
    });
  });

  group('hanya perubahan di formulir ini yang ditulis', () {
    testWidgets('nomor WhatsApp diganti di perangkat lain selagi formulir terbuka: mengubah kode pos tidak mengembalikannya', (tester) async {
      final awal = penggunaLengkap();
      final aliran = StreamController<Pengguna?>()..add(awal);
      addTearDown(aliran.close);
      final h = await _pasang(tester, aliranPengguna: aliran.stream);
      aliran.add(penggunaLengkap(noHp: '081299990000'));
      await tester.pumpAndSettle();
      await _isi(tester, 'profil-kodepos', '61156');
      await _simpan(tester);
      final pertama = h.repo.disimpan.single;
      expect(pertama.sebelum?.keSimpan(), awal.keSimpan(), reason: 'dibandingkan dengan isi saat formulir dibuka');

      await _isi(tester, 'profil-instagram', 'akun.baru');
      await _simpan(tester);
      expect(h.repo.disimpan.last.sebelum?.keSimpan(), pertama.profil.keSimpan(), reason: 'dibandingkan dengan simpanan sebelumnya');
    });

    testWidgets('simpanan yang ditolak bukan pembanding: simpan lagi menulis perubahan yang sama', (tester) async {
      final awal = penggunaLengkap();
      final h = await _pasang(tester, pengguna: awal);
      await _isi(tester, 'profil-kodepos', '61156');
      h.repo.galat = _putus;
      await _simpan(tester);
      h.repo.galat = null;
      await _simpan(tester);
      expect(h.repo.disimpan.single.sebelum?.keSimpan(), awal.keSimpan());
    });
  });

  testWidgets('teks yang kepanjangan tidak dipotong: Simpan menolaknya dengan batasnya', (tester) async {
    final h = await _pasang(tester);
    final panjang = 'Jalan Contoh Nomor 1 '.padRight(368, 'x');
    await _isi(tester, 'profil-alamat', panjang);
    expect(_teksKolom(tester, 'profil-alamat'), panjang);
    await _simpan(tester);
    expect(h.repo.disimpan, isEmpty);
    expect(_galatDi('profil-alamat', 'Alamat paling banyak 300 karakter.'), findsOneWidget);
    // Kolom angka pendek tetap berhenti sendiri.
    await _isi(tester, 'profil-kodepos', '6115599');
    expect(_teksKolom(tester, 'profil-kodepos'), '61155');
  });

  testWidgets('nama yang bukan huruf ditolak saat menyimpan', (tester) async {
    final h = await _pasang(tester);
    await _isi(tester, 'profil-nama', '........');
    await _simpan(tester);
    expect(h.repo.disimpan, isEmpty);
    expect(_galatDi('profil-nama', 'Tulis nama lengkapmu dengan huruf, sesuai yang ingin tercetak di sertifikat.'), findsOneWidget);
  });

  testWidgets('nama lama berawalan emoji: inisialnya utuh di menu akun dan kepala halaman', (tester) async {
    await _pasang(tester, pengguna: penggunaLengkap(nama: '\u{1F600} Rani'));
    expect(find.widgetWithText(CircleAvatar, '\u{1F600}'), findsNWidgets(2));
  });

  for (final lebar in const [320.0, 360.0, 390.0]) {
    for (final skala in const [1.0, 1.3, 1.5]) {
      testWidgets('pilihan jenis kelamin utuh di lebar ${lebar.toInt()} skala $skala', (tester) async {
        _pakaiTemaPortal();
        await _pasang(tester, lebar: lebar, skala: skala);
        await tester.ensureVisible(_kunci('profil-jenis-kelamin'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (final j in ['Laki-laki', 'Perempuan']) {
          final teks = paragraf(tester, find.text(j));
          expect(teks.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(teks.size.width + 0.5), reason: j);
        }
      });
    }
  }

  group('pilihan minat', () {
    /// Baris minat yang tampil, berurutan.
    List<(String, String)> minat(WidgetTester tester) => [
      for (var i = 0; _kunci('profil-minat-jurusan-$i').evaluate().isNotEmpty; i++)
        (_teksKolom(tester, 'profil-minat-jurusan-$i'), _teksKolom(tester, 'profil-minat-kampus-$i')),
    ];

    /// Simpan ditolak karena jenis kelamin kosong, lalu tambah pilihan kedua: Farmasi di Kampus Dua.
    Future<_Pasangan> ditolakLaluDuaPilihan(WidgetTester tester) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap(jenisKelamin: ''));
      await _simpan(tester);
      await _adaPesan(tester, ['Pilih jenis kelamin.']);
      await _ketuk(tester, _kunci('profil-tambah-minat'));
      await _isi(tester, 'profil-minat-jurusan-1', 'Farmasi');
      await _isi(tester, 'profil-minat-kampus-1', 'Kampus Dua');
      return h;
    }

    testWidgets('Hapus pilihan 1 sesudah simpan ditolak: formulir tetap tampil dan pilihan 2 naik', (tester) async {
      final h = await ditolakLaluDuaPilihan(tester);
      await _ketuk(tester, find.byTooltip('Hapus pilihan 1'));
      expect(tester.takeException(), isNull);
      expect(minat(tester), [('Farmasi', 'Kampus Dua')]);
      await _ketuk(tester, _kunci('profil-jenis-kelamin-${Kontrak.jenisKelaminPerempuan}'));
      await _simpan(tester);
      expect([for (final m in h.repo.disimpan.single.profil.minat) (m.jurusan, m.kampus)], [('Farmasi', 'Kampus Dua')]);
    });

    testWidgets('Hapus pilihan 2 sesudah simpan ditolak: formulir tetap tampil dan pilihan 1 utuh', (tester) async {
      await ditolakLaluDuaPilihan(tester);
      await _ketuk(tester, find.byTooltip('Hapus pilihan 2'));
      expect(tester.takeException(), isNull);
      expect(minat(tester), [('Teknik Contoh', 'Universitas Contoh')]);
      expect(find.byTooltip('Hapus pilihan 1'), findsNothing, reason: 'pilihan terakhir tidak bisa dihapus');
    });

    testWidgets('datang dari formulir (kolom langsung diperiksa): Hapus pilihan 1 tidak merusak halaman', (tester) async {
      final p = Pengguna.dariMap(uidSaya, {
        ...penggunaLengkap().keSimpan(),
        'minat': [
          {'kampus': 'Kampus Satu', 'jurusan': 'Hukum'},
          {'kampus': 'Kampus Dua', 'jurusan': 'Farmasi'},
        ],
        'adaFoto': true,
      });
      await _pasang(tester, pengguna: p, lokasi: Rute.profilKe(_form));
      await _ketuk(tester, find.byTooltip('Hapus pilihan 1'));
      expect(tester.takeException(), isNull);
      expect(minat(tester), [('Farmasi', 'Kampus Dua')]);
    });

    testWidgets('pilihan yang sama dengan pilihan sebelumnya ditolak; jurusan sama di kampus lain diterima', (tester) async {
      const sama = 'Pilihan ini sama dengan pilihan 1.';
      final h = await _pasang(tester);
      await _ketuk(tester, _kunci('profil-tambah-minat'));
      await _isi(tester, 'profil-minat-jurusan-1', '  teknik   CONTOH ');
      await _isi(tester, 'profil-minat-kampus-1', 'universitas contoh');
      await _simpan(tester);
      expect(h.repo.disimpan, isEmpty);
      expect(_galatDi('profil-minat-kampus-1', sama), findsOneWidget);
      expect(find.text(sama), findsOneWidget, reason: 'hanya pilihan yang belakangan yang ditandai');

      await _isi(tester, 'profil-minat-kampus-1', 'Kampus Lain');
      expect(find.text(sama), findsNothing);
      await _simpan(tester);
      expect(h.repo.disimpan.single.profil.minat, hasLength(2));
    });

    testWidgets('dua pilihan kosong bukan pilihan yang sama', (tester) async {
      final h = await _pasang(tester);
      await _ketuk(tester, _kunci('profil-tambah-minat'));
      await _ketuk(tester, _kunci('profil-tambah-minat'));
      await _simpan(tester);
      expect(h.repo.disimpan.single.profil.minat, hasLength(1));
    });
  });

  group('dialog Tanggal lahir', () {
    final isian = find.descendant(of: find.byType(DatePickerDialog), matching: find.byType(TextFormField));
    String isi(WidgetTester tester) => tester.widget<TextFormField>(isian).controller!.text;

    /// Buka dialognya dari profil yang tanggal lahirnya [tersimpan].
    Future<_Pasangan> buka(WidgetTester tester, {String tersimpan = '', DateTime? sekarang, double lebar = 390, double skala = 1}) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap(tanggalLahir: tersimpan), sekarang: sekarang, lebar: lebar, skala: skala);
      await _ketuk(tester, _kunci('profil-tanggal-lahir-$tersimpan'));
      expect(isian, findsOneWidget);
      return h;
    }

    Future<void> oke(WidgetTester tester) async {
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    testWidgets('belum diisi: kolomnya kosong, OK tanpa mengetik ditolak, dan Batal membiarkannya kosong', (tester) async {
      await buka(tester);
      expect(isi(tester), isEmpty);
      expect(tester.widget<EditableText>(find.descendant(of: isian, matching: find.byType(EditableText))).keyboardType, TextInputType.number);
      await oke(tester);
      expect(isian, findsOneWidget, reason: 'dialog tetap terbuka');
      expect(find.text('Tulis seperti 15/08/2008.'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Pilih tanggal'), findsOneWidget);
    });

    testWidgets('belum diisi, mode kalender: dibuka 17 tahun yang lalu, dan OK tanpa memilih hari membiarkannya kosong', (tester) async {
      await buka(tester);
      await tester.tap(find.byTooltip('Switch to calendar'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('January 2010'), findsOneWidget);
      await oke(tester);
      expect(find.byType(DatePickerDialog), findsNothing);
      expect(find.text('Pilih tanggal'), findsOneWidget);
    });

    testWidgets('belum diisi, mode kalender: tidak ada tanggal yang ditandai sebagai hari ini, dan bulannya bisa diganti', (tester) async {
      final semantik = tester.ensureSemantics();
      await buka(tester);
      await tester.tap(find.byTooltip('Switch to calendar'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('January 1, 2010')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Today')), findsNothing);
      semantik.dispose();
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      expect(find.text('February 2010'), findsOneWidget);
      await tester.tap(find.text('15'));
      await tester.pumpAndSettle();
      await oke(tester);
      expect(find.text('15 Februari 2010'), findsOneWidget);
    });

    testWidgets('sudah diisi: dialog berisi tanggal itu beserta tahunnya', (tester) async {
      await buka(tester, tersimpan: '2005-01-20');
      expect(isi(tester), '20/01/2005');
      expect(find.text('20 Jan 2005'), findsOneWidget);
      await oke(tester);
      expect(find.text('20 Januari 2005'), findsOneWidget);
    });

    testWidgets('angka saja cukup: 15082008 menjadi 15 Agustus 2008', (tester) async {
      final h = await buka(tester);
      await tester.enterText(isian, '15082008');
      await tester.pump();
      expect(isi(tester), '15/08/2008');
      await oke(tester);
      expect(find.text('15 Agustus 2008'), findsOneWidget);
      await _simpan(tester);
      expect(h.repo.disimpan.single.profil.tanggalLahir, '2008-08-15');
    });

    testWidgets('tahun dua angka dan tahun di luar batas ditolak dengan sebabnya', (tester) async {
      await buka(tester);
      await tester.enterText(isian, '15/08/08');
      await oke(tester);
      expect(find.text('Tulis seperti 15/08/2008.'), findsOneWidget);
      await tester.enterText(isian, '15/08/2020');
      await oke(tester);
      expect(find.text('Tahun lahir harus 1947 sampai 2015.'), findsOneWidget);
    });

    testWidgets('batas tahun mengikuti tanggal WIB, sama dengan pemeriksaan profil', (tester) async {
      // Masih 31 Desember 2026 di UTC, sudah 1 Januari 2027 di WIB.
      await buka(tester, sekarang: DateTime.utc(2026, 12, 31, 18));
      await tester.enterText(isian, '15/08/2015');
      await oke(tester);
      expect(find.text('15 Agustus 2015'), findsOneWidget);
    });

    for (final (lebar, skala) in const [(320.0, 1.0), (360.0, 1.3), (320.0, 2.0)]) {
      testWidgets('label dan pesan galatnya utuh di layar ${lebar.toInt()} skala $skala', (tester) async {
        _pakaiTemaPortal();
        await buka(tester, lebar: lebar, skala: skala);
        await tester.enterText(isian, '15/08/2020');
        await oke(tester);
        expect(tester.takeException(), isNull);
        for (final teks in ['Tanggal lahir (hh/bb/tttt)', 'Tahun lahir harus 1947 sampai 2015.']) {
          expect(paragraf(tester, find.text(teks)).didExceedMaxLines, isFalse, reason: teks);
        }
      });
    }
  });

  group('tanda isian yang salah', () {
    testWidgets('hanya sesudah simpan ditolak; membetulkan satu isian menghapus tandanya, merusaknya lagi memunculkannya', (tester) async {
      await _pasang(tester, pengguna: penggunaLengkap(tanggalLahir: '', jenisKelamin: '', jenjang: Kontrak.jenjangGapYear));
      await _isi(tester, 'profil-sekolah', '');
      expect(find.text('Asal sekolah wajib diisi.'), findsNothing, reason: 'belum pernah menyimpan');
      await _simpan(tester);
      await _adaPesan(tester, ['Asal sekolah wajib diisi.', 'Tanggal lahir wajib diisi.', 'Pilih jenis kelamin.']);

      await _isi(tester, 'profil-sekolah', 'S');
      expect(find.text('Asal sekolah wajib diisi.'), findsNothing);
      await _isi(tester, 'profil-sekolah', '');
      expect(find.text('Asal sekolah wajib diisi.'), findsOneWidget);
      await _ketuk(tester, _kunci('profil-jenis-kelamin-${Kontrak.jenisKelaminPerempuan}'));
      expect(find.text('Pilih jenis kelamin.'), findsNothing);
      expect(find.text('Tanggal lahir wajib diisi.'), findsOneWidget, reason: 'isian lain tetap ditandai');
    });

    testWidgets('pembaca layar mendengar galat sekali saat simpan ditolak, tidak di setiap ketikan', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(supportsAnnounce: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await _pasang(tester, pengguna: penggunaLengkap(jenisKelamin: ''));
      await _isi(tester, 'profil-instagram', 'akun.baru');
      expect(tester.takeAnnouncements(), isEmpty);
      await _simpan(tester);
      expect(tester.takeAnnouncements(), hasLength(1));
      await _isi(tester, 'profil-instagram', 'akun.baru.lagi');
      await _isi(tester, 'profil-alamat', 'Jalan Contoh Nomor 9');
      expect(tester.takeAnnouncements(), isEmpty);
    });
  });

  group('foto profil', () {
    testWidgets('kartu memuat foto tersimpan: kosong berarti Unggah, ada berarti Ganti', (tester) async {
      final a = await _pasang(tester, pengguna: penggunaLengkap(adaFoto: false), fotoAkun: fotoAkunKosong);
      expect(find.text('Unggah foto'), findsOneWidget);
      expect(a.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkun), hasLength(1));
      await _pasang(tester);
      expect(_kunci('pratinjau-foto-akun'), findsOneWidget);
      expect(find.text('Ganti foto'), findsOneWidget);
    });

    testWidgets('foto lama yang belum tercatat di profil dikirim setelah dokumennya tersimpan', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap(adaFoto: false));
      var urutanSaatFoto = const <String>[];
      final tahan = h.fungsi.tahan(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkunSimpan);
      await tester.ensureVisible(_kunci('tombol-simpan-profil'));
      await tester.pumpAndSettle();
      await tester.tap(_kunci('tombol-simpan-profil'));
      await tester.pump();
      await tester.pump();
      urutanSaatFoto = [...h.repo.urutan];
      expect(h.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkunSimpan), hasLength(1));
      expect(urutanSaatFoto, ['dokumen']);
      tahan.complete({'disinkron': 0});
      await tester.pumpAndSettle();
      expect(find.text('Profil tersimpan.'), findsOneWidget);
    });

    testWidgets('foto gagal terunggah: data tetap tersimpan dan pesannya menyebut itu', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap(adaFoto: false), lokasi: Rute.profilKe(_form));
      h.fungsi.aturGalat(Kontrak.callableAmbilFoto, GalatBimbel(kode: 'invalid-argument', pesan: pesanFotoProfilBesar), aksi: Kontrak.aksiAmbilFotoAkunSimpan);
      await _simpan(tester);
      expect(h.repo.disimpan, hasLength(1));
      expect(_kunci('foto-akun-gagal-kirim'), findsOneWidget);
      expect(find.text('Data profil sudah tersimpan, tetapi foto belum terkirim.'), findsOneWidget);
      expect(find.text(pesanFotoProfilBesar), findsOneWidget);
      // Ditolak server: tidak diulang, dan foto yang sama tidak ditawarkan lagi.
      expect(_kirimanFoto(h), hasLength(1));
      expect(_kunci('tombol-kirim-ulang-foto'), findsNothing);
      expect(_laporan(h).single, containsPair('kode', 'invalid-argument'));
      // Belum berhasil seluruhnya: tetap di Profil.
      expect(_lokasi(h.router), '/profil');
    });

    testWidgets('koneksi putus lalu pulih: foto dikirim ulang otomatis tanpa laporan', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap(adaFoto: false));
      var ke = 0;
      h.fungsi.aturDengan(Kontrak.callableAmbilFoto, (_) => ++ke < 3 ? throw _putus : {'disinkron': 0}, aksi: Kontrak.aksiAmbilFotoAkunSimpan);
      await _ketukSimpan(tester);
      expect(find.text('Koneksi terputus. Mengirim ulang foto (2 dari 3).'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text('Koneksi terputus. Mengirim ulang foto (3 dari 3).'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(_kirimanFoto(h), hasLength(3));
      expect(h.repo.disimpan, hasLength(1));
      expect(find.text('Profil tersimpan.'), findsOneWidget);
      expect(_kunci('foto-akun-mengirim-ulang'), findsNothing);
      expect(_kunci('foto-akun-gagal-kirim'), findsNothing);
      expect(_laporan(h), isEmpty);
    });

    testWidgets('gagal 3 kali: pesan menetap dan terlihat, dilaporkan sekali; Kirim ulang foto hanya mengirim foto', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap(adaFoto: false), lokasi: _form);
      await tester.tap(find.text('Buka profil'));
      await tester.pumpAndSettle();
      h.fungsi.aturGalat(Kontrak.callableAmbilFoto, _putus, aksi: Kontrak.aksiAmbilFotoAkunSimpan);
      await _simpanSampaiGagal(tester);
      expect(_kirimanFoto(h), hasLength(3));
      expect(_laporan(h).single, allOf(containsPair('tahap', 'kirim'), containsPair('kode', 'unavailable'), containsPair('percobaan', 3)));
      await tester.pump(const Duration(seconds: 30));
      final tombol = _kunci('tombol-kirim-ulang-foto');
      expect(tombol.hitTestable(), findsOneWidget, reason: 'digulir ke kolom foto dan tidak hilang sendiri');
      expect(find.textContaining('Wi-Fi atau data seluler'), findsOneWidget);
      expect(_lokasi(h.router), '/profil');

      h.fungsi.atur(Kontrak.callableAmbilFoto, {'disinkron': 0}, aksi: Kontrak.aksiAmbilFotoAkunSimpan);
      await tester.tap(tombol);
      await tester.pumpAndSettle();
      expect(_kirimanFoto(h), hasLength(4));
      expect(h.repo.disimpan, hasLength(1), reason: 'isian profil tidak dikirim lagi');
      expect(find.text('Formulir palsu'), findsOneWidget, reason: 'selesai: kembali ke formulir');
    });

    testWidgets('isian diubah sesudah gagal: kirim ulang berhasil tetapi perubahan tidak terbuang', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap(adaFoto: false), lokasi: Rute.profilKe(_form));
      h.fungsi.aturGalat(Kontrak.callableAmbilFoto, _putus, aksi: Kontrak.aksiAmbilFotoAkunSimpan);
      await _simpanSampaiGagal(tester);
      await _isi(tester, 'profil-instagram', 'akun.baru');
      h.fungsi.atur(Kontrak.callableAmbilFoto, {'disinkron': 0}, aksi: Kontrak.aksiAmbilFotoAkunSimpan);
      await _ketuk(tester, _kunci('tombol-kirim-ulang-foto'));
      expect(_lokasi(h.router), '/profil');
      expect(_kunci('foto-akun-gagal-kirim'), findsNothing);
      expect(find.text('Foto terkirim. Simpan lagi untuk menyimpan perubahan isianmu.'), findsOneWidget);
      await _simpan(tester);
      expect(h.repo.disimpan.last.profil.instagram, 'akun.baru');
      expect(_kirimanFoto(h), hasLength(4), reason: 'foto yang sudah terkirim tidak dikirim lagi');
    });

    testWidgets('halaman ditinggalkan saat menunggu kiriman ulang: tidak mengirim lagi', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap(adaFoto: false));
      h.fungsi.aturGalat(Kontrak.callableAmbilFoto, _putus, aksi: Kontrak.aksiAmbilFotoAkunSimpan);
      await _ketukSimpan(tester);
      expect(_kirimanFoto(h), hasLength(1));
      h.router.go('/beranda');
      // Animasi pindah halaman selesai sebelum jeda 2 detik habis.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(_kirimanFoto(h), hasLength(1));
      expect(_laporan(h).single, containsPair('percobaan', 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('kotak gagal kirim muat di layar kecil dengan teks besar', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap(adaFoto: false), lebar: 320, tinggi: 568, skala: 2);
      h.fungsi.aturGalat(Kontrak.callableAmbilFoto, _putus, aksi: Kontrak.aksiAmbilFotoAkunSimpan);
      await _simpanSampaiGagal(tester);
      expect(_kunci('tombol-kirim-ulang-foto'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('dokumen gagal tersimpan: foto tidak dikirim', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap(adaFoto: false));
      h.repo.galat = const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
      await _simpan(tester);
      expect(h.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkunSimpan), isEmpty);
      expect(find.text('Profil belum tersimpan. ${GalatBimbel.pesanTakTerjangkau}'), findsOneWidget);
    });
  });

  group('koneksi lambat: simpanan belum dijawab server', () {
    final spanduk = find.text('Koneksi lambat atau terputus. Profilmu tersimpan sendiri begitu tersambung. Jangan tutup tab ini.');
    bool tombolAktif(WidgetTester tester) => tester.widget<FilledButton>(_kunci('tombol-simpan-profil')).onPressed != null;

    testWidgets('akun baru: diberi tahu selama menunggu; begitu sampai, foto terkirim dan selesai sendiri', (tester) async {
      final aliran = StreamController<Pengguna?>()..add(null);
      addTearDown(aliran.close);
      final h = await _pasang(tester, aliranPengguna: aliran.stream, lokasi: Rute.lengkapiProfil);
      await _isiAkunBaru(tester);
      final server = await _tunda(tester, h);
      // Salinan di perangkat langsung terbaca, sebelum dokumennya sampai di server.
      aliran.add(h.repo.disimpan.single.profil);
      await tester.pump(const Duration(seconds: 30));
      await tester.pump();
      expect(spanduk.hitTestable(), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(tombolAktif(tester), isFalse);
      expect(_kirimanFoto(h), isEmpty);

      server.complete();
      await tester.pumpAndSettle();
      expect(_kirimanFoto(h), hasLength(1));
      expect(h.repo.disimpan, hasLength(1));
      expect(find.text('Profil tersimpan.'), findsOneWidget);
      expect(spanduk, findsNothing);
      expect(tombolAktif(tester), isTrue);
    });

    testWidgets('akhirnya ditolak: sebabnya tampil, foto tidak dikirim, dan simpan lagi tetap membuat dokumennya', (tester) async {
      final aliran = StreamController<Pengguna?>()..add(null);
      addTearDown(aliran.close);
      final h = await _pasang(tester, aliranPengguna: aliran.stream, lokasi: Rute.lengkapiProfil);
      await _isiAkunBaru(tester);
      final server = await _tunda(tester, h);
      aliran.add(h.repo.disimpan.single.profil);
      await tester.pump();
      server.completeError(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      aliran.add(null);
      await tester.pumpAndSettle();
      expect(find.text('Profil belum tersimpan. ${GalatBimbel.pesanPerKode['permission-denied']}'), findsOneWidget);
      expect(spanduk, findsNothing);
      expect(_kirimanFoto(h), isEmpty);

      h.repo.server = null;
      await _simpan(tester);
      expect([for (final s in h.repo.disimpan) s.baru], [true, true]);
      expect(_kirimanFoto(h), hasLength(1));
    });

    testWidgets('keluar halaman selagi menunggu: tidak bertanya, dan hasilnya tetap dikabarkan', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap());
      await _isi(tester, 'profil-instagram', 'akun.baru');
      final server = await _tunda(tester, h);
      await _kembali(tester);
      expect(find.text('Buang perubahan?'), findsNothing);
      expect(_lokasi(h.router), '/beranda');
      server.complete();
      await tester.pumpAndSettle();
      expect(find.text('Profil tersimpan.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('foto baru ikut diserahkan: keluar halaman tidak bertanya, dan fotonya tetap terkirim', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap());
      await _isi(tester, 'profil-instagram', 'akun.baru');
      await _pilihFoto(tester);
      final server = await _tunda(tester, h);
      await _kembali(tester);
      expect(find.text('Buang perubahan?'), findsNothing);
      expect(_lokasi(h.router), '/beranda');
      server.complete();
      await tester.pumpAndSettle();
      expect(_kirimanFoto(h), hasLength(1));
      expect(find.text('Profil tersimpan.'), findsOneWidget);
    });

    testWidgets('foto gagal terkirim sesudah halamannya ditinggalkan: pesannya menetap', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap());
      await _isi(tester, 'profil-instagram', 'akun.baru');
      await _pilihFoto(tester);
      final server = await _tunda(tester, h);
      h.fungsi.aturGalat(Kontrak.callableAmbilFoto, GalatBimbel(kode: 'invalid-argument', pesan: pesanFotoProfilBesar), aksi: Kontrak.aksiAmbilFotoAkunSimpan);
      await _kembali(tester);
      server.complete();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 5));
      await tester.pumpAndSettle();
      expect(find.text('Data profil tersimpan, tetapi foto belum terkirim. $pesanFotoProfilBesar'), findsOneWidget);
    });

    testWidgets('isian diubah lagi selagi menunggu: keluar tetap bertanya', (tester) async {
      for (final foto in [true, false]) {
        final h = await _pasang(tester, pengguna: penggunaLengkap());
        await _isi(tester, 'profil-instagram', 'akun.baru');
        if (foto) await _pilihFoto(tester);
        final server = await _tunda(tester, h);
        await tester.enterText(_kunci('profil-alamat'), 'Jalan Contoh Nomor 2');
        await tester.pump();
        await _kembali(tester);
        expect(find.text('Buang perubahan?'), findsOneWidget, reason: 'foto: $foto');
        server.complete();
        await tester.pump();
      }
    });

    testWidgets('dibuka dari formulir pendaftaran lalu ditinggalkan: formulirnya memuat ulang foto yang baru terkirim', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap(adaFoto: false), fotoAkun: fotoAkunKosong, lokasi: _form);
      expect(find.text('Tanpa foto'), findsOneWidget);
      await _ketuk(tester, find.text('Buka profil'));
      await _pilihFoto(tester);
      final server = await _tunda(tester, h);
      await _kembali(tester);
      h.fungsi.atur(Kontrak.callableAmbilFoto, fotoAkunAda, aksi: Kontrak.aksiAmbilFotoAkun);
      expect(find.text('Tanpa foto'), findsOneWidget);
      server.complete();
      await tester.pumpAndSettle();
      expect(_kirimanFoto(h), hasLength(1));
      expect(find.text('Ada foto'), findsOneWidget);
    });

    testWidgets('ditolak sesudah halamannya ditinggalkan: pesannya menetap, dan isiannya pulih saat Profil dibuka lagi', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaLengkap());
      await _isi(tester, 'profil-instagram', 'akun.baru');
      final server = await _tunda(tester, h);
      await _kembali(tester);
      server.completeError(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 5));
      await tester.pumpAndSettle();
      expect(find.text('Profil belum tersimpan. ${GalatBimbel.pesanPerKode['permission-denied']}'), findsOneWidget);
      h.router.go('/profil');
      await tester.pumpAndSettle();
      expect(_teksKolom(tester, 'profil-instagram'), 'akun.baru');
      expect(find.text(_dipulihkan), findsOneWidget);
    });

    testWidgets('isian diubah selagi menunggu: sesudah sampai, diminta simpan lagi tanpa menyebut foto yang tidak ada', (tester) async {
      final h = await _pasang(tester, lokasi: Rute.profilKe(_form));
      await _isi(tester, 'profil-instagram', 'akun.baru');
      final server = await _tunda(tester, h);
      await tester.enterText(_kunci('profil-alamat'), 'Jalan Contoh Nomor 2');
      server.complete();
      await tester.pumpAndSettle();
      expect(find.text('Profil tersimpan. Simpan lagi untuk menyimpan perubahan isianmu.'), findsOneWidget);
      expect(_lokasi(h.router), '/profil');
      expect(_teksKolom(tester, 'profil-alamat'), 'Jalan Contoh Nomor 2');
    });

    for (final lama in const [Duration(seconds: 3), Duration(seconds: 40)]) {
      testWidgets('halaman tertutup sebelum server menjawab (${lama.inSeconds} detik): fotonya tetap terkirim', (tester) async {
        final h = await _pasang(tester, pengguna: penggunaLengkap(adaFoto: false));
        h.fungsi.atur(Kontrak.callableAmbilFoto, {'disinkron': 0}, aksi: Kontrak.aksiAmbilFotoAkunSimpan);
        final server = h.repo.server = Completer<void>();
        await _ketukSimpan(tester);
        h.router.go('/beranda');
        await _tungguPindah(tester);
        expect(find.byType(FormProfil), findsNothing);
        await tester.pump(lama);
        await tester.pump();
        expect(_kirimanFoto(h), isEmpty);
        server.complete();
        await tester.pumpAndSettle();
        expect(_kirimanFoto(h), hasLength(1));
        expect(find.text('Profil tersimpan.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('halaman dimuat ulang sebelum disimpan', () {
    testWidgets('akun baru: semua isian pulih, kecuali foto dan persetujuan', (tester) async {
      final draf = PenyimpanDrafMemori();
      await _pasang(tester, aliranPengguna: Stream.value(null), lokasi: Rute.lengkapiProfil, draf: draf);
      await _isiAkunBaru(tester);
      await _ketuk(tester, _kunci('profil-tambah-minat'));
      await _isi(tester, 'profil-minat-jurusan-1', 'Farmasi');
      await _pilihFoto(tester);
      expect(draf.isi.keys, ['draf-profil/$uidSaya']);
      expect(draf.isi.values.single, isNot(contains(base64Encode(pngKecil))));

      final lama = _muatUlang(draf);
      final h = await _pasang(tester, aliranPengguna: Stream.value(null), lokasi: Rute.lengkapiProfil, draf: lama);
      expect(find.text('$_dipulihkan Foto perlu dipilih lagi.'), findsOneWidget);
      expect(tester.widget<KolomFotoProfil>(find.byType(KolomFotoProfil)).pilihan, isNull);
      expect(tester.widget<CheckboxListTile>(_kunci('profil-setuju-data')).value, isFalse);
      expect(_teksKolom(tester, 'profil-minat-jurusan-1'), 'Farmasi');

      h.fungsi.atur(Kontrak.callableAmbilFoto, {'disinkron': 0}, aksi: Kontrak.aksiAmbilFotoAkunSimpan);
      await _ketuk(tester, find.byTooltip('Hapus pilihan 2'));
      await _ketuk(tester, _kunci('profil-setuju-data'));
      await _simpan(tester);
      expect(h.repo.disimpan.single.profil.keSimpan(), {
        ...penggunaLengkap().keSimpan(),
        'setujuWali': false,
        'minat': [
          {'kampus': 'Universitas Airlangga', 'jurusan': 'Kedokteran'},
        ],
      });
      expect(lama.isi, isEmpty, reason: 'sudah tersimpan');
      expect(find.textContaining(_dipulihkan), findsNothing);
    });

    testWidgets('foto yang hilang diminta sampai dipilih lagi', (tester) async {
      for (final alamat in [null, 'Jalan Contoh Nomor 2']) {
        final draf = PenyimpanDrafMemori();
        await _pasang(tester, pengguna: penggunaLengkap(), draf: draf);
        await _pilihFoto(tester);
        if (alamat != null) await _isi(tester, 'profil-alamat', alamat);
        await _pasang(tester, pengguna: penggunaLengkap(), draf: _muatUlang(draf));
        expect(find.text('$_dipulihkan Foto perlu dipilih lagi.'), findsOneWidget);
        await _pilihFoto(tester);
        expect(find.textContaining('Foto perlu dipilih lagi'), findsNothing);
        expect(find.text(_dipulihkan), alamat == null ? findsNothing : findsOneWidget);
      }
    });

    testWidgets('profil lama: perubahannya pulih, tanpa menyebut foto, dan keluar halaman tetap bertanya', (tester) async {
      final draf = PenyimpanDrafMemori();
      await _pasang(tester, pengguna: penggunaLengkap(), draf: draf);
      expect(draf.isi, isEmpty, reason: 'belum ada yang diubah');
      await _isi(tester, 'profil-alamat', 'Jalan Contoh Nomor 2');
      final h = await _pasang(tester, pengguna: penggunaLengkap(), draf: _muatUlang(draf));
      expect(_teksKolom(tester, 'profil-alamat'), 'Jalan Contoh Nomor 2');
      expect(find.text(_dipulihkan), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsOneWidget);
      expect(_lokasi(h.router), '/profil');
    });

    testWidgets('baru persetujuan yang dicentang: tidak ada yang dipulihkan, jadi tidak ada keterangannya', (tester) async {
      final draf = PenyimpanDrafMemori();
      await _pasang(tester, pengguna: penggunaLengkap(tanpaIsi: true), draf: draf);
      await _ketuk(tester, _kunci('profil-setuju-data'));
      await _pasang(tester, pengguna: penggunaLengkap(tanpaIsi: true), draf: _muatUlang(draf));
      expect(find.textContaining(_dipulihkan), findsNothing);
      expect(tester.widget<CheckboxListTile>(_kunci('profil-setuju-data')).value, isFalse);
    });

    testWidgets('profil sudah diganti di tempat lain: draf lama diabaikan dan dibuang', (tester) async {
      final draf = PenyimpanDrafMemori();
      await _pasang(tester, pengguna: penggunaLengkap(), draf: draf);
      await _isi(tester, 'profil-alamat', 'Jalan Contoh Nomor 2');
      final lama = _muatUlang(draf);
      await _pasang(tester, pengguna: penggunaLengkap(noHp: '081299990000'), draf: lama);
      expect(_teksKolom(tester, 'profil-alamat'), 'Jalan Contoh Nomor 1');
      expect(find.textContaining(_dipulihkan), findsNothing);
      expect(lama.isi, isEmpty);
    });

    testWidgets('diubah lagi sesudah pernah disimpan: drafnya tetap cocok dengan profil yang tersimpan', (tester) async {
      final draf = PenyimpanDrafMemori();
      final belumSetuju = Pengguna.dariMap(uidSaya, {...penggunaLengkap().keSimpan(), 'versiPersetujuan': '2025-01-01', 'adaFoto': true});
      final h = await _pasang(tester, pengguna: belumSetuju, draf: draf);
      await _ketuk(tester, _kunci('profil-setuju-data'));
      await _simpan(tester);
      expect(draf.isi, isEmpty);
      await _isi(tester, 'profil-instagram', 'akun.baru');
      final tersimpan = Pengguna.dariMap(uidSaya, {...h.repo.disimpan.single.profil.keSimpan(), 'adaFoto': true});
      await _pasang(tester, pengguna: tersimpan, draf: _muatUlang(draf));
      expect(_teksKolom(tester, 'profil-instagram'), 'akun.baru');
    });

    testWidgets('perubahan dibuang atau dikembalikan sendiri: tidak ada draf yang tertinggal', (tester) async {
      final draf = PenyimpanDrafMemori();
      await _pasang(tester, pengguna: penggunaLengkap(), draf: draf);
      await _isi(tester, 'profil-instagram', 'akun.baru');
      expect(draf.isi, hasLength(1));
      await _isi(tester, 'profil-instagram', 'rani.contoh');
      expect(draf.isi, isEmpty);

      await _isi(tester, 'profil-instagram', 'akun.baru');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Buang'));
      await tester.pumpAndSettle();
      expect(draf.isi, isEmpty);
    });

    testWidgets('simpanan yang belum dijawab server: drafnya tetap ada sampai pasti tersimpan', (tester) async {
      final draf = PenyimpanDrafMemori();
      final h = await _pasang(tester, pengguna: penggunaLengkap(), draf: draf);
      await _isi(tester, 'profil-instagram', 'akun.baru');
      final server = h.repo.server = Completer<void>();
      await _ketukSimpan(tester);
      await tester.pump(batasTulis);
      await tester.pump();
      expect(draf.isi, hasLength(1));
      server.complete();
      await tester.pumpAndSettle();
      expect(draf.isi, isEmpty);
    });

    for (final (tunggu, keterangan) in const [(Duration(seconds: 3), 'baru dikirim'), (batasTulis, 'tertunda')]) {
      testWidgets('halaman ditinggalkan selagi simpanannya $keterangan: drafnya dibuang sesudah tersimpan, bukan saat ditutup', (tester) async {
        final draf = PenyimpanDrafMemori();
        final h = await _pasang(tester, pengguna: penggunaLengkap(), draf: draf);
        await _isi(tester, 'profil-nohp', '081299990000');
        final server = h.repo.server = Completer<void>();
        await _ketukSimpan(tester);
        await tester.pump(tunggu);
        h.router.go('/beranda');
        await _tungguPindah(tester);
        expect(find.byType(FormProfil), findsNothing);
        final dimuatUlang = _muatUlang(draf);
        server.complete();
        await tester.pumpAndSettle();
        expect(draf.isi, isEmpty);

        // Tabnya dimuat ulang sebelum server menjawab: tulisannya hilang, jadi profilnya masih yang lama.
        await _pasang(tester, pengguna: penggunaLengkap(), draf: dimuatUlang);
        expect(_teksKolom(tester, 'profil-nohp'), '081299990000');
        expect(find.text(_dipulihkan), findsOneWidget);
      });
    }

    testWidgets('Profil dibuka lagi selagi simpanannya tertunda: drafnya tidak dibuang, dan suntingan yang baru punya drafnya sendiri', (tester) async {
      final aliran = StreamController<Pengguna?>()..add(penggunaLengkap());
      addTearDown(aliran.close);
      final draf = PenyimpanDrafMemori();
      final h = await _pasang(tester, aliranPengguna: aliran.stream, draf: draf);
      await _isi(tester, 'profil-instagram', 'akun.baru');
      final server = await _tunda(tester, h);
      final semula = Map.of(draf.isi);
      // Salinan di perangkat langsung terbaca, sebelum sampai di server.
      aliran.add(_yangTersimpan(h));
      await _kembali(tester);
      for (var i = 0; i < 2; i++) {
        h.router.go('/profil');
        await tester.pumpAndSettle();
        expect(_teksKolom(tester, 'profil-instagram'), 'akun.baru');
        expect(find.text(_dipulihkan), findsNothing, reason: 'isiannya sudah sama');
        expect(draf.isi, semula, reason: 'kunjungan ke-${i + 1}');
        if (i == 0) await _kembali(tester);
      }

      await _isi(tester, 'profil-alamat', 'Jalan Contoh Nomor 2');
      server.complete();
      await tester.pumpAndSettle();
      await _pasang(tester, pengguna: _yangTersimpan(h), draf: _muatUlang(draf));
      expect(_teksKolom(tester, 'profil-alamat'), 'Jalan Contoh Nomor 2');
      expect(find.text(_dipulihkan), findsOneWidget);
    });

    testWidgets('isian diubah selagi menyimpan, atau fotonya gagal terkirim: drafnya mengikuti profil yang baru tersimpan', (tester) async {
      final draf = PenyimpanDrafMemori();
      final h = await _pasang(tester, pengguna: penggunaLengkap(), draf: draf);
      await _isi(tester, 'profil-instagram', 'akun.baru');
      final server = await _tunda(tester, h);
      await tester.enterText(_kunci('profil-alamat'), 'Jalan Contoh Nomor 2');
      server.complete();
      await tester.pumpAndSettle();
      final lagi = await _pasang(tester, pengguna: _yangTersimpan(h), draf: _muatUlang(draf));
      expect(_teksKolom(tester, 'profil-alamat'), 'Jalan Contoh Nomor 2');
      expect(_teksKolom(tester, 'profil-instagram'), 'akun.baru');

      final drafFoto = PenyimpanDrafMemori();
      final g = await _pasang(tester, pengguna: _yangTersimpan(h), draf: drafFoto);
      await _pilihFoto(tester);
      g.fungsi.aturGalat(Kontrak.callableAmbilFoto, GalatBimbel(kode: 'invalid-argument', pesan: pesanFotoProfilBesar), aksi: Kontrak.aksiAmbilFotoAkunSimpan);
      await _isi(tester, 'profil-instagram', 'akun.ketiga');
      await _simpan(tester);
      await _pasang(tester, pengguna: _yangTersimpan(g), draf: _muatUlang(drafFoto));
      expect(find.text('$_dipulihkan Foto perlu dipilih lagi.'), findsOneWidget);
      expect(lagi.repo.disimpan, isEmpty);
    });

    testWidgets('draf dari versi portal lain yang bentuknya tidak dikenal: dilewati tanpa merusak formulir', (tester) async {
      final draf = PenyimpanDrafMemori();
      await _pasang(tester, pengguna: penggunaLengkap(), draf: draf);
      await _isi(tester, 'profil-alamat', 'Jalan Contoh Nomor 2');
      final isi = jsonDecode(draf.isi.values.single) as Map<String, dynamic>;
      final asing = {
        for (final MapEntry(:key, :value) in isi.entries) key: const ['dasar', 't', 'alamat'].contains(key) ? value : 7,
      };
      await _pasang(tester, pengguna: penggunaLengkap(), draf: PenyimpanDrafMemori({draf.isi.keys.single: jsonEncode(asing)}));
      expect(tester.takeException(), isNull);
      expect(_teksKolom(tester, 'profil-alamat'), 'Jalan Contoh Nomor 2');
      expect(_teksKolom(tester, 'profil-nama'), 'Rani Contoh');
      expect(_teksKolom(tester, 'profil-minat-jurusan-0'), 'Teknik Contoh');
    });
  });

  group('kembali ke formulir (query ke)', () {
    testWidgets('dibuka dari formulir: simpan berhasil menutup Profil dan kembali ke formulir', (tester) async {
      final h = await _pasang(tester, lokasi: _form);
      await _ketuk(tester, find.text('Buka profil'));
      expect(_lokasi(h.router), '/profil');
      expect(find.text('Kembali ke formulir'), findsOneWidget);
      await _isi(tester, 'profil-alamat', 'Jalan Contoh Nomor 2, Kota Contoh');
      await _simpan(tester);
      expect(h.repo.disimpan.single.profil.alamat, 'Jalan Contoh Nomor 2, Kota Contoh');
      expect(_lokasi(h.router), _form);
      expect(find.text('Formulir palsu'), findsOneWidget);
      expect(find.text('Profil tersimpan.'), findsOneWidget);
    });

    testWidgets('tersimpan selagi tertutup halaman lain: halaman itu tetap terbuka, lalu Kembali menuju formulir (A-227)', (tester) async {
      final h = await _pasang(tester, lokasi: _form);
      await _ketuk(tester, find.text('Buka profil'));
      final server = await _tunda(tester, h);
      unawaited(h.router.push<void>('/data-saya'));
      await tester.pumpAndSettle();
      server.complete();
      await tester.pumpAndSettle();
      expect(h.router.state.uri.path, '/data-saya');
      h.router.pop();
      await tester.pumpAndSettle();
      expect(h.router.state.uri.path, _form);
      expect(find.text('Formulir palsu'), findsOneWidget);
    });

    testWidgets('Kembali ke formulir tanpa menyimpan menutup Profil', (tester) async {
      final h = await _pasang(tester, lokasi: _form);
      await _ketuk(tester, find.text('Buka profil'));
      await _ketuk(tester, find.text('Kembali ke formulir'));
      expect(_lokasi(h.router), _form);
      expect(h.repo.disimpan, isEmpty);
    });

    testWidgets('dibuka langsung lewat tautan (tanpa riwayat): Kembali ke formulir dan simpan membuka tujuan ke', (tester) async {
      final a = await _pasang(tester, lokasi: Rute.profilKe(_form));
      await _ketuk(tester, find.text('Kembali ke formulir'));
      expect(_lokasi(a.router), _form);

      final b = await _pasang(tester, lokasi: Rute.profilKe(_form));
      await _simpan(tester);
      expect(_lokasi(b.router), _form);
    });

    testWidgets('datang dari formulir: kolom yang tidak sah langsung ditandai', (tester) async {
      await _pasang(tester, pengguna: penggunaLengkap(noHp: '0812-345'), lokasi: Rute.profilKe(_form));
      await tester.pumpAndSettle();
      await _adaPesan(tester, ['Nomor tidak valid. Contoh: 081234567890, atau +6591234567 untuk luar negeri.']);
    });

    for (final ke in ['https://contoh.example/form', '//contoh.example', r'/\contoh.example', 'program/p1', '/masuk', '/${'a' * 600}']) {
      testWidgets('ke tidak aman diabaikan: "${ke.length > 40 ? '${ke.substring(0, 40)}...' : ke}"', (tester) async {
        final h = await _pasang(tester, lokasi: '/profil?ke=${Uri.encodeQueryComponent(ke)}');
        expect(find.text('Kembali ke formulir'), findsNothing);
        await _simpan(tester);
        expect(h.repo.disimpan, hasLength(1));
        expect(_lokasi(h.router), '/profil');
        // Tombol kembali di bilah atas juga tidak memakai tujuan itu.
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(h.router.state.uri.path, '/beranda');
      });
    }
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('profil ${lebar.toInt()}x${tinggi.toInt()} skala $skala tanpa overflow', (tester) async {
          // Di bawah umur dan datang dari formulir: semua potongan tampil.
          await _pasang(tester, pengguna: penggunaLengkap(tanggalLahir: '2010-05-17'), lebar: lebar, tinggi: tinggi, skala: skala, lokasi: Rute.profilKe(_form));
          // Telusuri seluruh halaman profil bertahap sampai versi portal di paling bawah.
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Kembali ke formulir',
            'rani@contoh.id',
            'Foto profil',
            'Ganti foto',
            'Nama lengkap',
            'Domisili',
            'Status pendidikan',
            'Asal sekolah',
            'Minat jurusan dan kampus',
            teksIzinWaliProfil,
            'Simpan perubahan',
            'Data saya',
            'Keluar',
            'Hapus akun dan data saya',
            'Versi portal',
          ]));
        });
      }
    }
  });
}
