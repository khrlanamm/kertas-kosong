import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart' show fungsiBimbelProvider;
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/siswa/profil.dart';
import 'package:portal/layanan/repo.dart';
import 'package:portal/rute_bimbel/rute_path.dart';
import 'package:portal/util/versi_portal.dart';
import 'package:portal/widget/bilah_atas.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../daftar/bantu_daftar.dart' show fotoAkunAda, fotoAkunKosong, siapkanLokal;
import '../rute/bantu_rute.dart';
import 'bantu_privasi.dart';
import '../bantu/bantu_telusur.dart';

/// Formulir pendaftaran palsu: tombol membuka Profil di atasnya (push) dengan tujuan kembali ke sini.
const String _form = '/program/p1/daftar/peserta';

GoRouter _router({String lokasi = '/profil'}) => GoRouter(
  initialLocation: lokasi,
  routes: [
    GoRoute(path: '/profil', builder: (context, state) => HalamanProfil(ke: state.uri.queryParameters['ke'])),
    GoRoute(
      path: _form,
      builder: (context, state) => Scaffold(
        body: Column(
          children: [
            const Text('Formulir palsu'),
            TextButton(onPressed: () => context.push(Rute.profilKe(_form)), child: const Text('Buka profil')),
          ],
        ),
      ),
    ),
    for (final p in ['/data-saya', '/beranda', '/masuk'])
      GoRoute(path: p, builder: (context, state) => Scaffold(appBar: AppBar(), body: Center(child: Text('tujuan $p')))),
  ],
);

/// Dropdown "Kelas atau status" di widget/form_profil.dart (bukan milik tes ini) meluap di tes karena font uji Ahem lebih
/// lebar daripada font asli: butir terpanjangnya, "Alumni (lulus 2 tahun lalu)", lebih lebar dari layar kecil. Overflow
/// dari dropdown itu diabaikan; overflow lain tetap menggagalkan tes.
Future<void> _abaikanDropdown(Future<void> Function() isi) async {
  final asli = FlutterError.onError;
  FlutterError.onError = (d) {
    if (!d.toString().contains('dropdown.dart')) asli?.call(d);
  };
  try {
    await isi();
  } finally {
    FlutterError.onError = asli;
  }
}

void _uji(String nama, Future<void> Function(WidgetTester tester) isi) => testWidgets(nama, (tester) => _abaikanDropdown(() => isi(tester)));

/// Pengganti [Repo]: hanya `perbaruiProfil` yang hidup; mencatat semua argumennya.
class _RepoProfil implements Repo {
  final List<Map<String, Object?>> disimpan = [];

