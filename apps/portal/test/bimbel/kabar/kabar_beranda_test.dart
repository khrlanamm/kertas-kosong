import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/bimbel/model_program.dart' show PeranProgram;
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart' show penggunaProvider;
import 'package:portal/halaman/bimbel/beranda/halaman_beranda.dart';
import 'package:portal/halaman/kabar/kartu_kabar_terbaru.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/rute_bimbel/rute_path.dart';
import 'package:portal/widget/lonceng_kabar.dart';

import '../bantu/bantu_telusur.dart' show kotakSimpul;
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../bersama/bantu_bersama.dart' show aturLayar, siapkanLokal, skalaTeks, ukuranLayar;
import '../fasilitator/bantu_fasilitator.dart' as fasilitator;
import '../peserta/bantu_peserta.dart' as peserta;
import '../rute/bantu_rute.dart' as rute;
import '../tentor/bantu_tentor.dart' as tentor;
import 'bantu_kabar.dart';

// Kartu "Kabar terbaru" di beranda: paling banyak tiga kabar terbaru, penanda Baru menurut aturan lonceng, tersembunyi selama
// memuat, saat gagal, dan tanpa kabar, membuka /kabar tanpa menandai apa pun, dan letaknya di beranda peserta, tentor,
// fasilitator, serta di bawah kartu pengarah.

const String _judul = 'Kabar terbaru';

/// Kabar umum info terbit yang mulai (dan terbit) pada [mulai].
Kabar _kabar(String id, DateTime mulai, {String? judul, String? programId}) => Kabar(
  id: id,
  programId: programId,
  judul: judul ?? 'Info $id',
  isi: 'Isi $id',
  mulai: mulai,
  status: StatusKabar.terbit,
  terbitPada: mulai,
);

DateTime _maret(int hari) => DateTime.utc(2027, 3, hari);

/// Kabar umum yang sudah tayang di semua beranda contoh (jam tes paling awal 1 Maret 2027).
List<Kabar> _kabarLama() => [_kabar('lama1', DateTime.utc(2027, 2, 20)), _kabar('lama2', DateTime.utc(2027, 2, 22))];

typedef _Hasil = ({GoRouter router, FakeRepoBimbel repo});

