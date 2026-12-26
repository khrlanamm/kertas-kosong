import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/admin/halaman_qr_seminar.dart';
import 'package:portal/halaman/bimbel/fasilitator/penyedia_fasilitator.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/tema.dart' show buatTema;
import 'package:portal/util/bimbel/layar_nyala.dart' show layarNyalaProvider;
import 'package:portal/widget/bimbel/kode_qr.dart';
import 'package:portal/widget/lonceng_kabar.dart';

import '../bantu/bantu_seminar.dart';
import '../bantu/bantu_telusur.dart' show garisFokusTombol, paragraf;
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../fasilitator/bantu_fasilitator.dart'
    show JamUji, LayarNyalaPalsu, asalUji, jawabanKode, ketuk, penggunaPalsu, siapkanLokal, skalaTeks, ukuranLayar;

/// Batas absen fixture "seminar dengan absen dibuka" (12.00 WIB).
final DateTime _sampai = DateTime.utc(2027, 3, 6, 5);

/// Lingkungan layar QR seminar: repo, fungsi, jam server yang bisa dimajukan, dan wake lock palsu.
class _Env {
  _Env({ProgramBimbel? program, List<PendaftarProgram>? pendaftar}) {
    repo
      ..isiProgram(idSeminar, program ?? seminarContoh())
      ..isiPendaftarProgram(idSeminar, pendaftar ?? pendaftarSeminarContoh());
    fungsi.aturDengan(Kontrak.callableKodeAbsen, (_) => jawabanKode(sekarangMs: jam.ms, bukaKe: bukaKeKode, absenSampaiMs: _sampai.millisecondsSinceEpoch));
  }

  /// `bukaKe` jawaban `kodeAbsen` (naik setelah putar ulang).
  int bukaKeKode = 1;

  final FakeRepoBimbel repo = FakeRepoBimbel();
  final FakeFungsiBimbel fungsi = FakeFungsiBimbel();
  final LayarNyalaPalsu layar = LayarNyalaPalsu();
  final JamUji jam = JamUji(sekarangSeminar);
  late GoRouter router;

  List<PanggilanFungsi> presensi(String aksi) => fungsi.panggilanUntuk(Kontrak.callableKelolaPresensi, aksi: aksi);

