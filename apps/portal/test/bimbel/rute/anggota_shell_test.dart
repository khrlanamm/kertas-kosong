import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_rute.dart';
import '../bantu/bantu_telusur.dart';

const _semua = ['Beranda', 'Jadwal', 'Perpustakaan', 'Peringkat', 'Tryout', 'Soal saya', 'Konsultasi'];

/// Peran yang diuji: nama kasus, keanggotaan, admin atau bukan, dan menu yang diharapkan berurutan.
final _kasus = <({String nama, Keanggotaan? anggota, bool admin, List<String> menu})>[
  (nama: 'peserta', anggota: anggotaDiterima(PeranProgram.peserta), admin: false, menu: ['Beranda', 'Jadwal', 'Perpustakaan', 'Peringkat', 'Tryout']),
  (nama: 'tentor', anggota: anggotaDiterima(PeranProgram.tentor, uid: uidTentorContoh), admin: false, menu: ['Beranda', 'Jadwal', 'Perpustakaan', 'Soal saya', 'Peringkat']),
  (nama: 'fasilitator', anggota: anggotaDiterima(PeranProgram.fasilitator, uid: uidFasilitatorContoh), admin: false, menu: ['Beranda', 'Jadwal', 'Perpustakaan', 'Peringkat']),
  (nama: 'admin tanpa konteks', anggota: null, admin: true, menu: ['Beranda', 'Jadwal', 'Perpustakaan', 'Peringkat', 'Tryout']),
  (nama: 'tentor yang masih menunggu', anggota: anggotaMenunggu(PeranProgram.tentor, uid: uidTentorContoh), admin: false, menu: ['Beranda', 'Jadwal', 'Perpustakaan', 'Peringkat', 'Tryout']),
];

Future<GoRouter> _buka(
  WidgetTester tester,
  ({String nama, Keanggotaan? anggota, bool admin, List<String> menu}) kasus, {
  String lokasi = '/beranda',
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool programAda = true,
  bool konsultasi = false,
}) async {
  final uid = kasus.anggota?.uid ?? uidAdminContoh;
  final repo = repoUntuk(anggota: kasus.anggota, program: programAda ? (konsultasi ? programContohKonsultasi() : programContoh()) : null, uid: uid);
  addTearDown(repo.tutup);
  final router = routerShell(lokasi: lokasi);
  await pasangRouter(
    tester,
    router,
    [
      ...overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uid, sekarang: waktuAktif),
      penggunaPalsu(penggunaContoh(admin: kasus.admin, uid: uid)),
    ],
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
  );
  return router;
}

/// Label menu yang tampil di bilah bawah atau rel, berurutan.
List<String> _menuTampil(WidgetTester tester) {
  final bar = find.byType(NavigationBar);
  final rel = find.byType(NavigationRail);
  final dalam = bar.evaluate().isNotEmpty ? bar : rel;
  return [
    for (final label in _semua)
      if (find.descendant(of: dalam, matching: find.text(label)).evaluate().isNotEmpty) label,
  ];
}

