import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show JenisProgram, Pendaftar, Pengguna, Peran, StatusPendaftar;
import 'package:portal/halaman/bimbel/anggota_shell.dart' show JudulBilahAnggota;
import 'package:portal/tema.dart';
import 'package:portal/widget/merek.dart';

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

/// Font portal asli, supaya lebar merek dan judul terukur seperti di peramban (font bawaan tes selebar 1 em per huruf).
Future<void> _muatFont() async {
  final pemuat = FontLoader(keluargaFont);
  for (final berkas in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    final f = File('assets/fonts/PlusJakartaSans-$berkas.ttf');
    if (f.existsSync()) pemuat.addFont(f.readAsBytes().then(ByteData.sublistView));
  }
  await pemuat.load();
}

/// Seperti [_buka] tetapi dengan tema asli portal (font Plus Jakarta Sans), sebagai [anggota] dari program berjudul [judul].
Future<GoRouter> _bukaBertema(
  WidgetTester tester, {
  Keanggotaan? anggota,
  String? judul,
  String lokasi = '/jadwal',
  double lebar = 390,
  double skala = 1.0,
}) async {
  final k = anggota ?? _kasus.first.anggota!;
  final contoh = kasusSah('program').first;
  final repo = repoUntuk(anggota: k, program: judul == null ? programContoh() : ProgramBimbel.dariMap(contoh.id, {...contoh.data, 'judul': judul}), uid: k.uid);
  addTearDown(repo.tutup);
  final router = routerShell(lokasi: lokasi);
  addTearDown(router.dispose);
  aturLayar(tester, lebar, 800);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: k.uid, sekarang: waktuAktif),
        penggunaPalsu(penggunaContoh(uid: k.uid)),
      ],
      child: MaterialApp.router(theme: buatTema(), routerConfig: router, builder: skalaBuilder(skala)),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

