import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/admin/langkah_absen_seminar.dart';
import 'package:portal/halaman/bimbel/admin/pemantauan/penyedia.dart' show pengunduhProvider;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import '../bantu/bantu_seminar.dart';
import '../bantu/bantu_telusur.dart' show periksaNamaTombol;
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_langkah.dart' show ukuranLayar, skalaTeks, ketuk, isi;

class _Unduhan {
  final List<({String nama, String isi})> isiUnduhan = [];

  Future<void> panggil(String nama, String isi, {String mime = 'text/plain'}) async => isiUnduhan.add((nama: nama, isi: isi));
}

FakeRepoBimbel _repo({ProgramBimbel? program, List<PendaftarProgram>? pendaftar}) => FakeRepoBimbel()
  ..isiProgram(idSeminar, program ?? seminarContoh())
  ..isiPendaftarProgram(idSeminar, pendaftar ?? pendaftarSeminarContoh());

List<PanggilanFungsi> _presensi(FakeFungsiBimbel f, String aksi) => f.panggilanUntuk(Kontrak.callableKelolaPresensi, aksi: aksi);

Future<GoRouter> _pasang(
  WidgetTester tester, {
  required FakeRepoBimbel repo,
  FakeFungsiBimbel? fungsi,
  _Unduhan? unduhan,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1,
}) async {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(repo.tutup);
  final router = GoRouter(
    initialLocation: '/uji',
    routes: [
      GoRoute(path: '/uji', builder: (context, state) => const Scaffold(body: LangkahAbsenSeminar(programId: idSeminar))),
      GoRoute(path: '/admin/program/:id/qr', builder: (context, state) => Scaffold(body: Text('Layar QR palsu ${state.pathParameters['id']}'))),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...overrideBimbel(repo: repo, fungsi: fungsi ?? FakeFungsiBimbel(), uid: uidAdminContoh, sekarang: sekarangSeminar),
        if (unduhan != null) pengunduhProvider.overrideWithValue(unduhan.panggil),
      ],
      child: MaterialApp.router(
        theme: temaUji,
        routerConfig: router,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

/// Tombol Material apa pun (termasuk varian `.icon`, yang tipenya subkelas) berteks [teks].
Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('kendali absen', () {
    testWidgets('draf: minta terbitkan dulu, tanpa tombol dan tanpa daftar hadir', (tester) async {
      await _pasang(tester, repo: _repo(program: seminarContoh(timpa: {'status': 'draf', 'absenDibuka': false})));
      expect(find.text('Terbitkan program dulu'), findsOneWidget);
      expect(_tombol('Buka absen'), findsNothing);
      expect(find.textContaining('peserta sudah hadir'), findsNothing);
    });

    testWidgets('belum pernah dibuka: Buka absen memanggil bukaSeminar lalu keadaan menjadi terbuka', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..atur(Kontrak.callableKelolaPresensi, {
          'absenDibuka': true,
          'absenSampaiMs': DateTime.utc(2027, 3, 6, 5).millisecondsSinceEpoch,
          'bukaKe': 1,
        }, aksi: Kontrak.aksiKelolaPresensiBukaSeminar);
      await _pasang(tester, repo: _repo(program: seminarBelumAbsen()), fungsi: fungsi);
      expect(find.text('Absen belum dibuka.'), findsOneWidget);
      expect(_tombol('Tutup absen'), findsNothing);
      await ketuk(tester, _tombol('Buka absen'));
      expect(_presensi(fungsi, Kontrak.aksiKelolaPresensiBukaSeminar).single.data, {'aksi': 'bukaSeminar', 'programId': idSeminar});
      expect(find.text('Absen dibuka sampai 12.00 WIB.'), findsWidgets);
      expect(_tombol('Tutup absen'), findsOneWidget);
      expect(_tombol('Putar ulang kode'), findsOneWidget);
      expect(_tombol('Buka absen'), findsNothing);
    });

    testWidgets('terbuka: Tutup absen minta konfirmasi lalu memanggil tutupSeminar', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPresensi, {'ditutup': true}, aksi: Kontrak.aksiKelolaPresensiTutupSeminar);
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      expect(find.text('Absen dibuka sampai 12.00 WIB.'), findsOneWidget);
      await ketuk(tester, _tombol('Tutup absen'));
      expect(find.text('Tutup absen?'), findsOneWidget);
      await ketuk(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Batal')));
      expect(_presensi(fungsi, Kontrak.aksiKelolaPresensiTutupSeminar), isEmpty);
      await ketuk(tester, _tombol('Tutup absen'));
      await ketuk(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Tutup absen')));
      expect(_presensi(fungsi, Kontrak.aksiKelolaPresensiTutupSeminar).single.data, {'aksi': 'tutupSeminar', 'programId': idSeminar});
      expect(find.text('Absen ditutup.'), findsWidgets);
      expect(_tombol('Buka absen'), findsOneWidget);
    });

    testWidgets('terbuka: Putar ulang kode minta konfirmasi lalu memanggil bukaSeminar dengan rotasi', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..atur(Kontrak.callableKelolaPresensi, {
          'absenDibuka': true,
          'absenSampaiMs': DateTime.utc(2027, 3, 6, 5).millisecondsSinceEpoch,
          'bukaKe': 2,
        }, aksi: Kontrak.aksiKelolaPresensiBukaSeminar);
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      await ketuk(tester, _tombol('Putar ulang kode'));
      expect(find.text('Putar ulang kode?'), findsOneWidget);
      await ketuk(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Putar ulang')));
      expect(_presensi(fungsi, Kontrak.aksiKelolaPresensiBukaSeminar).single.data, {'aksi': 'bukaSeminar', 'programId': idSeminar, 'rotasi': true});
      expect(find.text('Kode diputar ulang. Kode lama tidak berlaku lagi.'), findsOneWidget);
    });

    testWidgets('galat buka absen tampil sebagai spanduk', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableKelolaPresensi, const GalatBimbel(kode: 'failed-precondition', pesan: 'Program belum terbit.'), aksi: Kontrak.aksiKelolaPresensiBukaSeminar);
      await _pasang(tester, repo: _repo(program: seminarBelumAbsen()), fungsi: fungsi);
      await ketuk(tester, _tombol('Buka absen'));
      expect(find.text('Program belum terbit.'), findsWidgets);
      expect(_tombol('Buka absen'), findsOneWidget);
    });

    testWidgets('Buka layar QR membuka rute layar QR seminar', (tester) async {
      final router = await _pasang(tester, repo: _repo());
      await ketuk(tester, _tombol('Buka layar QR'));
      expect(router.state.uri.path, '/admin/program/$idSeminar/qr');
      expect(find.text('Layar QR palsu $idSeminar'), findsOneWidget);
    });

    testWidgets('selesai: tidak bisa dibuka lagi, tetapi hadir masih bisa diperbaiki dan diunduh', (tester) async {
      await _pasang(tester, repo: _repo(program: seminarContoh(timpa: {'status': 'selesai', 'absenDibuka': false})));
      expect(find.textContaining('Program sudah selesai'), findsOneWidget);
      expect(_tombol('Buka absen'), findsNothing);
      expect(_tombol('Buka layar QR'), findsNothing);
      expect(_tombol('Tandai hadir'), findsWidgets);
      expect(_tombol('Unduh CSV'), findsOneWidget);
    });
  });

  group('daftar hadir', () {
    testWidgets('statistik, saringan bawaan Belum hadir, dan petunjuk untuk pendaftar menunggu', (tester) async {
      await _pasang(tester, repo: _repo(), lebar: 1280, tinggi: 800);
      expect(find.text('2 dari 4 peserta sudah hadir'), findsOneWidget);
      expect(find.text('2 belum hadir'), findsOneWidget);
      expect(find.text('QR 1'), findsOneWidget);
      expect(find.text('Kode 0'), findsOneWidget);
      expect(find.text('Dicatat panitia 1'), findsOneWidget);
      expect(find.text('1 menunggu keputusan'), findsOneWidget);
      expect(find.text('Citra Dewi'), findsOneWidget);
      expect(find.text('Dodi Pratama'), findsOneWidget);
      expect(find.text('Ani Lestari'), findsNothing);
      // Menunggu: tampil dengan petunjuk, tanpa tombol.
      expect(find.text('Eka Putri'), findsOneWidget);
      expect(find.text('Terima dulu di langkah Pendaftar'), findsOneWidget);
      expect(_tombol('Tandai hadir'), findsNWidgets(2));
    });

    testWidgets('saringan Sudah hadir: terbaru dulu, jam WIB, cara, dan Hapus hadir', (tester) async {
      await _pasang(tester, repo: _repo(), lebar: 1280, tinggi: 800);
      await ketuk(tester, find.byKey(const ValueKey('saring-hadir-sudah')));
      expect(find.text('Citra Dewi'), findsNothing);
      expect(find.text('Eka Putri'), findsNothing);
      expect(find.text('Hadir 6 Mar 2027, 08.25 WIB'), findsOneWidget);
      expect(find.text('Hadir 6 Mar 2027, 08.10 WIB'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Budi Santoso')).dy, lessThan(tester.getTopLeft(find.text('Ani Lestari')).dy));
      expect(find.text('QR'), findsOneWidget);
      expect(find.text('Dicatat panitia'), findsOneWidget);
      expect(_tombol('Hapus hadir'), findsNWidgets(2));
    });

    testWidgets('pembaca layar: Tandai hadir dan Hapus hadir menyebut pesertanya (A-205)', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester, repo: _repo(), lebar: 1280, tinggi: 1600);
      periksaNamaTombol(['Tandai hadir Citra Dewi', 'Tandai hadir Dodi Pratama']);
      await ketuk(tester, find.byKey(const ValueKey('saring-hadir-sudah')));
      periksaNamaTombol(['Hapus hadir Ani Lestari', 'Hapus hadir Budi Santoso']);
      semantik.dispose();
    });

    testWidgets('pencarian nama dan sekolah', (tester) async {
      await _pasang(tester, repo: _repo(), lebar: 1280, tinggi: 800);
      // "contoh" ada di email semua orang, tetapi email hanya dicari dengan satu kata. Nama dan sekolah boleh digabung (A-212).
      for (final kata in ['ma contoh', 'dodi ma contoh']) {
        await isi(tester, find.byKey(const ValueKey('cari-hadir')), kata);
        expect(find.text('Dodi Pratama'), findsOneWidget, reason: kata);
        expect(find.text('Citra Dewi'), findsNothing, reason: kata);
      }
      await isi(tester, find.byKey(const ValueKey('cari-hadir')), 'tidak ada');
      expect(find.text('Tidak ada yang cocok'), findsOneWidget);
    });

    testWidgets('Tandai hadir memanggil hadirSeminar dan angka mengikuti aliran pendaftar', (tester) async {
      final repo = _repo();
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPresensi, {'status': 'berhasil'}, aksi: Kontrak.aksiKelolaPresensiHadirSeminar);
      await _pasang(tester, repo: repo, fungsi: fungsi, lebar: 1280, tinggi: 800);
      await ketuk(tester, find.descendant(of: find.byKey(const ValueKey('hadir-u-citra')), matching: _tombol('Tandai hadir')));
      expect(_presensi(fungsi, Kontrak.aksiKelolaPresensiHadirSeminar).single.data, {'aksi': 'hadirSeminar', 'programId': idSeminar, 'uid': 'u-citra'});
      expect(find.text('Citra Dewi dicatat hadir.'), findsOneWidget);
      // Server menulis hadir; aliran membawa perubahan tanpa muat ulang.
      repo.isiPendaftarProgram(idSeminar, [
        for (final d in pendaftarSeminarContoh())
          d.uid == 'u-citra' ? pendaftarSeminar(uid: 'u-citra', nama: 'Citra Dewi', sekolah: 'SMA Negeri 3', hadir: (waktu: sekarangSeminar, cara: CaraHadir.manual)) : d,
      ]);
      await tester.pumpAndSettle();
      expect(find.text('3 dari 4 peserta sudah hadir'), findsOneWidget);
      expect(find.byKey(const ValueKey('hadir-u-citra')), findsNothing);
    });

    testWidgets('Hapus hadir minta konfirmasi lalu memanggil hapusHadirSeminar', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPresensi, {'dihapus': true}, aksi: Kontrak.aksiKelolaPresensiHapusHadirSeminar);
      await _pasang(tester, repo: _repo(), fungsi: fungsi, lebar: 1280, tinggi: 800);
      await ketuk(tester, find.byKey(const ValueKey('saring-hadir-sudah')));
      await ketuk(tester, find.descendant(of: find.byKey(const ValueKey('hadir-u-ani')), matching: _tombol('Hapus hadir')));
      expect(find.text('Hapus hadir Ani Lestari?'), findsOneWidget);
      await ketuk(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Hapus hadir')));
      expect(_presensi(fungsi, Kontrak.aksiKelolaPresensiHapusHadirSeminar).single.data, {'aksi': 'hapusHadirSeminar', 'programId': idSeminar, 'uid': 'u-ani'});
      expect(find.text('Hadir Ani Lestari dihapus.'), findsOneWidget);
    });

    testWidgets('dua orang bernama sama: baris Sudah hadir dan dialog Hapus hadir menyebut sekolah masing-masing (A-214)', (tester) async {
      final hadir = (waktu: DateTime.utc(2027, 3, 6, 1, 10), cara: CaraHadir.kode);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPresensi, {'dihapus': true}, aksi: Kontrak.aksiKelolaPresensiHapusHadirSeminar);
      await _pasang(
        tester,
        repo: _repo(
          pendaftar: [
            pendaftarSeminar(uid: 'u-1', nama: 'Gilang Prakoso', sekolah: 'SMA Contoh 1', hadir: hadir),
            pendaftarSeminar(uid: 'u-2', nama: 'Gilang Prakoso', sekolah: 'MA Contoh 2', hadir: hadir),
            pendaftarSeminar(uid: 'u-3', nama: 'Hana Putri', sekolah: '', hadir: hadir),
          ],
        ),
        fungsi: fungsi,
      );
      await ketuk(tester, find.byKey(const ValueKey('saring-hadir-sudah')));
      Finder baris(String uid) => find.byKey(ValueKey('hadir-$uid'));
      Finder di(Finder induk, String teks) => find.descendant(of: induk, matching: find.text(teks));
      for (final (uid, sekolah) in [('u-1', 'SMA Contoh 1'), ('u-2', 'MA Contoh 2')]) {
        expect(di(baris(uid), sekolah), findsOneWidget);
        expect(di(baris(uid), 'Hadir 6 Mar 2027, 08.10 WIB'), findsOneWidget);
      }
      expect(find.byIcon(Icons.school_outlined), findsNWidgets(2), reason: 'tanpa sekolah tidak ada keterangan kosong');

      // Sertifikat yang sudah disiapkan tetap sah: hadir bisa ditandai lagi, sedangkan pencabutan tidak bisa dibatalkan.
      const akibat =
          'akan tercatat belum hadir di seminar ini. Kamu bisa menandainya hadir lagi nanti. Sertifikat yang sudah disiapkan untuknya '
          'tidak ikut dicabut. Cabut di langkah Sertifikat bila ia memang tidak hadir.';
      for (final (uid, siapa) in [('u-2', 'Gilang Prakoso (MA Contoh 2)'), ('u-3', 'Hana Putri')]) {
        await ketuk(tester, di(baris(uid), 'Hapus hadir'));
        expect(find.text('$siapa $akibat'), findsOneWidget);
        await ketuk(tester, di(find.byType(AlertDialog), 'Batal'));
      }
      await ketuk(tester, di(baris('u-2'), 'Hapus hadir'));
      await ketuk(tester, di(find.byType(AlertDialog), 'Hapus hadir'));
      expect(_presensi(fungsi, Kontrak.aksiKelolaPresensiHapusHadirSeminar).single.data['uid'], 'u-2');
    });

    testWidgets('galat tandai hadir tampil sebagai pesan', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableKelolaPresensi, const GalatBimbel(kode: 'failed-precondition', pesan: 'Pendaftar belum diterima.'), aksi: Kontrak.aksiKelolaPresensiHadirSeminar);
      await _pasang(tester, repo: _repo(), fungsi: fungsi, lebar: 1280, tinggi: 800);
      await ketuk(tester, find.descendant(of: find.byKey(const ValueKey('hadir-u-dodi')), matching: _tombol('Tandai hadir')));
      expect(find.text('Pendaftar belum diterima.'), findsOneWidget);
    });

    testWidgets('Unduh CSV menyimpan daftar hadir', (tester) async {
      final unduhan = _Unduhan();
      await _pasang(tester, repo: _repo(), unduhan: unduhan);
      await ketuk(tester, _tombol('Unduh CSV'));
      final u = unduhan.isiUnduhan.single;
      expect(u.nama, 'hadir-seminar-contoh.csv');
      expect(u.isi, contains('Ani Lestari'));
      expect(u.isi, contains('Cara hadir'));
      expect(find.text('Berkas CSV diunduh (5 baris).'), findsOneWidget);
    });

    testWidgets('3000 pendaftar: spanduk menyebut bahwa sebagian tidak tampil, tidak dicari, dan tidak ada di CSV; 2999 tidak (A-212)', (tester) async {
      final banyak = [for (var i = 0; i < 3000; i++) pendaftarSeminar(uid: 'b$i', nama: 'Peserta $i')];
      await _pasang(tester, repo: _repo(pendaftar: banyak), lebar: 1280, tinggi: 800);
      expect(find.byKey(const ValueKey('terpotong-hadir')), findsOneWidget);
      expect(
        find.text('Program ini punya lebih dari 3000 pendaftar. Sebagian orang tidak tampil di sini (tidak menurut urutan daftar), tidak ikut dicari, dan tidak ada di CSV.'),
        findsOneWidget,
      );
      await _pasang(tester, repo: _repo(pendaftar: banyak.sublist(1)), lebar: 1280, tinggi: 800);
      expect(find.byKey(const ValueKey('terpotong-hadir')), findsNothing);
      expect(find.text('0 dari 2999 peserta sudah hadir'), findsOneWidget);
    });

    testWidgets('belum ada pendaftar diterima', (tester) async {
      await _pasang(tester, repo: _repo(pendaftar: const []));
      expect(find.text('0 dari 0 peserta sudah hadir'), findsOneWidget);
      expect(find.text('Belum ada peserta diterima'), findsOneWidget);
    });
  });

  group('tanpa overflow', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('$lebar x $tinggi, skala teks $skala', (tester) async {
          await _pasang(tester, repo: _repo(), lebar: lebar, tinggi: tinggi, skala: skala);
          expect(tester.takeException(), isNull);
          await ketuk(tester, find.byKey(const ValueKey('saring-hadir-sudah')));
          expect(tester.takeException(), isNull);
          await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -3000));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          // Keadaan belum dibuka.
          await _pasang(tester, repo: _repo(program: seminarBelumAbsen()), lebar: lebar, tinggi: tinggi, skala: skala);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