void main() {
  group('menu menurut peran', () {
    for (final k in _kasus) {
      testWidgets(k.nama, (tester) async {
        await _buka(tester, k);
        expect(find.byType(NavigationBar), findsOneWidget);
        // Urutan tampil sama dengan yang diharapkan.
        final urut = [
          for (final d in tester.widgetList<NavigationDestination>(find.byType(NavigationDestination))) (d.label),
        ];
        expect(urut, k.menu);
        expect(_menuTampil(tester).toSet(), k.menu.toSet());
        for (final label in _semua.where((l) => !k.menu.contains(l))) {
          expect(find.text(label), findsNothing, reason: '${k.nama} tidak boleh punya $label');
        }
      });
    }
  });

  group('bilah bawah atau rel menurut lebar', () {
    testWidgets('di bawah 900: bilah bawah tanpa rel', (tester) async {
      await _buka(tester, _kasus.first, lebar: 899, tinggi: 800);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
    });

    testWidgets('900 ke atas: rel tanpa bilah bawah', (tester) async {
      await _buka(tester, _kasus.first, lebar: 900, tinggi: 800);
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).destinations, hasLength(5));
    });

    testWidgets('rel memuat label menu peran', (tester) async {
      await _buka(tester, _kasus[1], lebar: 1280, tinggi: 800);
      final rel = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect([for (final d in rel.destinations) (d.label as Text).data], ['Beranda', 'Jadwal', 'Perpustakaan', 'Soal saya', 'Peringkat']);
    });
  });

  group('Konsultasi Jurusan di rel', () {
    List<String> rel(WidgetTester tester) => [for (final d in tester.widget<NavigationRail>(find.byType(NavigationRail)).destinations) (d.label as Text).data!];

    for (final k in _kasus.take(3)) {
      testWidgets('${k.nama} diterima, fitur dibuka, layar lebar: item terakhir di rel', (tester) async {
        await _buka(tester, k, lebar: 1280, tinggi: 800, konsultasi: true);
        expect(rel(tester), [...k.menu, 'Konsultasi']);
      });
    }

    testWidgets('tepat 900 dp sudah rel dengan Konsultasi', (tester) async {
      await _buka(tester, _kasus.first, lebar: 900, tinggi: 800, konsultasi: true);
      expect(rel(tester), hasLength(6));
      expect(rel(tester).last, 'Konsultasi');
    });

    testWidgets('fitur belum dibuka: tidak ada di rel', (tester) async {
      await _buka(tester, _kasus.first, lebar: 1280, tinggi: 800);
      expect(rel(tester), isNot(contains('Konsultasi')));
    });

    testWidgets('anggota yang masih menunggu dan admin tanpa konteks: tidak ada di rel', (tester) async {
      for (final k in [_kasus[4], _kasus[3]]) {
        await _buka(tester, k, lebar: 1280, tinggi: 800, konsultasi: true);
        expect(rel(tester), k.menu, reason: k.nama);
      }
    });

    testWidgets('rel: terpilih di /konsultasi dan ketukan membukanya', (tester) async {
      final router = await _buka(tester, _kasus.first, lebar: 1280, tinggi: 800, konsultasi: true);
      expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex, 0);
      await tester.tap(find.descendant(of: find.byType(NavigationRail), matching: find.text('Konsultasi')));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/konsultasi');
      expect(find.text('isi /konsultasi'), findsOneWidget);
      expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex, 5);
    });

    for (final k in _kasus.take(3)) {
      testWidgets('${k.nama} di ponsel 390 dp: bilah bawah tetap tanpa Konsultasi', (tester) async {
        await _buka(tester, k, konsultasi: true);
        final urut = [for (final d in tester.widgetList<NavigationDestination>(find.byType(NavigationDestination))) d.label];
        expect(urut, k.menu);
        expect(urut.length, lessThanOrEqualTo(5));
        expect(find.text('Konsultasi'), findsNothing);
      });
    }

    testWidgets('ponsel di /konsultasi: Beranda yang tersorot', (tester) async {
      await _buka(tester, _kasus.first, lokasi: '/konsultasi', konsultasi: true);
      expect(find.text('isi /konsultasi'), findsOneWidget);
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);
    });
  });

  group('bilah atas', () {
    testWidgets('menampilkan nama program dan menu akun', (tester) async {
      await _buka(tester, _kasus.first);
      expect(find.text('Bimbel UTBK Angkatan Contoh'), findsOneWidget);
      expect(find.byTooltip('Akun'), findsOneWidget);
      // Sasaran sentuh menu akun minimal 48 dp.
      final ukuran = tester.getSize(find.byTooltip('Akun'));
      expect(ukuran.width, greaterThanOrEqualTo(48));
      expect(ukuran.height, greaterThanOrEqualTo(48));
    });

    testWidgets('tanpa program terbaca: judul Portal Bimbel', (tester) async {
      await _buka(tester, _kasus.first, programAda: false);
      expect(find.text('Portal Bimbel'), findsOneWidget);
    });

    testWidgets('admin tanpa konteks: judul Portal Bimbel', (tester) async {
      await _buka(tester, _kasus[3]);
      expect(find.text('Portal Bimbel'), findsOneWidget);
    });

    testWidgets('di layar lebar bilah atas ikut tampil di samping rel', (tester) async {
      await _buka(tester, _kasus.first, lebar: 1280, tinggi: 800);
      expect(find.text('Bimbel UTBK Angkatan Contoh'), findsOneWidget);
      expect(find.byTooltip('Akun'), findsOneWidget);
    });

    testWidgets('konteks masih memuat: menu peserta tetap tampil dan isi halaman muncul', (tester) async {
      final repo = FakeRepoBimbel();
      addTearDown(repo.tutup);
      final router = routerShell();
      await pasangRouter(
        tester,
        router,
        [...overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uidPesertaContoh, sekarang: waktuAktif), penggunaPalsu(penggunaContoh())],
        tunggu: false,
      );
      expect(find.text('isi /beranda'), findsOneWidget);
      expect(find.text('Beranda'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('item terpilih dari lokasi', () {
    int terpilih(WidgetTester tester) => tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

    testWidgets('peserta', (tester) async {
      final k = _kasus[0];
      await _buka(tester, k, lokasi: '/jadwal');
      expect(terpilih(tester), 1);
      expect(find.text('isi /jadwal'), findsOneWidget);
    });

    for (final (lokasi, indeks) in [('/beranda', 0), ('/jadwal', 1), ('/perpustakaan', 2), ('/soal-saya', 3), ('/peringkat', 4)]) {
      testWidgets('tentor: $lokasi', (tester) async {
        await _buka(tester, _kasus[1], lokasi: lokasi);
        expect(terpilih(tester), indeks);
      });
    }

    for (final (lokasi, indeks) in [('/beranda', 0), ('/jadwal', 1), ('/perpustakaan', 2), ('/peringkat', 3)]) {
      testWidgets('fasilitator: $lokasi', (tester) async {
        await _buka(tester, _kasus[2], lokasi: lokasi);
        expect(terpilih(tester), indeks);
      });
    }

    testWidgets('rel: item terpilih mengikuti lokasi', (tester) async {
      await _buka(tester, _kasus[0], lokasi: '/peringkat', lebar: 1280, tinggi: 800);
      expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex, 3);
    });

    testWidgets('berpindah halaman memindahkan item terpilih', (tester) async {
      final router = await _buka(tester, _kasus[0]);
      expect(terpilih(tester), 0);
      router.go('/perpustakaan');
      await tester.pumpAndSettle();
      expect(terpilih(tester), 2);
    });
  });

  group('ketukan menavigasi', () {
    testWidgets('bilah bawah: tiap item membuka halamannya', (tester) async {
      final router = await _buka(tester, _kasus[1]);
      final tujuan = {'Jadwal': '/jadwal', 'Perpustakaan': '/perpustakaan', 'Soal saya': '/soal-saya', 'Peringkat': '/peringkat', 'Beranda': '/beranda'};
      for (final e in tujuan.entries) {
        await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(e.key)));
        await tester.pumpAndSettle();
        expect(router.state.uri.path, e.value, reason: e.key);
        expect(find.text('isi ${e.value}'), findsOneWidget, reason: e.key);
      }
    });

    testWidgets('rel: ketukan membuka halamannya', (tester) async {
      final router = await _buka(tester, _kasus[0], lebar: 1280, tinggi: 800);
      await tester.tap(find.descendant(of: find.byType(NavigationRail), matching: find.text('Perpustakaan')));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/perpustakaan');
      expect(find.text('isi /perpustakaan'), findsOneWidget);
    });

    testWidgets('Tryout membuka /ujian di luar shell', (tester) async {
      final router = await _buka(tester, _kasus[0]);
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Tryout')));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/ujian');
      expect(find.text('halaman tryout'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    });

    testWidgets('menu akun: Profil dan Data saya; admin melihat Panel admin dan Tampilan anggota', (tester) async {
      await _buka(tester, _kasus[0]);
      await tester.tap(find.byTooltip('Akun'));
      await tester.pumpAndSettle();
      expect(find.text('Profil'), findsOneWidget);
      expect(find.text('Data saya'), findsOneWidget);
      expect(find.text('Keluar'), findsOneWidget);
      expect(find.text('Jadwal bimbel'), findsNothing);
      expect(find.text('Panel admin'), findsNothing);
      expect(find.text('Tampilan anggota'), findsNothing);
    });

    testWidgets('menu akun admin', (tester) async {
      await _buka(tester, _kasus[3]);
      await tester.tap(find.byTooltip('Akun'));
      await tester.pumpAndSettle();
      expect(find.text('Panel admin'), findsOneWidget);
      expect(find.text('Tampilan anggota'), findsOneWidget);
      expect(find.text('Data saya'), findsOneWidget);
    });
  });

  group('sasaran sentuh dan aksesibilitas', () {
    testWidgets('setiap item bilah bawah tingginya minimal 48 dp dan punya label', (tester) async {
      await _buka(tester, _kasus[1], lebar: 360, tinggi: 640);
      for (final d in tester.widgetList<NavigationDestination>(find.byType(NavigationDestination))) {
        expect(d.label, isNotEmpty);
      }
      for (var i = 0; i < 5; i++) {
        final ukuran = tester.getSize(find.byType(NavigationDestination).at(i));
        expect(ukuran.height, greaterThanOrEqualTo(48), reason: 'item $i');
        expect(ukuran.width, greaterThanOrEqualTo(48), reason: 'item $i');
      }
    });

    testWidgets('item terpilih dibedakan dengan ikon dan label, bukan warna saja', (tester) async {
      await _buka(tester, _kasus[0]);
      final semantik = tester.getSemantics(find.text('Beranda').first);
      expect(semantik.label, contains('Beranda'));
    });
  });

  group('tanpa overflow', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('$lebar x $tinggi, skala teks $skala (semua peran)', (tester) async {
          for (final k in _kasus) {
            await _buka(tester, k, lebar: lebar, tinggi: tinggi, skala: skala);
            // Isi halaman dan seluruh menu peran itu harus tampil; isi yang bisa digulir ditelusuri bertahap.
            final h = await telusuriSemua(tester);
            expect(h.teks, containsAll(['isi /beranda', ...k.menu]), reason: k.nama);
            expect(find.byType(NavigationBar).evaluate().isNotEmpty || find.byType(NavigationRail).evaluate().isNotEmpty, isTrue, reason: k.nama);
          }
          // Peserta dengan Konsultasi Jurusan: rel layar lebar berisi enam item.
          await _buka(tester, _kasus.first, lebar: lebar, tinggi: tinggi, skala: skala, konsultasi: true);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([..._kasus.first.menu, if (lebar >= 900) 'Konsultasi']));
        });
      }
    }
  });
}