void main() {
  setUpAll(_muatFont);

  group('merek di bilah atas', () {
    testWidgets('ponsel 390 dp: merek bertulisan di kiri bilah, ketuk membuka beranda', (tester) async {
      final router = await _bukaBertema(tester);
      expect(find.byType(MerekTautan), findsOneWidget);
      expect(find.descendant(of: find.byType(AppBar), matching: find.text('Kertas Kosong')), findsOneWidget);
      expect(find.descendant(of: find.byType(AppBar), matching: find.text('KOMUNITAS')), findsOneWidget);
      // Merek di kiri, sebelum menu akun.
      expect(tester.getRect(find.byType(MerekTautan)).left, lessThan(Jarak.s4));
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(MerekTautan));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/beranda');
      expect(find.text('isi /beranda'), findsOneWidget);
    });

    testWidgets('tablet 768 dp: merek bertulisan dan nama program berdampingan', (tester) async {
      await _bukaBertema(tester, lebar: 768);
      expect(find.text('Kertas Kosong'), findsOneWidget);
      expect(find.text('Bimbel UTBK Angkatan Contoh'), findsOneWidget);
      expect(tester.getRect(find.text('Bimbel UTBK Angkatan Contoh')).left, greaterThan(tester.getRect(find.text('Kertas Kosong')).right));
    });

    testWidgets('teks diperbesar atau layar di bawah 360 dp: tanda kertas saja, tetap bisa diketuk, nama program tampil', (tester) async {
      for (final (lebar, skala) in [(390.0, 2.0), (359.0, 1.0), (1280.0, 2.0)]) {
        final router = await _bukaBertema(tester, lebar: lebar, skala: skala);
        expect(find.byType(MerekTautan), findsOneWidget, reason: '$lebar $skala');
        expect(find.text('Kertas Kosong'), findsNothing, reason: '$lebar $skala');
        expect(find.text('Bimbel UTBK Angkatan Contoh'), findsOneWidget, reason: '$lebar $skala');
        expect(tester.takeException(), isNull);
        await tester.tap(find.byType(MerekTautan));
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/beranda', reason: '$lebar $skala');
      }
    });

    for (final skala in [1.35, 1.5, 2.0]) {
      testWidgets('nama program terbaca utuh sampai tahunnya di ponsel 360 dp, skala teks $skala', (tester) async {
        const judul = 'Bimbel Ayo Kuliah 2027';
        await _bukaBertema(tester, judul: judul, lebar: 360, skala: skala);
        expect(tester.renderObject<RenderParagraph>(find.text(judul)).didExceedMaxLines, isFalse);
        final bilah = tester.getRect(find.byType(AppBar));
        expect(bilah.height, 56);
        final teks = tester.getRect(find.text(judul));
        expect(teks.top, greaterThanOrEqualTo(bilah.top));
        expect(teks.bottom, lessThanOrEqualTo(bilah.bottom));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('layar lebar: satu bilah atas selebar layar di atas rel; rel tanpa logo', (tester) async {
      final router = await _bukaBertema(tester, lebar: 1280);
      expect(find.byType(AppBar), findsOneWidget);
      final bilah = tester.getRect(find.byType(AppBar));
      expect(bilah.left, 0);
      expect(bilah.width, 1280);
      expect(bilah.height, 56, reason: 'tinggi bilah sama dengan bilah lama');
      expect(tester.getRect(find.byType(NavigationRail)).top, greaterThanOrEqualTo(bilah.bottom));
      expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).leading, isNull);
      expect(find.descendant(of: find.byType(NavigationRail), matching: find.byType(MerekPortal)), findsNothing);
      expect(find.text('Kertas Kosong'), findsOneWidget);
      expect(find.text('Bimbel UTBK Angkatan Contoh'), findsOneWidget);
      expect(find.byTooltip('Akun'), findsOneWidget);
      await tester.tap(find.byType(MerekTautan));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/beranda');
    });

    for (final (lebar, tinggi) in [...ukuranLayar, ...ukuranMendatar]) {
      for (final skala in skalaTeks) {
        testWidgets('tanpa overflow dengan font asli pada $lebar x $tinggi, skala $skala', (tester) async {
          await _bukaBertema(tester, lebar: lebar, skala: skala);
          expect(tester.takeException(), isNull);
          expect(find.byType(JudulBilahAnggota), findsOneWidget);
          // Merek muat di tinggi bilah.
          expect(tester.getRect(find.byType(MerekTautan)).height, lessThanOrEqualTo(56));
        });
      }
    }
  });

  group('label bilah bawah dengan font asli', () {
    // Lima menu dan empat menu, dengan "Perpustakaan" tidak terpilih dan terpilih (hurufnya lebih tebal).
    for (final k in [_kasus[0], _kasus[2]]) {
      for (final skala in [1.0, 1.15, 1.3, 1.5, 2.0]) {
        testWidgets('${k.nama}, skala teks $skala: satu baris dan ikonnya sejajar', (tester) async {
          for (final lebar in [320.0, 360.0, 390.0]) {
            for (final lokasi in ['/beranda', '/perpustakaan']) {
              await _bukaBertema(tester, anggota: k.anggota, lokasi: lokasi, lebar: lebar, skala: skala);
              final bilah = find.byType(NavigationBar);
              for (final label in k.menu) {
                final paragraf = tester.renderObject<RenderParagraph>(find.descendant(of: bilah, matching: find.text(label)));
                final baris = paragraf.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: label.length));
                expect(baris, hasLength(1), reason: '$label di $lokasi, lebar $lebar');
              }
              final ikon = find.descendant(of: bilah, matching: find.byType(Icon));
              final tinggi = {for (var i = 0; i < k.menu.length; i++) tester.getCenter(ikon.at(i)).dy};
              expect(tinggi, hasLength(1), reason: '$lokasi, lebar $lebar');
            }
          }
        });
      }
    }
  });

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

    group('peserta seminar tanpa keanggotaan (A-179)', () {
      const pid = 'seminar-k';
      Future<void> bukaTamu(WidgetTester tester, {required bool konsultasi, required StatusPendaftar status, double lebar = 1280}) async {
        final repo = repoUntuk(uid: uidPesertaContoh)
          ..isiProgramTerbit([ProgramBimbel(id: pid, jenis: JenisProgram.seminar, judul: 'Seminar K', status: StatusProgram.terbit, konsultasi: konsultasi)]);
        addTearDown(repo.tutup);
        final daftar = Pendaftar(
          uid: uidPesertaContoh,
          programId: pid,
          email: 'rani@contoh.id',
          status: status,
          data: const Pengguna(uid: uidPesertaContoh, nama: 'Rani', email: 'rani@contoh.id', peran: Peran.siswa),
        );
        await pasangRouter(
          tester,
          routerShell(lokasi: '/ujian'),
          [
            ...overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uidPesertaContoh, sekarang: waktuAktif, pendaftaranKabar: [daftar]),
            penggunaPalsu(penggunaContoh(uid: uidPesertaContoh)),
          ],
          lebar: lebar,
          tinggi: 800,
        );
      }

      testWidgets('diterima di seminar yang membukanya: rel Beranda, Tryout, Konsultasi', (tester) async {
        await bukaTamu(tester, konsultasi: true, status: StatusPendaftar.diterima);
        expect(rel(tester), ['Beranda', 'Tryout', 'Konsultasi']);
      });

      testWidgets('menunggu, atau seminar belum membukanya: rel tanpa Konsultasi', (tester) async {
        await bukaTamu(tester, konsultasi: true, status: StatusPendaftar.menunggu);
        expect(rel(tester), ['Beranda', 'Tryout']);
        await bukaTamu(tester, konsultasi: false, status: StatusPendaftar.diterima);
        expect(rel(tester), ['Beranda', 'Tryout']);
      });

      testWidgets('ponsel: bilah bawah tetap Beranda dan Tryout', (tester) async {
        await bukaTamu(tester, konsultasi: true, status: StatusPendaftar.diterima, lebar: 390);
        expect([for (final d in tester.widgetList<NavigationDestination>(find.byType(NavigationDestination))) d.label], ['Beranda', 'Tryout']);
      });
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

    testWidgets('ponsel besar yang diputar mendatar: rel digulir sampai butir terakhir', (tester) async {
      final router = await _buka(tester, _kasus.first, lebar: 915, tinggi: 330, konsultasi: true);
      expect(tester.takeException(), isNull);
      final butir = find.descendant(of: find.byType(NavigationRail), matching: find.text('Konsultasi'));
      final layar = tester.getRect(find.byType(Scaffold).first);
      expect(tester.getRect(butir).top, greaterThan(layar.bottom), reason: 'enam butir lebih tinggi daripada layarnya');
      await tester.drag(find.byType(NavigationRail), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(tester.getRect(butir).bottom, lessThanOrEqualTo(layar.bottom));
      await tester.tap(butir);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/konsultasi');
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
    // 768 dp: masih bilah bawah, tetapi cukup lebar untuk merek bertulisan dan nama program. Di ponsel sempit nama program
    // mengalah pada merek (lihat JudulBilahAnggota).
    testWidgets('menampilkan nama program dan menu akun', (tester) async {
      await _buka(tester, _kasus.first, lebar: 768, tinggi: 1024);
      expect(find.text('Bimbel UTBK Angkatan Contoh'), findsOneWidget);
      expect(find.byTooltip('Akun'), findsOneWidget);
      // Sasaran sentuh menu akun minimal 48 dp.
      final ukuran = tester.getSize(find.byTooltip('Akun'));
      expect(ukuran.width, greaterThanOrEqualTo(48));
      expect(ukuran.height, greaterThanOrEqualTo(48));
    });

    testWidgets('tanpa program terbaca: judul nama portal', (tester) async {
      await _buka(tester, _kasus.first, programAda: false, lebar: 768, tinggi: 1024);
      expect(find.text('Portal Ayo Kuliah'), findsOneWidget);
    });

    testWidgets('admin tanpa konteks: judul nama portal', (tester) async {
      await _buka(tester, _kasus[3], lebar: 768, tinggi: 1024);
      expect(find.text('Portal Ayo Kuliah'), findsOneWidget);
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

    testWidgets('Tryout membuka /ujian di dalam shell: bilah bawah tetap ada dan Tryout tersorot', (tester) async {
      final router = await _buka(tester, _kasus[0]);
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Tryout')));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/ujian');
      expect(find.text('isi /ujian'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 4);
    });

    testWidgets('akun tanpa program di /ujian: menu hanya Beranda (ke /daftar) dan Tryout', (tester) async {
      final k = (nama: 'tamu', anggota: null, admin: false, menu: const ['Beranda', 'Tryout']);
      final router = await _buka(tester, k, lokasi: '/ujian');
      expect([for (final d in tester.widgetList<NavigationDestination>(find.byType(NavigationDestination))) d.label], k.menu);
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 1);
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Beranda')));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/daftar');
      // Rel layar lebar sama, dan merek juga menuju /daftar.
      final router2 = await _buka(tester, k, lokasi: '/ujian', lebar: 1280, tinggi: 800);
      expect([for (final d in tester.widget<NavigationRail>(find.byType(NavigationRail)).destinations) (d.label as Text).data], k.menu);
      await tester.tap(find.byType(MerekTautan));
      await tester.pumpAndSettle();
      expect(router2.state.uri.path, '/daftar');
    });

    testWidgets('menu akun: Beranda dan Tryout membuka halamannya dari halaman mana pun', (tester) async {
      final router = await _buka(tester, _kasus[1], lokasi: '/jadwal');
      await tester.tap(find.byTooltip('Akun'));
      await tester.pumpAndSettle();
      final menu = find.byType(PopupMenuItem<String>);
      expect(find.descendant(of: menu, matching: find.text('Beranda')), findsOneWidget);
      expect(find.descendant(of: menu, matching: find.text('Tryout')), findsOneWidget);
      // Urutan: Beranda dan Tryout sebelum urusan akun.
      final urut = [for (final t in ['Beranda', 'Tryout', 'Profil', 'Keluar']) tester.getTopLeft(find.descendant(of: menu, matching: find.text(t))).dy];
      expect(urut, orderedEquals([...urut]..sort()));
      await tester.tap(find.descendant(of: menu, matching: find.text('Tryout')));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/ujian');
      expect(find.text('isi /ujian'), findsOneWidget);
      await tester.tap(find.byTooltip('Akun'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(PopupMenuItem<String>), matching: find.text('Beranda')));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/beranda');
    });

    testWidgets('menu akun: Profil terbuka di atas halaman ini, dan Kembali pulang ke sini', (tester) async {
      final router = await _buka(tester, _kasus[0]);
      await tester.tap(find.byTooltip('Akun'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(PopupMenuItem<String>), matching: find.text('Profil')));
      await tester.pumpAndSettle();
      expect(find.text('halaman profil'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('isi /beranda'), findsOneWidget);
    });

    testWidgets('menu akun: Profil dan Data saya; hanya admin melihat Panel admin', (tester) async {
      await _buka(tester, _kasus[0]);
      await tester.tap(find.byTooltip('Akun'));
      await tester.pumpAndSettle();
      expect(find.text('Profil'), findsOneWidget);
      expect(find.text('Data saya'), findsOneWidget);
      expect(find.text('Keluar'), findsOneWidget);
      expect(find.text('Jadwal bimbel'), findsNothing);
      expect(find.text('Panel admin'), findsNothing);
    });

    testWidgets('menu akun admin', (tester) async {
      await _buka(tester, _kasus[3]);
      await tester.tap(find.byTooltip('Akun'));
      await tester.pumpAndSettle();
      final menu = find.byType(PopupMenuItem<String>);
      // Beranda admin adalah panel admin (A-174), jadi satu butir di tempat Beranda (c2-22).
      expect(find.text('Panel admin'), findsOneWidget);
      expect(find.descendant(of: menu, matching: find.text('Beranda')), findsNothing);
      expect(tester.getTopLeft(find.text('Panel admin')).dy, lessThan(tester.getTopLeft(find.descendant(of: menu, matching: find.text('Tryout'))).dy));
      expect(find.text('Tampilan anggota'), findsNothing);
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

    for (final (menu, lebar, tinggi) in [(NavigationBar, 390.0, 844.0), (NavigationRail, 1280.0, 800.0)]) {
      testWidgets('item terpilih ditandai terpilih untuk pembaca layar ($menu)', (tester) async {
        final semantik = tester.ensureSemantics();
        await _buka(tester, _kasus[0], lebar: lebar, tinggi: tinggi);
        for (final label in _kasus[0].menu) {
          final item = tester.getSemantics(find.descendant(of: find.byType(menu), matching: find.text(label)));
          expect(item, isSemantics(isSelected: label == 'Beranda'), reason: label);
        }
        semantik.dispose();
      });
    }
  });

  group('tanpa overflow', () {
    for (final (lebar, tinggi) in [...ukuranLayar, ...ukuranMendatar]) {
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