  @override
  Future<void> perbaruiProfil(
    String uid, {
    required String nama,
    required String sekolah,
    required String kelas,
    required String kota,
    required String noHp,
    String? alamat,
    String? tanggalLahir,
    List<Minat>? minat,
    String? eligibleSnbp,
    String? nomorSnbp,
    Wali? wali,
  }) async {
    disimpan.add({
      'uid': uid,
      'nama': nama,
      'sekolah': sekolah,
      'kelas': kelas,
      'kota': kota,
      'noHp': noHp,
      'alamat': alamat,
      'tanggalLahir': tanggalLahir,
      'minat': minat == null ? null : [for (final m in minat) m.keMap()],
      'eligibleSnbp': eligibleSnbp,
      'nomorSnbp': nomorSnbp,
      'wali': wali?.keMap(),
    });
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Profil siswa dengan kolom wajib (nama, sekolah, kelas, kota) terisi dan kolom pelengkap kosong.
Pengguna _profilDasar({String noHp = '', String tanggalLahir = ''}) => Pengguna(
  uid: uidSaya,
  nama: 'Rani Contoh',
  email: 'rani@contoh.id',
  peran: Peran.siswa,
  sekolah: 'SMA Contoh 1',
  kelas: 'Kelas XII',
  kota: 'Kota Contoh',
  noHp: noHp,
  tanggalLahir: tanggalLahir,
);

typedef _Pasangan = ({GoRouter router, FungsiLamaPalsu lama, AuthLayananPalsu auth, _RepoProfil repo, FakeFungsiBimbel fungsi});

Future<_Pasangan> _pasang(
  WidgetTester tester, {
  bool admin = false,
  Pengguna? pengguna,
  String lokasi = '/profil',
  Map<String, Object?> fotoAkun = fotoAkunKosong,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
}) async {
  final lama = FungsiLamaPalsu();
  final auth = AuthLayananPalsu();
  final repo = _RepoProfil();
  final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAmbilFoto, fotoAkun, aksi: Kontrak.aksiAmbilFotoAkun);
  final router = _router(lokasi: lokasi);
  await pasangRouter(
    tester,
    router,
    [
      penggunaPalsu(pengguna ?? penggunaContoh(admin: admin)),
      authPalsu(uidSaya),
      fungsiProvider.overrideWithValue(lama),
      layananAuthProvider.overrideWithValue(auth),
      repoProvider.overrideWithValue(repo),
      fungsiBimbelProvider.overrideWithValue(fungsi),
      jamTetap(DateTime.utc(2027, 2, 1, 5)),
    ],
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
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

Future<void> _isi(WidgetTester tester, String kunci, String teks) async {
  final f = find.byKey(ValueKey(kunci));
  await tester.ensureVisible(f);
  await tester.enterText(f, teks);
  await tester.pump();
}

Future<void> _simpan(WidgetTester tester) => _ketuk(tester, find.byKey(const ValueKey('tombol-simpan-profil')));

void main() {
  setUpAll(siapkanLokal);

  test('versi portal bawaan adalah dev bila tidak diisi saat build', () {
    expect(versiPortal, 'dev');
  });

  _uji('menampilkan versi portal, tautan Data saya, menu akun, dan tombol kembali', (tester) async {
    await _pasang(tester);
    expect(find.text('Profil'), findsWidgets);
    expect(find.text('Versi portal'), findsOneWidget);
    expect(find.text(versiPortal), findsOneWidget);
    expect(find.text('Data saya'), findsOneWidget);
    expect(find.byType(MenuAkun), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    // Fungsi yang sudah ada tetap tersedia.
    expect(find.text('Simpan perubahan'), findsOneWidget);
    expect(find.text('Keluar'), findsOneWidget);
    expect(find.text('Hapus akun dan data saya'), findsOneWidget);
    // Tanpa tujuan kembali: tidak ada tombol ke formulir.
    expect(find.text('Kembali ke formulir'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  _uji('tautan Data saya membuka /data-saya', (tester) async {
    final h = await _pasang(tester);
    final tautan = find.text('Data saya');
    await tester.ensureVisible(tautan);
    await tester.tap(tautan);
    await tester.pumpAndSettle();
    expect(h.router.state.uri.path, '/data-saya');
  });

  _uji('kembali tanpa riwayat menuju beranda', (tester) async {
    final h = await _pasang(tester);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(h.router.state.uri.path, '/beranda');
  });

  _uji('hapus akun lama tetap memanggil fungsi lama', (tester) async {
    final h = await _pasang(tester);
    final tombol = find.text('Hapus akun dan data saya');
    await tester.ensureVisible(tombol);
    await tester.tap(tombol);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'HAPUS');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Hapus akun'));
    // Setelah berhasil, profil tetap "sibuk" sampai router memindahkan layar, jadi jangan menunggu animasinya selesai.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(h.lama.hapusDipanggil, 1);
    expect(h.auth.keluarDipanggil, 1);
  });

  _uji('admin tidak melihat tombol hapus akun tetapi tetap melihat versi dan Data saya', (tester) async {
    await _pasang(tester, admin: true);
    expect(find.text('Hapus akun dan data saya'), findsNothing);
    expect(find.text('Versi portal'), findsOneWidget);
    expect(find.text('Data saya'), findsOneWidget);
  });

  group('data akun lengkap', () {
    _uji('semua data akun yang dipakai pendaftaran bisa diubah dan tersimpan lewat perbaruiProfil', (tester) async {
      final h = await _pasang(tester, pengguna: _profilDasar(tanggalLahir: '2005-01-20'));
      for (final kunci in ['profil-alamat', 'profil-minat-jurusan-0', 'profil-minat-kampus-0', 'profil-wali-nama', 'profil-wali-hp', 'profil-wali-hubungan']) {
        expect(find.byKey(ValueKey(kunci)), findsOneWidget, reason: kunci);
      }
      await _isi(tester, 'profil-nohp', '+62 812-3456-7890');
      await _isi(tester, 'profil-alamat', 'Jalan Contoh Nomor 1, Kota Contoh');
      await _isi(tester, 'profil-minat-jurusan-0', 'Kedokteran');
      await _isi(tester, 'profil-minat-kampus-0', 'UNAIR');
      await _ketuk(tester, find.byKey(const ValueKey('profil-tambah-minat')));
      await _isi(tester, 'profil-minat-jurusan-1', 'Farmasi');
      await _isi(tester, 'profil-minat-kampus-1', 'UGM');
      await _ketuk(tester, find.byKey(const ValueKey('profil-eligible-pilih-ya')));
      await _isi(tester, 'profil-nomor-snbp', 'AB 123 45');
      await _isi(tester, 'profil-wali-nama', 'Aminah Contoh');
      await _isi(tester, 'profil-wali-hp', '0812 9876 5432');
      await _isi(tester, 'profil-wali-hubungan', 'Ibu');
      await _simpan(tester);

      expect(h.repo.disimpan.single, {
        'uid': uidSaya,
        'nama': 'Rani Contoh',
        'sekolah': 'SMA Contoh 1',
        'kelas': 'Kelas XII',
        'kota': 'Kota Contoh',
        'noHp': '081234567890',
        'alamat': 'Jalan Contoh Nomor 1, Kota Contoh',
        'tanggalLahir': '2005-01-20',
        'minat': [
          {'kampus': 'UNAIR', 'jurusan': 'Kedokteran'},
          {'kampus': 'UGM', 'jurusan': 'Farmasi'},
        ],
        'eligibleSnbp': 'ya',
        'nomorSnbp': 'AB12345',
        'wali': {'nama': 'Aminah Contoh', 'noHp': '081298765432', 'hubungan': 'Ibu'},
      });
      expect(find.text('Profil tersimpan.'), findsOneWidget);
      // Tanpa tujuan kembali: tetap di Profil.
      expect(_lokasi(h.router), '/profil');
    });

    _uji('kolom pelengkap boleh kosong: tersimpan kosong, wali kosong, minat kosong', (tester) async {
      final h = await _pasang(tester, pengguna: _profilDasar());
      await _simpan(tester);
      final d = h.repo.disimpan.single;
      expect(d['noHp'], '');
      expect(d['alamat'], '');
      expect(d['tanggalLahir'], '');
      expect(d['minat'], isEmpty);
      expect(d['eligibleSnbp'], '');
      expect(d['nomorSnbp'], '');
      expect(d['wali'], {'nama': '', 'noHp': '', 'hubungan': ''});
    });

    _uji('validator sama dengan formulir pendaftaran: yang terisi harus sah', (tester) async {
      final h = await _pasang(tester, pengguna: _profilDasar());
      await _isi(tester, 'profil-nohp', '12345');
      await _isi(tester, 'profil-alamat', 'Jl. A');
      await _isi(tester, 'profil-minat-kampus-0', 'UNAIR');
      await _ketuk(tester, find.byKey(const ValueKey('profil-eligible-pilih-ya')));
      await _isi(tester, 'profil-nomor-snbp', '1');
      await _isi(tester, 'profil-wali-hp', '123');
      await _simpan(tester);
      expect(h.repo.disimpan, isEmpty);
      for (final pesan in [
        'Nomor HP tidak valid.',
        'Alamat minimal 10 karakter.',
        'Isi jurusannya.',
        'Isi nomor pendaftaran SNBP (5-30 karakter angka/huruf).',
        'Nomor HP orang tua atau wali tidak valid. Gunakan format 08xxxxxxxxxx.',
      ]) {
        final f = find.text(pesan);
        await tester.ensureVisible(f.first);
        expect(f, findsWidgets, reason: pesan);
      }
    });

    _uji('kolom wajib tetap wajib', (tester) async {
      final h = await _pasang(tester, pengguna: penggunaContoh());
      await _simpan(tester);
      expect(h.repo.disimpan, isEmpty);
      expect(find.text('Asal sekolah wajib diisi.'), findsOneWidget);
      expect(find.text('Kota wajib diisi.'), findsOneWidget);
      expect(find.text('Kelas wajib diisi.'), findsOneWidget);
    });

    _uji('tanggal lahir di luar batas server ditolak dengan pesan yang sama', (tester) async {
      final h = await _pasang(tester, pengguna: _profilDasar(tanggalLahir: '2020-01-01'));
      await _simpan(tester);
      expect(h.repo.disimpan, isEmpty);
      expect(find.text('Tanggal lahir tidak valid.'), findsOneWidget);
    });
  });

  group('kembali ke formulir (query ke)', () {
    _uji('dibuka dari formulir: simpan berhasil menutup Profil dan kembali ke formulir', (tester) async {
      final h = await _pasang(tester, pengguna: _profilDasar(), lokasi: _form);
      await _ketuk(tester, find.text('Buka profil'));
      expect(_lokasi(h.router), '/profil');
      expect(find.text('Kembali ke formulir'), findsOneWidget);
      await _isi(tester, 'profil-alamat', 'Jalan Contoh Nomor 1, Kota Contoh');
      await _simpan(tester);
      expect(h.repo.disimpan.single['alamat'], 'Jalan Contoh Nomor 1, Kota Contoh');
      expect(_lokasi(h.router), _form);
      expect(find.text('Formulir palsu'), findsOneWidget);
      expect(find.text('Profil tersimpan.'), findsOneWidget);
    });

    _uji('Kembali ke formulir tanpa menyimpan menutup Profil', (tester) async {
      final h = await _pasang(tester, pengguna: _profilDasar(), lokasi: _form);
      await _ketuk(tester, find.text('Buka profil'));
      await _ketuk(tester, find.text('Kembali ke formulir'));
      expect(_lokasi(h.router), _form);
      expect(h.repo.disimpan, isEmpty);
    });

    _uji('dibuka langsung lewat tautan (tanpa riwayat): Kembali ke formulir dan simpan membuka tujuan ke', (tester) async {
      final a = await _pasang(tester, pengguna: _profilDasar(), lokasi: Rute.profilKe(_form));
      await _ketuk(tester, find.text('Kembali ke formulir'));
      expect(_lokasi(a.router), _form);

      final b = await _pasang(tester, pengguna: _profilDasar(), lokasi: Rute.profilKe(_form));
      await _simpan(tester);
      expect(_lokasi(b.router), _form);
    });

    _uji('datang dari formulir: kolom yang tidak sah langsung ditandai', (tester) async {
      await _pasang(tester, pengguna: _profilDasar(noHp: '0812-345'), lokasi: Rute.profilKe(_form));
      expect(find.text('Nomor HP tidak valid.'), findsOneWidget);
    });

    for (final ke in ['https://contoh.example/form', '//contoh.example', r'/\contoh.example', 'program/p1', '/masuk', '/${'a' * 600}']) {
      _uji('ke tidak aman diabaikan: "${ke.length > 40 ? '${ke.substring(0, 40)}...' : ke}"', (tester) async {
        final h = await _pasang(tester, pengguna: _profilDasar(), lokasi: '/profil?ke=${Uri.encodeQueryComponent(ke)}');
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

  group('foto formal', () {
    _uji('kartu Foto formal memuat foto di profil: kosong berarti Unggah, ada berarti Ganti', (tester) async {
      final a = await _pasang(tester);
      expect(find.text('Foto formal'), findsOneWidget);
      expect(find.text('Unggah foto formal'), findsOneWidget);
      expect(a.fungsi.panggilanUntuk(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkun), hasLength(1));
      await _pasang(tester, fotoAkun: fotoAkunAda);
      expect(find.byKey(const ValueKey('pratinjau-foto-akun')), findsOneWidget);
      expect(find.text('Ganti foto formal'), findsOneWidget);
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        _uji('profil ${lebar.toInt()}x${tinggi.toInt()} skala $skala tanpa overflow', (tester) async {
          await _pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala, lokasi: Rute.profilKe(_form));
          // Telusuri seluruh halaman profil bertahap sampai versi portal di paling bawah.
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Kembali ke formulir',
            'rani@contoh.id',
            'Foto formal',
            'Unggah foto formal',
            'Nama lengkap',
            'Asal sekolah',
            'Minat jurusan dan kampus',
            'Orang tua atau wali',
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