/// Kartu saja di `/beranda` (dengan lonceng di bilah atas), dan `/kabar` palsu. [isiUmum] false membiarkan kabar umum memuat.
Future<_Hasil> _pasangKartu(
  WidgetTester tester, {
  List<Kabar> umum = const [],
  List<Kabar> program = const [],
  List<JawabanKabar> jawaban = const [],
  BacaanKabar? bacaan,
  bool isiUmum = true,
  Object? galat,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
}) async {
  aturLayar(tester, lebar, tinggi);
  final repo = FakeRepoBimbel()
    ..isiProgram(idProgramContoh, programContoh())
    ..isiKabarProgram(idProgramContoh, program)
    ..isiJawabanSaya(idProgramContoh, uidPesertaContoh, jawaban)
    ..isiBacaanKabar(uidPesertaContoh, bacaan);
  if (isiUmum) repo.isiKabarUmum(umum);
  if (galat != null) repo.gagal(KunciRepo.kabarUmum, galat);
  addTearDown(repo.tutup);
  final router = GoRouter(
    initialLocation: Rute.beranda,
    routes: [
      GoRoute(
        path: Rute.beranda,
        builder: (context, state) => Scaffold(
          appBar: AppBar(title: const Text('Beranda'), actions: const [LoncengKabar()]),
          body: ListView(padding: const EdgeInsets.all(16), children: const [KartuKabarTerbaru()]),
        ),
      ),
      GoRoute(path: Rute.kabar, builder: (context, state) => const Scaffold(body: Text('halaman kabar'))),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        ...overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uidPesertaContoh, sekarang: sekarangKabar, pendaftaranKabar: [pendaftarKabar()]),
        penggunaProvider.overrideWith((ref) => Stream<Pengguna?>.value(penggunaKabar)),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (router: router, repo: repo);
}

Finder _baris(Kabar k) => find.byKey(ValueKey('kabar-terbaru-${k.kunciBacaan}'));

String _jalur(GoRouter router) => router.state.uri.path;

/// Kartu tidak tampil dan tidak memakan tempat (anak daftar setinggi nol dianggap di luar layar, jadi dicari tanpa
/// `skipOffstage`).
void _tersembunyi(WidgetTester tester) {
  expect(find.text(_judul, skipOffstage: false), findsNothing);
  expect(find.text('Lihat semua kabar', skipOffstage: false), findsNothing);
  expect(tester.getSize(find.byType(KartuKabarTerbaru, skipOffstage: false)).height, 0);
}

void main() {
  setUpAll(siapkanLokal);

  group('kartu Kabar terbaru', () {
    testWidgets('paling banyak tiga kabar terbaru, terbaru di atas, termasuk kabar program', (tester) async {
      final k1 = _kabar('k1', _maret(20));
      final k2 = _kabar('k2', _maret(22));
      final p3 = _kabar('p3', _maret(24), programId: idProgramContoh);
      final k4 = _kabar('k4', _maret(25));
      await _pasangKartu(tester, umum: [k1, k2, k4], program: [p3]);
      expect(find.text(_judul), findsOneWidget);
      expect(find.text('Info k1'), findsNothing, reason: 'kabar keempat (paling lama) tidak tampil');
      final y = [for (final k in [k4, p3, k2]) tester.getTopLeft(_baris(k)).dy];
      expect(y, orderedEquals([...y]..sort()), reason: 'terbaru di atas');
      // Tanggal singkat sama dengan halaman Kabar.
      expect(find.descendant(of: _baris(k4), matching: find.text('25 Mar 2027, 07.00 WIB')), findsOneWidget);
    });

    testWidgets('penanda Baru mengikuti aturan lonceng dan kartu tidak menandai kabar sudah dilihat', (tester) async {
      final k1 = _kabar('k1', _maret(20));
      final k2 = _kabar('k2', _maret(22));
      final k3 = _kabar('k3', _maret(24));
      final k4 = _kabar('k4', _maret(25));
      // Formulir terbaru yang sudah diisi tidak terhitung baru walau terbit sesudah terakhir dilihat.
      final f5 = formulirKabar('f5', mulai: DateTime.utc(2027, 3, 25, 12), popup: false);
      final h = await _pasangKartu(
        tester,
        umum: [k1, k2, k3, k4],
        program: [f5],
        jawaban: [jawabanKabar('f5')],
        bacaan: BacaanKabar(terakhirDilihat: _maret(23)),
      );
      expect(find.byTooltip('Kabar, 2 baru'), findsOneWidget);
      expect(find.text('Baru'), findsNWidgets(2));
      for (final k in [k4, k3]) {
        expect(find.descendant(of: _baris(k), matching: find.text('Baru')), findsOneWidget, reason: k.id);
      }
      expect(find.descendant(of: _baris(f5), matching: find.text('Baru')), findsNothing);
      expect(find.text('Info k2'), findsNothing);
      expect(h.repo.bacaanDitulis, isEmpty);
    });

    testWidgets('tanpa dokumen bacaan semua kabar dihitung baru, seperti lonceng', (tester) async {
      await _pasangKartu(tester, umum: [_kabar('k1', _maret(20)), _kabar('k2', _maret(22))]);
      expect(find.byTooltip('Kabar, 2 baru'), findsOneWidget);
      expect(find.text('Baru'), findsNWidgets(2));
    });

    testWidgets('tidak tampil tanpa kabar, selama memuat, dan saat gagal', (tester) async {
      await _pasangKartu(tester);
      _tersembunyi(tester);
      await _pasangKartu(tester, isiUmum: false);
      _tersembunyi(tester);
      await _pasangKartu(tester, galat: const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      _tersembunyi(tester);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsNothing);
      // Kabar yang belum tayang atau sudah ditarik tidak dihitung.
      await _pasangKartu(
        tester,
        umum: [
          _kabar('nanti', DateTime.utc(2027, 4, 1)),
          Kabar(id: 'draf', judul: 'Draf', mulai: _maret(20), status: StatusKabar.draf),
        ],
      );
      _tersembunyi(tester);
    });

    testWidgets('Lihat semua kabar dan mengetuk baris membuka /kabar tanpa menulis bacaan', (tester) async {
      final k1 = _kabar('k1', _maret(20));
      final h = await _pasangKartu(tester, umum: [k1]);
      await tester.tap(find.text('Lihat semua kabar'));
      await tester.pumpAndSettle();
      expect(_jalur(h.router), Rute.kabar);
      expect(find.text('halaman kabar'), findsOneWidget);
      h.router.go(Rute.beranda);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Info k1'));
      await tester.pumpAndSettle();
      expect(_jalur(h.router), Rute.kabar);
      expect(h.repo.bacaanDitulis, isEmpty);
    });

    for (final jumlah in [1, 2]) {
      testWidgets('dibacakan per baris: judul kartu, tiap kabar, dan Lihat semua kabar terpisah, $jumlah kabar', (tester) async {
        final semantik = tester.ensureSemantics();
        final kabar = [for (var i = 1; i <= jumlah; i++) _kabar('k$i', _maret(20 + i))];
        await _pasangKartu(tester, umum: kabar);
        for (final k in kabar) {
          final baris = find.semantics.byLabel(RegExp('Info ${k.id}')).evaluate().single;
          expect(kotakSimpul(baris), rectMoreOrLessEquals(tester.getRect(_baris(k))), reason: 'sasaran ${k.id} sebesar barisnya');
          expect(baris.label, isNot(contains(_judul)));
          final isi = <String>[];
          void kumpulkan(SemanticsNode n) => n.visitChildren((anak) {
            isi.add(anak.label);
            kumpulkan(anak);
            return true;
          });
          kumpulkan(baris);
          expect(isi, isNot(contains('Lihat semua kabar')), reason: 'tombol lain di dalam tombol tidak ditemukan pembaca layar');
        }
        semantik.dispose();
      });
    }

    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
          const panjang = 'Pengumuman jadwal tryout akbar dan pembagian ruang untuk seluruh peserta kelas reguler dan intensif';
          await _pasangKartu(
            tester,
            umum: [for (var i = 1; i <= 3; i++) _kabar('k$i', _maret(20 + i), judul: '$panjang $i')],
            lebar: lebar,
            tinggi: tinggi,
            skala: skala,
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Baru'), findsNWidgets(3));
          await tester.scrollUntilVisible(find.text('Lihat semua kabar'), 100);
          final tombol = tester.getSize(find.ancestor(of: find.text('Lihat semua kabar'), matching: find.bySubtype<ButtonStyleButton>()));
          expect(tombol.height, greaterThanOrEqualTo(48));
          expect(tester.getSize(_baris(_kabar('k1', _maret(21)))).height, greaterThanOrEqualTo(48));
        });
      }
    }
  });

  group('letak di beranda', () {
    testWidgets('peserta, layar sempit: di bawah pertemuan berikutnya, di atas poin', (tester) async {
      final repo = FakeRepoBimbel();
      peserta.isiBeranda(repo);
      repo
        ..isiKabarUmum(_kabarLama())
        ..isiBacaanKabar(uidPesertaContoh, null);
      await peserta.pasangBeranda(tester, repo: repo, tinggi: peserta.tinggiPenuh);
      expect(find.text(_judul), findsOneWidget);
      final y = tester.getTopLeft(find.text(_judul)).dy;
      expect(y, greaterThan(tester.getTopLeft(find.text('Pertemuan berikutnya')).dy));
      expect(y, lessThan(tester.getTopLeft(find.text('Poin dan peringkat')).dy));
    });

    testWidgets('peserta, layar lebar: di puncak kolom kanan, di atas poin', (tester) async {
      final repo = FakeRepoBimbel();
      peserta.isiBeranda(repo);
      repo
        ..isiKabarUmum(_kabarLama())
        ..isiBacaanKabar(uidPesertaContoh, null);
      await peserta.pasangBeranda(tester, repo: repo, lebar: 1280, tinggi: peserta.tinggiPenuh);
      final kabar = tester.getTopLeft(find.text(_judul));
      final poin = tester.getTopLeft(find.text('Poin dan peringkat'));
      expect(kabar.dx, poin.dx);
      expect(kabar.dy, lessThan(poin.dy));
      expect(kabar.dx, greaterThan(tester.getTopLeft(find.text('Jadwal terdekat')).dx));
    });

    for (final (lebar, _) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('peserta tanpa overflow pada lebar $lebar, skala teks $skala', (tester) async {
          final repo = FakeRepoBimbel();
          peserta.isiBeranda(repo);
          repo
            ..isiKabarUmum([for (var i = 1; i <= 4; i++) _kabar('k$i', DateTime.utc(2027, 2, 20 + i), judul: 'Pengumuman penting nomor $i untuk semua peserta')])
            ..isiBacaanKabar(uidPesertaContoh, null);
          await peserta.pasangBeranda(tester, repo: repo, lebar: lebar, tinggi: peserta.tinggiPenuh, skala: skala);
          expect(find.text(_judul), findsOneWidget);
          expect(find.text('Baru'), findsNWidgets(3));
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('peserta tanpa kabar: beranda tetap sama tanpa kartu', (tester) async {
      final repo = FakeRepoBimbel();
      peserta.isiBeranda(repo);
      repo
        ..isiKabarUmum(const [])
        ..isiBacaanKabar(uidPesertaContoh, null);
      await peserta.pasangBeranda(tester, repo: repo, tinggi: peserta.tinggiPenuh);
      _tersembunyi(tester);
      expect(find.text('Poin dan peringkat'), findsOneWidget);
    });

    testWidgets('tentor: di bawah slot mengajar, di atas Soal saya', (tester) async {
      final repo = FakeRepoBimbel();
      tentor.isiDasbor(repo);
      tentor.isiMateriKosong(repo);
      repo
        ..isiBankSoalSaya(uidTentorContoh, const [])
        ..isiKabarUmum(_kabarLama())
        ..isiBacaanKabar(uidTentorContoh, null);
      await tentor.pasangBeranda(tester, repo: repo, tinggi: 4000);
      expect(find.text(_judul), findsOneWidget);
      final y = tester.getTopLeft(find.text(_judul)).dy;
      expect(y, greaterThan(tester.getTopLeft(find.text('Slot mengajarmu')).dy));
      expect(y, greaterThan(tester.getBottomLeft(find.text('Kelas A · Pengetahuan Kuantitatif')).dy));
      expect(y, lessThan(tester.getTopLeft(find.text('Soal saya').first).dy));
      expect(tester.takeException(), isNull);
    });

    testWidgets('fasilitator: di bawah kartu pertemuan', (tester) async {
      final env = fasilitator.LingkunganUji();
      env.isiDasar();
      env.isiPertemuanSaya('A_pu_1');
      env.repo
        ..isiKabarUmum(_kabarLama())
        ..isiBacaanKabar(uidFasilitatorContoh, null);
      await env.pasang(tester, lokasi: '/beranda', tinggi: 3000);
      expect(find.text(_judul), findsOneWidget);
      expect(tester.getTopLeft(find.text(_judul)).dy, greaterThan(tester.getBottomLeft(find.text('Penalaran Umum, kelas A')).dy));
      expect(tester.takeException(), isNull);
    });

    Future<GoRouter> pasangPengarah(WidgetTester tester, {List<Kabar>? umum, double lebar = 390, double tinggi = 844, double skala = 1.0}) async {
      final repo = FakeRepoBimbel()
        ..isiKeanggotaan(uidPesertaContoh, rute.anggotaMenunggu(PeranProgram.peserta))
        ..isiProgram(idProgramContoh, programContoh())
        ..isiKabarUmum(umum ?? _kabarLama())
        ..isiBacaanKabar(uidPesertaContoh, null);
      addTearDown(repo.tutup);
      final router = GoRouter(
        initialLocation: Rute.beranda,
        routes: [
          GoRoute(path: Rute.beranda, builder: (context, state) => const Scaffold(body: HalamanBeranda())),
          GoRoute(path: Rute.kabar, builder: (context, state) => const Scaffold(body: Text('halaman kabar'))),
        ],
      );
      await rute.pasangRouter(
        tester,
        router,
        [
          ...overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uidPesertaContoh, sekarang: rute.waktuAktif),
          rute.penggunaPalsu(rute.penggunaContoh()),
        ],
        lebar: lebar,
        tinggi: tinggi,
        skala: skala,
      );
      return router;
    }

    testWidgets('kartu pengarah (pendaftaran ditinjau): kabar umum di bawah kartu, membuka /kabar', (tester) async {
      final router = await pasangPengarah(tester);
      expect(find.text('Pendaftaranmu sedang ditinjau panitia'), findsOneWidget);
      expect(find.text(_judul), findsOneWidget);
      expect(tester.getTopLeft(find.text(_judul)).dy, greaterThan(tester.getBottomLeft(find.text('Batalkan pendaftaran')).dy));
      await tester.scrollUntilVisible(find.text('Lihat semua kabar'), 100);
      await tester.tap(find.text('Lihat semua kabar'));
      await tester.pumpAndSettle();
      expect(_jalur(router), Rute.kabar);
    });

    testWidgets('kartu pengarah tanpa kabar: hanya kartu pengarah', (tester) async {
      await pasangPengarah(tester, umum: const []);
      expect(find.text('Pendaftaranmu sedang ditinjau panitia'), findsOneWidget);
      _tersembunyi(tester);
    });

    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('kartu pengarah tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
          await pasangPengarah(tester, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(tester.takeException(), isNull);
          await tester.scrollUntilVisible(find.text('Lihat semua kabar'), 100);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