  Future<void> pasang(WidgetTester tester, {bool admin = true, double lebar = 1280, double tinggi = 800, double skala = 1}) async {
    tester.view.physicalSize = Size(lebar, tinggi);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(repo.tutup);
    addTearDown(jam.tutup);
    router = GoRouter(
      initialLocation: '/admin/program/$idSeminar/qr',
      routes: [
        GoRoute(path: '/admin/program/:id', builder: (context, state) => Scaffold(body: Text('Editor palsu ${state.uri}'))),
        GoRoute(path: '/admin/program/:id/qr', builder: (context, state) => HalamanQrSeminar(programId: state.pathParameters['id']!)),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          ...overrideBimbel(repo: repo, fungsi: fungsi, uid: uidAdminContoh),
          penggunaPalsu(uidAdminContoh, admin: admin),
          ...jam.override,
          layarNyalaProvider.overrideWithValue(layar),
          asalAplikasiProvider.overrideWithValue(asalUji),
        ],
        child: MaterialApp.router(
          theme: temaUji,
          routerConfig: router,
          builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

String? _dataQr(WidgetTester tester) => tester.widgetList<KodeQr>(find.byType(KodeQr)).firstOrNull?.data;

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

void main() {
  setUpAll(() async {
    await siapkanLokal();
    await muatFontPortal();
  });

  testWidgets('judul bilah utuh di ponsel 320 px, di sebelah lonceng dan menu akun', (tester) async {
    temaUji = buatTema();
    addTearDown(() => temaUji = null);
    final env = _Env();
    env.repo
      ..isiKabarUmum(const [])
      ..isiBacaanKabar(uidAdminContoh, null);
    await env.pasang(tester, lebar: 320, tinggi: 640);
    expect(tester.getSize(find.byType(LoncengKabar)).width, greaterThan(0));
    expect(paragraf(tester, find.descendant(of: find.byType(AppBar), matching: find.textContaining('QR seminar'))).didExceedMaxLines, isFalse);
  });

  group('akses', () {
    testWidgets('bukan admin: ditolak tanpa panggilan server dan tanpa wake lock', (tester) async {
      final env = _Env();
      await env.pasang(tester, admin: false);
      expect(find.text('Hanya admin'), findsOneWidget);
      expect(find.byType(KodeQr), findsNothing);
      expect(find.text('Citra Dewi'), findsNothing);
      expect(env.fungsi.panggilanUntuk(Kontrak.callableKodeAbsen), isEmpty);
      expect(env.layar.dinyalakan, 0);
    });

    testWidgets('program bimbel: bukan seminar', (tester) async {
      final env = _Env(program: programContoh(id: idSeminar));
      await env.pasang(tester);
      expect(find.text('Bukan seminar'), findsOneWidget);
      expect(env.fungsi.panggilanUntuk(Kontrak.callableKodeAbsen), isEmpty);
    });

    testWidgets('program tidak ditemukan', (tester) async {
      final env = _Env()..repo.isiProgram(idSeminar, null);
      await env.pasang(tester);
      expect(find.text('Program tidak ditemukan'), findsOneWidget);
    });
  });

  group('terbuka', () {
    testWidgets('QR seminar tanpa s, kode, statistik, dan daftar hadir berdampingan di layar lebar', (tester) async {
      final env = _Env();
      await env.pasang(tester);
      expect(env.fungsi.panggilanUntuk(Kontrak.callableKodeAbsen).first.data, {'programId': idSeminar});
      expect(find.text('123 456'), findsOneWidget);
      final url = _dataQr(tester)!;
      expect(url, startsWith('$asalUji/absen?p=$idSeminar&k='));
      expect(url, isNot(contains('s=')));
      expect(find.text('Absen terbuka sampai 12.00 WIB.'), findsOneWidget);
      expect(find.text('2 dari 4 peserta sudah hadir'), findsOneWidget);
      expect(find.text('Citra Dewi'), findsOneWidget);
      // Layar lebar: QR di kiri, daftar di kanan.
      expect(tester.getCenter(find.byType(KodeQr)).dx, lessThan(tester.getTopLeft(find.text('Citra Dewi')).dx));
      expect(env.layar.dinyalakan, 1);
    });

    testWidgets('layar sempit: judul, tombol absen, QR, lalu daftar', (tester) async {
      final env = _Env();
      await env.pasang(tester, lebar: 390, tinggi: 844);
      expect(find.byType(KodeQr), findsOneWidget);
      // Tombol Buka/Tutup absen terjangkau tanpa menggulir melewati QR.
      final atasTombol = tester.getTopLeft(_tombol('Tutup absen')).dy;
      expect(atasTombol, greaterThan(tester.getBottomLeft(find.text(seminarContoh().judul)).dy));
      expect(atasTombol, lessThan(tester.getTopLeft(find.byType(KodeQr)).dy));
      expect(atasTombol, lessThan(844), reason: 'terlihat tanpa menggulir');
      await tester.dragUntilVisible(find.text('Citra Dewi'), find.byType(CustomScrollView).first, const Offset(0, -300));
      expect(tester.getTopLeft(find.text('Citra Dewi')).dy, greaterThan(tester.getBottomLeft(find.byType(KodeQr)).dy));
    });

    testWidgets('penjelasan mode layar bersama di balik ikon info', (tester) async {
      final env = _Env();
      await env.pasang(tester, lebar: 390, tinggi: 844);
      expect(find.textContaining('aman untuk proyektor'), findsNothing);
      await ketuk(tester, find.byTooltip('Tentang mode layar bersama'));
      expect(find.textContaining('tanpa nama peserta, jadi aman untuk proyektor'), findsOneWidget);
      expect(find.textContaining('Pantau daftar hadir dari perangkat lain.'), findsOneWidget);
      expect(find.textContaining('Tekan F11 (di Mac: Control + Command + F) supaya browser memenuhi layar; QR ikut membesar.'), findsOneWidget);
      await ketuk(tester, _tombol('Tutup').last);
      expect(find.textContaining('aman untuk proyektor'), findsNothing);
      expect(find.byType(KodeQr), findsOneWidget, reason: 'tetap di layar QR, bukan mode layar bersama');
      expect(_tombol('Tutup absen'), findsOneWidget);
    });

    testWidgets('mode layar bersama: hanya QR, kode, dan angka hadir; tanpa nama; angka mengikuti aliran', (tester) async {
      final env = _Env();
      await env.pasang(tester);
      await ketuk(tester, _tombol('Mode layar bersama'));
      expect(find.byType(KodeQr), findsOneWidget);
      expect(find.text('123 456'), findsOneWidget);
      expect(find.text('2 dari 4 hadir'), findsOneWidget);
      for (final d in pendaftarSeminarContoh()) {
        expect(find.text(d.nama), findsNothing, reason: d.nama);
      }
      expect(find.textContaining('SMA Negeri'), findsNothing);
      expect(_tombol('Tandai hadir'), findsNothing);
      expect(_tombol('Tutup absen'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      env.repo.isiPendaftarProgram(idSeminar, [
        for (final d in pendaftarSeminarContoh())
          d.uid == 'u-dodi' ? pendaftarSeminar(uid: 'u-dodi', nama: 'Dodi Pratama', hadir: (waktu: sekarangSeminar, cara: CaraHadir.kode)) : d,
      ]);
      await tester.pumpAndSettle();
      expect(find.text('3 dari 4 hadir'), findsOneWidget);
      await ketuk(tester, find.byTooltip('Keluar dari mode layar bersama'));
      expect(find.text('Citra Dewi'), findsOneWidget);
    });

    // Laptop kecil dengan bilah browser, proyektor, laptop layar penuh, proyektor lama, dan layar besar.
    for (final (lebar, tinggi, terkecil) in const [(1366.0, 650.0, 450.0), (1280.0, 720.0, 450.0), (1366.0, 768.0, 550.0), (1024.0, 768.0, 550.0), (1920.0, 1080.0, 850.0)]) {
      testWidgets('mode layar bersama ${lebar.toInt()}x${tinggi.toInt()}: QR memenuhi tinggi layar, semuanya terlihat tanpa menggulir (A-214)', (tester) async {
        temaUji = buatTema();
        addTearDown(() => temaUji = null);
        final env = _Env();
        await env.pasang(tester, lebar: lebar, tinggi: tinggi);
        final biasa = tester.getSize(find.byType(KodeQr)).width;
        await ketuk(tester, _tombol('Mode layar bersama'));
        final qr = tester.getRect(find.byType(KodeQr));
        expect(qr.width, greaterThanOrEqualTo(terkecil));
        expect(qr.width, greaterThan(biasa), reason: 'mode untuk proyektor tidak lebih kecil daripada tampilan biasa');
        expect(tester.getRect(find.text('123 456')).left, greaterThan(qr.right));
        final layar = Offset.zero & Size(lebar, tinggi);
        for (final f in [find.text(seminarContoh().judul), find.byType(KodeQr), find.text('123 456'), find.textContaining('Kode berganti dalam'), find.byKey(const ValueKey('hadir-proyektor'))]) {
          final r = tester.getRect(f);
          expect(layar.expandToInclude(r), layar, reason: '$f di $r');
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('mode layar bersama: ponsel lanskap tidak berubah, tablet dan ponsel tegak memakai lebar layarnya (A-214)', (tester) async {
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      for (final (lebar, tinggi, sisi) in const [(844.0, 390.0, 190.0), (768.0, 1024.0, 480.0), (390.0, 844.0, 324.0)]) {
        final env = _Env();
        await env.pasang(tester, lebar: lebar, tinggi: tinggi);
        await ketuk(tester, _tombol('Mode layar bersama'));
        expect(tester.getSize(find.byType(KodeQr)).width, sisi, reason: '${lebar}x$tinggi');
      }
    });

    testWidgets('tampilan biasa: ukuran QR tetap (A-214)', (tester) async {
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      for (final (lebar, tinggi, sisi) in const [(1366.0, 650.0, 294.0), (1280.0, 720.0, 364.0), (390.0, 844.0, 300.0)]) {
        final env = _Env();
        await env.pasang(tester, lebar: lebar, tinggi: tinggi);
        expect(tester.getSize(find.byType(KodeQr)).width, sisi, reason: '${lebar}x$tinggi');
      }
    });

    testWidgets('mode layar bersama: garis fokus papan ketik tombol keluarnya putih di latar gelap', (tester) async {
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      final env = _Env();
      await env.pasang(tester);
      await ketuk(tester, _tombol('Mode layar bersama'));
      expect(await garisFokusTombol(tester, 'Keluar dari mode layar bersama'), (Colors.white, 3.0));
    });

    testWidgets('statistik dan daftar mengikuti aliran pendaftar', (tester) async {
      final env = _Env();
      await env.pasang(tester);
      env.repo.isiPendaftarProgram(idSeminar, [
        ...pendaftarSeminarContoh(),
        pendaftarSeminar(uid: 'u-fani', nama: 'Fani Rahma', hadir: (waktu: sekarangSeminar, cara: CaraHadir.qr)),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('3 dari 5 peserta sudah hadir'), findsOneWidget);
      expect(find.text('QR 2'), findsOneWidget);
    });

    testWidgets('Tandai hadir dari layar QR memanggil hadirSeminar', (tester) async {
      final env = _Env();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {'status': 'berhasil'}, aksi: Kontrak.aksiKelolaPresensiHadirSeminar);
      await env.pasang(tester);
      await ketuk(tester, find.descendant(of: find.byKey(const ValueKey('hadir-u-citra')), matching: _tombol('Tandai hadir')));
      expect(env.presensi(Kontrak.aksiKelolaPresensiHadirSeminar).single.data, {'aksi': 'hadirSeminar', 'programId': idSeminar, 'uid': 'u-citra'});
    });

    testWidgets('Tutup absen minta konfirmasi lalu memanggil tutupSeminar dan QR hilang', (tester) async {
      final env = _Env();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {'ditutup': true}, aksi: Kontrak.aksiKelolaPresensiTutupSeminar);
      await env.pasang(tester);
      await ketuk(tester, _tombol('Tutup absen'));
      expect(find.text('Tutup absen?'), findsOneWidget);
      await ketuk(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Tutup absen')));
      expect(env.presensi(Kontrak.aksiKelolaPresensiTutupSeminar).single.data, {'aksi': 'tutupSeminar', 'programId': idSeminar});
      expect(find.byType(KodeQr), findsNothing);
      expect(find.text('Absen ditutup'), findsOneWidget);
    });

    testWidgets('Putar ulang kode memanggil bukaSeminar dengan rotasi lalu mengambil kode baru', (tester) async {
      final env = _Env();
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {'absenDibuka': true, 'absenSampaiMs': _sampai.millisecondsSinceEpoch, 'bukaKe': 2}, aksi: Kontrak.aksiKelolaPresensiBukaSeminar);
      await env.pasang(tester);
      final sebelum = env.fungsi.panggilanUntuk(Kontrak.callableKodeAbsen).length;
      env.bukaKeKode = 2;
      await ketuk(tester, _tombol('Putar ulang kode'));
      await ketuk(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Putar ulang')));
      expect(env.presensi(Kontrak.aksiKelolaPresensiBukaSeminar).single.data, {'aksi': 'bukaSeminar', 'programId': idSeminar, 'rotasi': true});
      expect(env.fungsi.panggilanUntuk(Kontrak.callableKodeAbsen).length, greaterThan(sebelum));
    });

    testWidgets('sambungan putus: QR tetap tampil dengan batas berlakunya, lalu kartu galat, lalu pulih (A-214)', (tester) async {
      final env = _Env();
      await env.pasang(tester);
      Future<void> maju(Duration d) async {
        env.jam.maju(d);
        await tester.pump();
        await tester.pump();
      }

      final kodeAsli = jawabanKode(sekarangMs: env.jam.ms + 7 * 60000, absenSampaiMs: _sampai.millisecondsSinceEpoch);
      env.fungsi.aturGalat(Kontrak.callableKodeAbsen, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      await maju(const Duration(minutes: 3));
      expect(find.byType(KodeQr), findsOneWidget);
      // Jam tes 08.00 WIB: jendela terakhir mulai 08.05 dan diterima sampai 08.07.
      expect(find.textContaining('QR dan kode di layar ini tetap berganti dan masih bisa dipakai sampai pukul 08.07 WIB.'), findsOneWidget);
      await ketuk(tester, _tombol('Mode layar bersama'));
      expect(find.textContaining('QR dan kode di layar ini tetap berganti dan masih bisa dipakai sampai pukul 08.07 WIB.'), findsOneWidget);

      await maju(const Duration(minutes: 4));
      expect(find.byType(KodeQr), findsNothing);
      expect(find.text('Kode belum bisa dimuat. ${GalatBimbel.pesanTakTerjangkau}'), findsOneWidget);
      env.fungsi.atur(Kontrak.callableKodeAbsen, kodeAsli);
      await ketuk(tester, _tombol('Coba lagi'));
      expect(find.byType(KodeQr), findsOneWidget);
      expect(find.textContaining('belum bisa'), findsNothing);
    });

    testWidgets('batas absen lewat: layar berpindah sendiri ke tertutup', (tester) async {
      final env = _Env();
      await env.pasang(tester);
      expect(find.byType(KodeQr), findsOneWidget);
      env.jam.maju(const Duration(hours: 4, minutes: 1));
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byType(KodeQr), findsNothing);
    });
  });

  group('tertutup', () {
    testWidgets('program ditandai selesai selagi QR tampil: QR dan kodenya hilang saat itu juga (A-210)', (tester) async {
      final env = _Env();
      await env.pasang(tester);
      expect(find.byType(KodeQr), findsOneWidget);
      // Server menulis status dan menutup absennya dalam satu transaksi.
      env.repo.isiProgram(idSeminar, seminarContoh(timpa: {'status': 'selesai', 'absenDibuka': false, 'absenSampai': Timestamp.fromDate(sekarangSeminar)}));
      await tester.pumpAndSettle();
      expect(find.byType(KodeQr), findsNothing);
      expect(find.text('Absen ditutup'), findsOneWidget);
      expect(find.text('Program sudah selesai. Absen tidak bisa dibuka lagi, tetapi daftar hadir masih bisa diperbaiki.'), findsOneWidget);
    });

    testWidgets('belum pernah dibuka: Buka absen memanggil bukaSeminar lalu QR tampil', (tester) async {
      final env = _Env(program: seminarBelumAbsen());
      env.fungsi.atur(Kontrak.callableKelolaPresensi, {'absenDibuka': true, 'absenSampaiMs': _sampai.millisecondsSinceEpoch, 'bukaKe': 1}, aksi: Kontrak.aksiKelolaPresensiBukaSeminar);
      await env.pasang(tester);
      expect(find.text('Absen belum dibuka'), findsOneWidget);
      expect(find.byType(KodeQr), findsNothing);
      expect(env.fungsi.panggilanUntuk(Kontrak.callableKodeAbsen), isEmpty);
      await ketuk(tester, _tombol('Buka absen'));
      expect(env.presensi(Kontrak.aksiKelolaPresensiBukaSeminar).single.data, {'aksi': 'bukaSeminar', 'programId': idSeminar});
      expect(find.byType(KodeQr), findsOneWidget);
      expect(find.text('Absen dibuka.'), findsOneWidget);
    });

    testWidgets('program selesai: tanpa tombol buka, dan disebut bahwa daftar hadir masih bisa diperbaiki (A-200)', (tester) async {
      final env = _Env(program: seminarContoh(timpa: {'status': 'selesai', 'absenDibuka': false}));
      await env.pasang(tester);
      expect(find.text('Program sudah selesai. Absen tidak bisa dibuka lagi, tetapi daftar hadir masih bisa diperbaiki.'), findsOneWidget);
      expect(find.textContaining('hanya untuk dilihat'), findsNothing);
      expect(_tombol('Buka absen'), findsNothing);
    });

    testWidgets('data peserta sudah dibersihkan: hanya untuk dilihat', (tester) async {
      final env = _Env(program: seminarContoh(timpa: {'status': 'selesai', 'absenDibuka': false, 'dataDihapus': Timestamp.fromDate(sekarangSeminar)}));
      await env.pasang(tester);
      expect(find.text('Program sudah selesai. Layar ini hanya untuk dilihat.'), findsOneWidget);
    });

    testWidgets('dibuka langsung tanpa riwayat: tombol kembali ke langkah Absen di editor', (tester) async {
      final env = _Env(program: seminarBelumAbsen());
      await env.pasang(tester);
      await ketuk(tester, find.byType(BackButton));
      expect(env.router.state.uri.toString(), '/admin/program/$idSeminar?tab=absen');
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        final nama = '${lebar.toInt()}x${tinggi.toInt()} skala $skala';

        testWidgets('terbuka dengan daftar hadir, $nama', (tester) async {
          final env = _Env();
          await env.pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(tester.takeException(), isNull);
          expect(find.byType(KodeQr), findsOneWidget);
          await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -3000));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });

        testWidgets('belum dibuka, $nama', (tester) async {
          final env = _Env(program: seminarBelumAbsen());
          await env.pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(tester.takeException(), isNull);
          expect(_tombol('Buka absen'), findsOneWidget);
        });

        testWidgets('mode layar bersama, $nama', (tester) async {
          final env = _Env();
          await env.pasang(tester, lebar: lebar, tinggi: tinggi, skala: skala);
          await ketuk(tester, _tombol('Mode layar bersama'));
          expect(tester.takeException(), isNull);
          expect(find.text('123 456'), findsOneWidget);
          expect(find.text('2 dari 4 hadir'), findsOneWidget);
        });
      }
    }
  });
}
