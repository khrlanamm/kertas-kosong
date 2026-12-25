import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, Directionality, SizedBox, Text, TextDirection;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:portal/app.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/rute.dart';
import 'package:portal/util/bimbel/jam_server.dart';

import 'bantu/fake_fungsi_bimbel.dart';
import 'bantu/fixture_bimbel.dart';

/// Jam perangkat palsu yang bisa digeser dan membaca urutan nilai: tiap pembacaan mengambil nilai berikutnya bila ada.
class JamPalsu {
  JamPalsu(this.sekarangMs);

  int sekarangMs;
  final List<int> antrean = [];

  DateTime baca() {
    final ms = antrean.isNotEmpty ? antrean.removeAt(0) : sekarangMs;
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }
}

const _belumMasuk = GalatBimbel(kode: 'unauthenticated', pesan: 'Silakan masuk terlebih dahulu.');

void main() {
  group('JamServer', () {
    test('sebelum selaras: selisih nol dan sekarang() = jam perangkat', () {
      final jam = JamPalsu(1000000);
      final j = JamServer(jam.baca);
      expect(j.selisih, Duration.zero);
      expect(j.sudahSelaras, isFalse);
      expect(j.sekarangMs, 1000000);
    });

    test('sekarang() = jam() + selisih, dan mengikuti jam perangkat', () {
      final jam = JamPalsu(1000000);
      final j = JamServer(jam.baca, selisihAwal: const Duration(seconds: 90));
      expect(j.sekarangMs, 1000000 + 90000);
      jam.sekarangMs += 5000;
      expect(j.sekarangMs, 1000000 + 90000 + 5000);
    });

    test('selaraskan memakai titik tengah putaran: selisih = server - (t0 + t1) / 2', () async {
      final jam = JamPalsu(0)..antrean.addAll([1000, 1200]); // t0 = 1000, t1 = 1200, putaran 200 ms
      final j = JamServer(jam.baca);
      await j.selaraskan(() async => 5000);
      expect(j.selisih, const Duration(milliseconds: 3900)); // 5000 - 1100
      expect(j.sudahSelaras, isTrue);
      // Setelah selaras, pembacaan jam berikutnya = perangkat + selisih.
      jam.sekarangMs = 2000;
      expect(j.sekarangMs, 2000 + 3900);
    });

    test('jam perangkat tertinggal dan mendahului keduanya terukur dengan tanda yang benar', () async {
      final tertinggal = JamServer(JamPalsu(0).baca);
      await tertinggal.selaraskan(() async => 60000);
      expect(tertinggal.selisih, const Duration(seconds: 60));

      final mendahului = JamServer(JamPalsu(100000).baca);
      await mendahului.selaraskan(() async => 40000);
      expect(mendahului.selisih, const Duration(seconds: -60));
      expect(mendahului.sekarangMs, 40000);
    });

    test('putaran ganjil dibulatkan ke milidetik terdekat', () async {
      final jam = JamPalsu(0)..antrean.addAll([1000, 1001]); // titik tengah 1000,5
      final j = JamServer(jam.baca);
      await j.selaraskan(() async => 2000);
      expect(j.selisih.inMilliseconds, 1000); // 2000 - 1000,5 = 999,5 dibulatkan 1000
    });

    test('galat jaringan diteruskan dan selisih lama dipertahankan', () async {
      final jam = JamPalsu(0);
      final j = JamServer(jam.baca, selisihAwal: const Duration(seconds: 7));
      await expectLater(j.selaraskan(() async => throw const GalatBimbel(kode: 'unavailable', pesan: 'x')), throwsA(isA<GalatBimbel>()));
      expect(j.selisih, const Duration(seconds: 7));
      expect(j.sudahSelaras, isFalse);
    });

    test('selaras ulang menimpa selisih lama', () async {
      final jam = JamPalsu(0);
      final j = JamServer(jam.baca);
      await j.selaraskan(() async => 10000);
      await j.selaraskan(() async => 25000);
      expect(j.selisih, const Duration(seconds: 25));
    });

    test('terapkanUkuran memakai rumus titik tengah yang sama dan perangkatMs membaca jam mentah', () {
      final j = JamServer(JamPalsu(7000).baca, selisihAwal: const Duration(seconds: 90));
      expect(j.perangkatMs, 7000, reason: 'jam perangkat tanpa selisih');
      j.terapkanUkuran(serverMs: 5000, t0Ms: 1000, t1Ms: 1200);
      expect(j.selisih, const Duration(milliseconds: 3900));
      expect(j.sudahSelaras, isTrue);
    });
  });

  test('PendeteksiLoncatan: jam perangkat yang diubah terbaca satu kali per perubahan, ke dua arah', () {
    final jam = JamPalsu(1000000);
    var monoton = Duration.zero;
    final loncatan = PendeteksiLoncatan(jam.baca, () => monoton);
    void berlalu(Duration lama) {
      jam.sekarangMs += lama.inMilliseconds;
      monoton += lama;
    }

    berlalu(const Duration(hours: 1));
    expect(loncatan.terjadi(), isFalse);
    jam.sekarangMs += 3000;
    expect(loncatan.terjadi(), isFalse, reason: 'perbedaan kecil masih wajar');
    jam.sekarangMs += 1000;
    expect(loncatan.terjadi(), isTrue);
    expect(loncatan.terjadi(), isFalse);
    berlalu(const Duration(minutes: 5));
    jam.sekarangMs -= 600000;
    expect(loncatan.terjadi(), isTrue);
    berlalu(const Duration(minutes: 5));
    expect(loncatan.terjadi(), isFalse);
  });

  group('jamServerProvider', () {
    ProviderContainer buat(FakeFungsiBimbel fungsi, JamPalsu jam) {
      final c = ProviderContainer(overrides: [fungsiBimbelProvider.overrideWithValue(fungsi), jamPerangkatProvider.overrideWithValue(jam.baca)]);
      addTearDown(c.dispose);
      return c;
    }

    testWidgets('menyelaraskan sekali saat pertama dibaca', (tester) async {
      final jam = JamPalsu(1000000);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableWaktuServer, {'sekarangMs': 1000000 + 120000});
      final c = buat(fungsi, jam);

      expect(fungsi.panggilan, isEmpty, reason: 'belum dibaca, belum menyelaraskan');
      final j = c.read(jamServerProvider);
      await tester.pump();
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(1));
      expect(j.selisih, const Duration(minutes: 2));
      expect(c.read(jamServerProvider).sekarangMs, 1000000 + 120000);
      c.dispose();
    });

    testWidgets('menyelaraskan ulang tiap 10 menit', (tester) async {
      final jam = JamPalsu(1000000);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableWaktuServer, {'sekarangMs': 1000000 + 1000});
      final c = buat(fungsi, jam);
      final j = c.read(jamServerProvider);
      await tester.pump();
      expect(j.selisih, const Duration(seconds: 1));

      fungsi.atur(Kontrak.callableWaktuServer, {'sekarangMs': 1000000 + 5000});
      await tester.pump(const Duration(minutes: 9, seconds: 59));
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(1), reason: 'belum 10 menit');
      await tester.pump(const Duration(seconds: 2));
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(2));
      expect(j.selisih, const Duration(seconds: 5));

      await tester.pump(jedaSelarasJam);
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(3));
      c.dispose();
    });

    testWidgets('galat jaringan menjaga selisih lama dan tidak melempar', (tester) async {
      final jam = JamPalsu(1000000);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableWaktuServer, {'sekarangMs': 1000000 + 3000});
      final c = buat(fungsi, jam);
      final j = c.read(jamServerProvider);
      await tester.pump();
      expect(j.selisih, const Duration(seconds: 3));

      fungsi.aturGalat(Kontrak.callableWaktuServer, const GalatBimbel(kode: 'unavailable', pesan: 'x'));
      await tester.pump(jedaSelarasJam);
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(2));
      expect(j.selisih, const Duration(seconds: 3), reason: 'selisih lama dipertahankan');
      expect(tester.takeException(), isNull);

      // Pulih pada putaran berikutnya.
      fungsi.atur(Kontrak.callableWaktuServer, {'sekarangMs': 1000000 + 9000});
      await tester.pump(jedaSelarasJam);
      expect(j.selisih, const Duration(seconds: 9));
      c.dispose();
    });

    testWidgets('galat pada penyelarasan pertama tidak melempar dan jam tetap jam perangkat', (tester) async {
      final jam = JamPalsu(1000000);
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableWaktuServer, const GalatBimbel(kode: 'unavailable', pesan: 'x'));
      final c = buat(fungsi, jam);
      final j = c.read(jamServerProvider);
      await tester.pump();
      expect(j.sudahSelaras, isFalse);
      expect(j.sekarangMs, 1000000);
      expect(tester.takeException(), isNull);
      c.dispose();
    });

    testWidgets('timer dibatalkan saat provider dibuang', (tester) async {
      final jam = JamPalsu(1000000);
      final fungsi = FakeFungsiBimbel();
      final c = buat(fungsi, jam);
      c.read(jamServerProvider);
      await tester.pump();
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(1));
      c.dispose();
      await tester.pump(const Duration(minutes: 35));
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(1), reason: 'tidak ada panggilan setelah dispose');
    });

    testWidgets('selaraskanSekarang memaksa penyelarasan di luar jadwal', (tester) async {
      final jam = JamPalsu(1000000);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableWaktuServer, {'sekarangMs': 1000000});
      final c = buat(fungsi, jam);
      c.read(jamServerProvider);
      await tester.pump();
      fungsi.atur(Kontrak.callableWaktuServer, {'sekarangMs': 1000000 + 4000});
      await c.read(jamServerProvider.notifier).selaraskanSekarang();
      expect(c.read(jamServerProvider).selisih, const Duration(seconds: 4));
      c.dispose();
    });

    testWidgets('pembaca ref.watch membangun ulang setelah selisih terukur (tidak membeku di jam perangkat)', (tester) async {
      final jam = JamPalsu(1000000);
      // Jam laptop mundur dua hari: server dua hari di depan jam perangkat.
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableWaktuServer, {'sekarangMs': 1000000 + const Duration(days: 2).inMilliseconds});
      var dibangun = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [fungsiBimbelProvider.overrideWithValue(fungsi), jamPerangkatProvider.overrideWithValue(jam.baca)],
          child: Consumer(
            builder: (context, ref, _) {
              dibangun++;
              return Directionality(textDirection: TextDirection.ltr, child: Text('selisih ${ref.watch(jamServerProvider).selisih.inHours} jam'));
            },
          ),
        ),
      );
      expect(find.text('selisih 0 jam'), findsOneWidget, reason: 'bangunan pertama memakai jam perangkat, penyelarasan belum selesai');
      await tester.pump();
      expect(find.text('selisih 48 jam'), findsOneWidget, reason: 'pembaca dibangun ulang setelah selisih terukur');
      expect(dibangun, 2);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('pendengar diberi tahu tiap penyelarasan berhasil, bukan saat gagal', (tester) async {
      final jam = JamPalsu(1000000);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableWaktuServer, {'sekarangMs': 1000000});
      final c = buat(fungsi, jam);
      var kabar = 0;
      c.listen(jamServerProvider, (_, _) => kabar++);
      await tester.pump();
      expect(kabar, 1);
      await tester.pump(jedaSelarasJam);
      expect(kabar, 2);
      fungsi.aturGalat(Kontrak.callableWaktuServer, const GalatBimbel(kode: 'unavailable', pesan: 'x'));
      await tester.pump(jedaSelarasJam);
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(3));
      expect(kabar, 2, reason: 'gagal: selisih tidak berubah, tidak ada kabar');
      c.dispose();
    });

    testWidgets('penyelarasan awal yang gagal diulang 5, 15, 30 detik sampai berhasil lalu turun ke 10 menit', (tester) async {
      final jam = JamPalsu(1000000);
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableWaktuServer, const GalatBimbel(kode: 'unavailable', pesan: 'x'));
      final c = buat(fungsi, jam);
      int panggilan() => fungsi.panggilanUntuk(Kontrak.callableWaktuServer).length;
      final j = c.read(jamServerProvider);
      await tester.pump();
      expect(panggilan(), 1);
      expect(j.sudahSelaras, isFalse);

      await tester.pump(const Duration(seconds: 4));
      expect(panggilan(), 1, reason: 'jeda pertama 5 detik');
      await tester.pump(const Duration(seconds: 1));
      expect(panggilan(), 2);
      await tester.pump(const Duration(seconds: 14));
      expect(panggilan(), 2, reason: 'jeda kedua 15 detik');
      await tester.pump(const Duration(seconds: 1));
      expect(panggilan(), 3);
      await tester.pump(const Duration(seconds: 29));
      expect(panggilan(), 3, reason: 'jeda ketiga 30 detik');
      await tester.pump(const Duration(seconds: 1));
      expect(panggilan(), 4);
      await tester.pump(const Duration(seconds: 30));
      expect(panggilan(), 5, reason: 'jeda tetap 30 detik selama belum berhasil');
      expect(j.sudahSelaras, isFalse);

      // Server pulih: begitu berhasil, jadwal turun ke 10 menit.
      fungsi.atur(Kontrak.callableWaktuServer, {'sekarangMs': 1000000 + 180000});
      await tester.pump(const Duration(seconds: 30));
      expect(panggilan(), 6);
      expect(j.sudahSelaras, isTrue);
      expect(j.selisih, const Duration(minutes: 3), reason: 'jam yang meleset 3 menit terkoreksi');
      await tester.pump(const Duration(minutes: 9, seconds: 59));
      expect(panggilan(), 6);
      await tester.pump(const Duration(seconds: 1));
      expect(panggilan(), 7);
      c.dispose();
    });

    testWidgets('tanpa akun yang masuk: jawaban `unauthenticated` dicoba lagi sesudah 10 menit, bukan tiap 30 detik', (tester) async {
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableWaktuServer, _belumMasuk);
      final c = buat(fungsi, JamPalsu(1000000));
      int panggilan() => fungsi.panggilanUntuk(Kontrak.callableWaktuServer).length;
      c.read(jamServerProvider);
      await tester.pump();
      expect(panggilan(), 1);
      await tester.pump(const Duration(minutes: 9, seconds: 59));
      expect(panggilan(), 1);
      await tester.pump(const Duration(seconds: 1));
      expect(panggilan(), 2);
      await c.read(jamServerProvider.notifier).selaraskanSekarang();
      expect(panggilan(), 3, reason: 'begitu ada akun yang masuk, tidak menunggu jadwal');

      // Sebab lain kembali ke jeda 5, 15, lalu 30 detik.
      fungsi.aturGalat(Kontrak.callableWaktuServer, const GalatBimbel(kode: 'unavailable', pesan: 'x'));
      await tester.pump(jedaSelarasJam);
      expect(panggilan(), 4);
      await tester.pump(const Duration(seconds: 5));
      expect(panggilan(), 5);
      await tester.pump(const Duration(seconds: 15));
      expect(panggilan(), 6);
      await tester.pump(const Duration(seconds: 30));
      expect(panggilan(), 7);
      c.dispose();
    });

    testWidgets('PortalApp: akun yang baru masuk langsung menyelaraskan jam', (tester) async {
      final akun = StreamController<User?>();
      addTearDown(akun.close);
      final fungsi = FakeFungsiBimbel()..aturGalat(Kontrak.callableWaktuServer, _belumMasuk);
      final router = GoRouter(routes: [GoRoute(path: '/', builder: (context, state) => const SizedBox())]);
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ruteProvider.overrideWithValue(router),
            authProvider.overrideWith((ref) => akun.stream),
            penggunaProvider.overrideWith((ref) => Stream.value(null)),
            fungsiBimbelProvider.overrideWithValue(fungsi),
          ],
          child: const PortalApp(),
        ),
      );
      int panggilan() => fungsi.panggilanUntuk(Kontrak.callableWaktuServer).length;
      akun.add(UserPalsu('uid-1'));
      await tester.pumpAndSettle();
      expect(panggilan(), 0, reason: 'belum ada halaman yang memakai jam server');

      final jam = ProviderScope.containerOf(tester.element(find.byType(PortalApp))).read(jamServerProvider.notifier);
      await tester.pumpAndSettle();
      expect(panggilan(), 1);
      akun.add(null);
      await tester.pumpAndSettle();
      expect(panggilan(), 1, reason: 'keluar akun bukan alasan bertanya');
      akun.add(UserPalsu('uid-2'));
      await tester.pumpAndSettle();
      expect(panggilan(), 2);

      // Permintaan yang berangkat sebelum akunnya terbaca, misalnya karena tab aktif lagi saat jendela masuk Google ditutup.
      akun.add(null);
      final tahan = fungsi.tahan(Kontrak.callableWaktuServer);
      unawaited(jam.selaraskanSekarang());
      await tester.pump();
      expect(panggilan(), 3);
      akun.add(UserPalsu('uid-3'));
      await tester.pump();
      tahan.completeError(_belumMasuk);
      fungsi.atur(Kontrak.callableWaktuServer, {'sekarangMs': 5000});
      await tester.pumpAndSettle();
      expect(panggilan(), 4, reason: 'yang ditolak itu diulang, tidak menunggu 10 menit');
    });

    testWidgets('kembali ke tab menyelaraskan ulang di luar jadwal', (tester) async {
      final jam = JamPalsu(1000000);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableWaktuServer, {'sekarangMs': 1000000});
      final c = buat(fungsi, jam);
      c.read(jamServerProvider);
      await tester.pump();
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(1));

      // Selagi tab tersembunyi jam perangkat melompat 4 menit (tidur, sinkron NTP).
      jam.sekarangMs += 240000;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(1), reason: 'tersembunyi: tidak ada panggilan');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(2));
      expect(c.read(jamServerProvider).sekarangMs, 1000000, reason: 'selisih -4 menit mengembalikan jam server');
      c.dispose();

      // Sesudah dibuang tidak lagi mendengarkan siklus hidup.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(2));
    });

    testWidgets('penyelarasan tidak tumpang tindih: panggilan bersamaan berbagi satu permintaan', (tester) async {
      final jam = JamPalsu(1000000);
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableWaktuServer);
      final c = buat(fungsi, jam);
      c.read(jamServerProvider);
      final a = c.read(jamServerProvider.notifier).selaraskanSekarang();
      final b = c.read(jamServerProvider.notifier).selaraskanSekarang();
      await tester.pump();
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(1));
      tahan.complete({'sekarangMs': 1000000 + 5000});
      await a;
      await b;
      expect(c.read(jamServerProvider).selisih, const Duration(seconds: 5));
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(1));
      c.dispose();
    });

    testWidgets('selaraskanUlang: pengukuran yang berangkat sebelum jam perangkat meloncat ditunggu, lalu diulang', (tester) async {
      final jam = JamPalsu(1000000);
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableWaktuServer);
      final c = buat(fungsi, jam);
      c.read(jamServerProvider);
      await tester.pump();
      jam.sekarangMs += 600000;
      final ulang = c.read(jamServerProvider.notifier).selaraskanUlang();
      tahan.complete({'sekarangMs': 1000000});
      fungsi.atur(Kontrak.callableWaktuServer, {'sekarangMs': 1000000});
      await ulang;
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(2));
      expect(c.read(jamServerProvider).sekarangMs, 1000000, reason: 'yang pertama saja meleset setengah loncatan');
      c.dispose();
    });

    testWidgets('ukurDari mengkalibrasi dari jawaban callable tanpa panggilan waktuServer tambahan', (tester) async {
      final jam = JamPalsu(1000);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableWaktuServer, {'sekarangMs': 1000});
      final c = buat(fungsi, jam);
      c.read(jamServerProvider);
      await tester.pump();
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(1));

      var kabar = 0;
      c.listen(jamServerProvider, (_, _) => kabar++);
      jam.antrean.addAll([1000, 1200]); // t0 dan t1 putaran callable: 200 ms
      final hasil = await c.read(jamServerProvider.notifier).ukurDari(() async => 'jawaban', (_) => 5000);
      expect(hasil, 'jawaban');
      expect(c.read(jamServerProvider).selisih, const Duration(milliseconds: 3900)); // 5000 - (1000 + 1200) / 2
      expect(kabar, 1);
      expect(fungsi.panggilanUntuk(Kontrak.callableWaktuServer), hasLength(1));
      c.dispose();
    });

    testWidgets('ukurDari meneruskan galat dan mempertahankan selisih lama; jam server tidak sah diabaikan', (tester) async {
      final jam = JamPalsu(1000000);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableWaktuServer, {'sekarangMs': 1000000 + 7000});
      final c = buat(fungsi, jam);
      c.read(jamServerProvider);
      await tester.pump();
      expect(c.read(jamServerProvider).selisih, const Duration(seconds: 7));
      final notifier = c.read(jamServerProvider.notifier);

      await expectLater(notifier.ukurDari<int>(() async => throw const GalatBimbel(kode: 'unavailable', pesan: 'x'), (_) => 1), throwsA(isA<GalatBimbel>()));
      expect(c.read(jamServerProvider).selisih, const Duration(seconds: 7));

      // Jawaban tanpa jam server (parser lunak memberi 0) tidak boleh menggeser jam ke tahun 1970.
      expect(await notifier.ukurDari(() async => 'kosong', (_) => 0), 'kosong');
      expect(c.read(jamServerProvider).selisih, const Duration(seconds: 7));
      c.dispose();
    });
  });

  group('detakDetikProvider', () {
    testWidgets('mengeluarkan jam server tiap detik', (tester) async {
      final jam = JamPalsu(1000000);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableWaktuServer, {'sekarangMs': 1000000 + 3600000}); // server 1 jam di depan
      final c = ProviderContainer(overrides: [fungsiBimbelProvider.overrideWithValue(fungsi), jamPerangkatProvider.overrideWithValue(jam.baca)]);
      final nilai = <int>[];
      c.listen(detakDetikProvider, (_, baru) => baru.whenData((t) => nilai.add(t.millisecondsSinceEpoch)), fireImmediately: true);
      await tester.pump(); // penyelarasan selesai
      jam.sekarangMs = 1000000;

      final awal = nilai.length;
      for (var i = 1; i <= 3; i++) {
        jam.sekarangMs = 1000000 + i * 1000;
        await tester.pump(const Duration(seconds: 1));
      }
      expect(nilai.length, awal + 3, reason: 'satu detak per detik');
      // Semua detak memakai jam server: jam perangkat + selisih 1 jam.
      expect(nilai.last, 1000000 + 3 * 1000 + 3600000);
      c.dispose();
    });

    testWidgets('berhenti saat provider dibuang', (tester) async {
      final jam = JamPalsu(1000000);
      final c = ProviderContainer(overrides: [fungsiBimbelProvider.overrideWithValue(FakeFungsiBimbel()), jamPerangkatProvider.overrideWithValue(jam.baca)]);
      var n = 0;
      final langganan = c.listen(detakDetikProvider, (_, _) => n++, fireImmediately: true);
      await tester.pump(const Duration(seconds: 2));
      langganan.close();
      c.dispose();
      final sebelum = n;
      await tester.pump(const Duration(seconds: 5));
      expect(n, sebelum);
    });
  });
}
