import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/halaman/bimbel/konsultasi/avatar_alumni.dart';
import 'package:portal/widget/gambar_jaringan.dart';
import 'package:portal/widget/konten.dart';
import 'package:portal/widget/pertanyaan.dart';

import 'gambar_palsu.dart';

const _url = 'https://kertaskosong.id/gambar/grafik.png';
const _belumTermuat = 'Gambar belum termuat.';

Widget _bungkus(Widget anak, {double lebar = 320}) => MaterialApp(
  home: Scaffold(body: Center(child: SizedBox(width: lebar, child: anak))),
);

void main() {
  late ui.Image gambar;
  setUpAll(() async => gambar = await createTestImage(width: 40, height: 20));
  final termuat = find.byWidgetPredicate((w) => w is RawImage && w.image != null);

  group('foto alumni didekode sampai menutup lingkarannya', () {
    final png = <(int, int), Uint8List>{};
    setUpAll(() async {
      for (final (lebar, tinggi) in [(480, 270), (270, 480), (1080, 1080), (40, 20)]) {
        final isi = await createTestImage(width: lebar, height: tinggi);
        png[(lebar, tinggi)] = (await isi.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      }
    });

    for (final (kerapatan, berkas, terpendek) in [
      (1.0, (480, 270), 56),
      (3.0, (480, 270), 168),
      (1.0, (270, 480), 56),
      (3.0, (1080, 1080), 168),
      // Berkas yang lebih kecil daripada lingkarannya tidak dibesarkan.
      (3.0, (40, 20), 20),
    ]) {
      testWidgets('foto ${berkas.$1} x ${berkas.$2} di layar berkerapatan $kerapatan', (tester) async {
        GambarJaringan.penyedia = (_) => MemoryImage(png[berkas]!);
        addTearDown(() => GambarJaringan.penyedia = GambarJaringan.dariAlamat);
        tester.view.devicePixelRatio = kerapatan;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_bungkus(const Center(child: AvatarAlumni(nama: 'Rani Contoh', fotoUrl: _url, ukuran: 56))));
        final penyedia = tester.widget<Image>(find.byType(Image)).image;
        // Dekode sungguhan hanya selesai di luar jam tes, jadi dimuat ulang di sana.
        imageCache
          ..clear()
          ..clearLiveImages();
        final gambar = await tester.runAsync(() {
          final selesai = Completer<ui.Image>();
          penyedia.resolve(ImageConfiguration.empty).addListener(ImageStreamListener((info, _) => selesai.complete(info.image)));
          return selesai.future;
        });
        expect(gambar!.width < gambar.height ? gambar.width : gambar.height, terpendek);
        expect(gambar.width / gambar.height, closeTo(berkas.$1 / berkas.$2, 0.05));
      });
    }
  });

  testWidgets('memuat dan gagal sama-sama terlihat, dan Coba lagi mengunduhnya ulang', (tester) async {
    final unduhan = UnduhanGambarPalsu.pasang(gambar)
      ..tahan = Completer<void>()
      ..putus = true;
    await tester.pumpWidget(_bungkus(const GambarJaringan(_url)));
    await tester.pump();
    expect(find.text('Memuat gambar...'), findsOneWidget);
    unduhan.tahan!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Memuat gambar...'), findsNothing);
    expect(find.text(_belumTermuat), findsOneWidget);

    unduhan.putus = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.text(_belumTermuat), findsNothing);
    expect(termuat, findsOneWidget);
    expect(unduhan.diminta, [_url, _url]);
  });

  testWidgets('dicoba lagi sendiri sesudah 2, 5, dan 15 detik, lalu tiap 30 detik, dan berhenti begitu termuat', (tester) async {
    final unduhan = UnduhanGambarPalsu.pasang(gambar)..putus = true;
    await tester.pumpWidget(_bungkus(const GambarJaringan(_url)));
    await tester.pumpAndSettle();
    for (final (ke, detik) in [2, 5, 15, 30].indexed) {
      await tester.pump(Duration(milliseconds: detik * 1000 - 200));
      expect(unduhan.diminta, hasLength(ke + 1), reason: 'belum $detik detik');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(unduhan.diminta, hasLength(ke + 2), reason: 'sesudah $detik detik');
    }
    unduhan.putus = false;
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(termuat, findsOneWidget);
    await tester.pump(const Duration(minutes: 2));
    expect(unduhan.diminta, hasLength(6));
  });

  testWidgets('dibuka lagi sesudah koneksi kembali: langsung termuat, dan ditutup selagi gagal tidak menyisakan pewaktu', (tester) async {
    final unduhan = UnduhanGambarPalsu.pasang(gambar)..putus = true;
    await tester.pumpWidget(_bungkus(const GambarJaringan(_url)));
    await tester.pumpAndSettle();
    expect(find.text(_belumTermuat), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
    expect(unduhan.diminta, hasLength(1));
    unduhan.putus = false;
    await tester.pumpWidget(_bungkus(const GambarJaringan(_url)));
    await tester.pumpAndSettle();
    expect(termuat, findsOneWidget);
  });

  testWidgets('dimuat lebih dulu: yang gagal diunduh lagi saat ditampilkan, yang berhasil tidak', (tester) async {
    final unduhan = UnduhanGambarPalsu.pasang(gambar)..putus = true;
    await tester.pumpWidget(_bungkus(const SizedBox()));
    final konteks = tester.element(find.byType(Scaffold));
    await GambarJaringan.siapkan(konteks, _url);
    unduhan.putus = false;
    await tester.pumpWidget(_bungkus(const GambarJaringan(_url)));
    await tester.pumpAndSettle();
    expect(termuat, findsOneWidget);
    expect(unduhan.diminta, hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('gambar di soal dan di pertanyaan survei memakai ulangan yang sama', (tester) async {
    for (final isi in <Widget>[
      const Konten('Perhatikan grafik ini.\n\n![]($_url)'),
      const Konten('| Bangun | Gambar |\n|---|---|\n| Kubus | ![]($_url) |'),
      const GambarPertanyaan(_url),
    ]) {
      final unduhan = UnduhanGambarPalsu.pasang(gambar)..putus = true;
      await tester.pumpWidget(_bungkus(SingleChildScrollView(child: isi)));
      await tester.pumpAndSettle();
      expect(find.text(_belumTermuat), findsOneWidget);
      expect(tester.takeException(), isNull);
      unduhan.putus = false;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(termuat, findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      imageCache
        ..clear()
        ..clearLiveImages();
    }
  });

  testWidgets('foto alumni: inisialnya tampil selama fotonya belum ada, tanpa tombol dan tanpa ulangan sendiri', (tester) async {
    final unduhan = UnduhanGambarPalsu.pasang(gambar)
      ..tahan = Completer<void>()
      ..putus = true;
    await tester.pumpWidget(_bungkus(const Center(child: AvatarAlumni(nama: 'Rani Contoh', fotoUrl: _url))));
    await tester.pump();
    expect(find.text('RC'), findsOneWidget);
    unduhan.tahan!.complete();
    await tester.pumpAndSettle();
    expect(find.text('RC'), findsOneWidget);
    expect(find.text('Coba lagi'), findsNothing);
    await tester.pump(const Duration(minutes: 2));
    expect(unduhan.diminta, hasLength(1));

    // Dibuka lagi sesudah koneksi kembali.
    unduhan.putus = false;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_bungkus(const Center(child: AvatarAlumni(nama: 'Rani Contoh', fotoUrl: _url))));
    await tester.pumpAndSettle();
    expect(termuat, findsOneWidget);
    expect(find.text('RC'), findsNothing);
  });
}
