import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/util/bimbel/jam_server.dart';

import 'bantu/fake_fungsi_bimbel.dart';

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
