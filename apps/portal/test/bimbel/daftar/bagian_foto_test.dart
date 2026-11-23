import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/daftar/form/bagian_foto.dart';
import 'package:portal/halaman/bimbel/daftar/form/isian_form.dart';
import 'package:portal/layanan/bimbel/pilih_foto.dart';
import 'package:portal/util/bimbel/gambar.dart';

// Bagian foto formulir pendaftaran: halaman yang ditinggalkan saat foto sedang diperkecil, berkas yang terlalu besar ditolak
// pemilih sebelum dibaca, dan foto berpiksel raksasa ditolak sebelum didekode.

final Uint8List _png = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, 0, 0, 0, 1, 0, 0, 0, 1, 8, 2, 0, 0, 0]);
final Uint8List _jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 4, 5, 6, 7, 8]);

FotoSiap _hasil() => (bytes: _jpeg, lebar: 1000, tinggi: 1000, tipe: 'image/jpeg');

Uint8List _u32(int n) => Uint8List.fromList([(n >> 24) & 0xff, (n >> 16) & 0xff, (n >> 8) & 0xff, n & 0xff]);

/// PNG yang hanya berisi tanda tangan dan IHDR dengan ukuran [lebar] x [tinggi]: kecil dalam byte, raksasa dalam piksel.
Uint8List _pngRaksasa(int lebar, int tinggi) => Uint8List.fromList([..._png.sublist(0, 16), ..._u32(lebar), ..._u32(tinggi), 8, 2, 0, 0, 0]);

Finder get _tombol => find.byKey(const ValueKey('tombol-pilih-foto'));
Finder get _pratinjau => find.byKey(const ValueKey('pratinjau-foto'));

/// Pasang [BagianFoto] dengan pemilih dan pemerkecil palsu. [tampil] false membuang bagian foto (halaman ditinggalkan).
Future<IsianForm> _pasang(WidgetTester tester, {required PemilihFoto pilih, PemerkecilFoto? perkecil, ValueNotifier<bool>? tampil}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final isian = IsianForm(peran: PeranProgram.peserta, seminar: false, sekarang: () => DateTime.utc(2027, 2, 1));
  addTearDown(isian.dispose);
  final bolehTampil = tampil ?? ValueNotifier(true);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [pilihFotoProvider.overrideWithValue(pilih), if (perkecil != null) siapkanFotoProvider.overrideWithValue(perkecil)],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ValueListenableBuilder<bool>(
              valueListenable: bolehTampil,
              builder: (context, ada, _) => ada ? BagianFoto(isian: isian, ubah: false, nonaktif: false) : const SizedBox(),
            ),
          ),
        ),
      ),
    ),
  );
  return isian;
}

void main() {
  group('halaman ditinggalkan saat foto sedang diperkecil', () {
    testWidgets('tidak ada galat setState sesudah dispose, dan foto tidak dipasang ke isian', (tester) async {
      final selesai = Completer<FotoSiap>();
      final tampil = ValueNotifier(true);
      final isian = await _pasang(tester, pilih: () async => (nama: 'saya.png', bytes: _png), perkecil: (_) => selesai.future, tampil: tampil);

      await tester.tap(_tombol);
      await tester.pump();
      expect(find.text('Memproses foto'), findsOneWidget);

      tampil.value = false; // pengguna menekan Kembali selama foto diperkecil
      await tester.pump();
      expect(find.byType(BagianFoto), findsNothing);

      selesai.complete(_hasil());
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(isian.foto, isNull, reason: 'bagian foto sudah dibuang, jadi hasilnya tidak dipakai');
    });

    testWidgets('tetap di halaman: foto terpasang dan pratinjau tampil seperti biasa', (tester) async {
      final selesai = Completer<FotoSiap>();
      final isian = await _pasang(tester, pilih: () async => (nama: 'saya.png', bytes: _png), perkecil: (_) => selesai.future);
      await tester.tap(_tombol);
      await tester.pump();
      selesai.complete(_hasil());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(isian.foto?.bytes, _jpeg);
      expect(isian.namaFoto, 'saya.png');
      expect(_pratinjau, findsOneWidget);
      expect(find.text('Ganti foto'), findsOneWidget);
    });

    testWidgets('pemilih foto gagal sesudah halaman ditinggalkan: tetap tanpa galat', (tester) async {
      final dipilih = Completer<BerkasFoto?>();
      final tampil = ValueNotifier(true);
      await _pasang(tester, pilih: () => dipilih.future, tampil: tampil);
      await tester.tap(_tombol);
      await tester.pump();
      tampil.value = false;
      await tester.pump();
      dipilih.completeError(StateError('pemilih ditutup'));
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('berkas terlalu besar', () {
    testWidgets('pemilih menolak sebelum membaca: pesan Indonesia, tanpa pratinjau, tanpa memperkecil', (tester) async {
      var diperkecil = 0;
      await _pasang(
        tester,
        pilih: () async => throw const BerkasFotoTerlaluBesar(300 * 1024 * 1024),
        perkecil: (b) async {
          diperkecil++;
          return _hasil();
        },
      );
      await tester.tap(_tombol);
      await tester.pumpAndSettle();
      expect(find.text('Berkas terlalu besar. Pilih foto yang ukurannya di bawah 20 MB.'), findsOneWidget);
      expect(_pratinjau, findsNothing);
      expect(diperkecil, 0);
      expect(tester.takeException(), isNull);
      // Tombol aktif lagi supaya pengguna bisa memilih foto lain.
      expect(tester.widget<OutlinedButton>(_tombol).onPressed, isNotNull);
    });

    testWidgets('berkas yang sudah terbaca tetapi lebih dari 20 MB tetap ditolak dengan pesan yang sama', (tester) async {
      await _pasang(tester, pilih: () async => (nama: 'besar.png', bytes: Uint8List(masukanMaksByte + 1)..setRange(0, 8, [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])));
      await tester.tap(_tombol);
      await tester.pumpAndSettle();
      expect(find.text('Berkas terlalu besar. Pilih foto yang ukurannya di bawah 20 MB.'), findsOneWidget);
    });
  });

  group('bacaBerkasFoto (dipakai pemilih web)', () {
    test('lebih dari batas: ditolak tanpa memanggil pembaca isi', () async {
      var dibaca = 0;
      Future<Uint8List> baca() async {
        dibaca++;
        return _png;
      }

      await expectLater(
        bacaBerkasFoto(nama: 'video.mp4', ukuran: masukanMaksByte + 1, baca: baca),
        throwsA(isA<BerkasFotoTerlaluBesar>().having((e) => e.ukuran, 'ukuran', masukanMaksByte + 1)),
      );
      expect(dibaca, 0, reason: 'arrayBuffer tidak boleh dipanggil untuk berkas besar');
    });

    test('tepat di batas dan di bawahnya: dibaca', () async {
      var dibaca = 0;
      Future<Uint8List> baca() async {
        dibaca++;
        return _png;
      }

      final a = await bacaBerkasFoto(nama: 'a.png', ukuran: masukanMaksByte, baca: baca);
      final b = await bacaBerkasFoto(nama: 'b.png', ukuran: 1024, baca: baca);
      expect(a.nama, 'a.png');
      expect(b.bytes, _png);
      expect(dibaca, 2);
    });

    test('galat pembacaan diteruskan', () async {
      await expectLater(bacaBerkasFoto(nama: 'a.png', ukuran: 10, baca: () async => throw StateError('gagal baca')), throwsStateError);
    });
  });

  group('foto berpiksel raksasa', () {
    testWidgets('PNG 30000 x 30000 ditolak sebelum didekode dengan pesan yang jelas', (tester) async {
      // Tanpa override pemerkecil: yang dipakai siapkanFoto sungguhan (di VM tanpa kanvas, jadi bila lolos ia mengembalikan berkas apa adanya).
      final isian = await _pasang(tester, pilih: () async => (nama: 'foto-sangat-besar.png', bytes: _pngRaksasa(30000, 30000)));
      await tester.tap(_tombol);
      await tester.pumpAndSettle();
      expect(find.text(pesanFotoTerlaluBanyakPiksel), findsOneWidget);
      expect(_pratinjau, findsNothing);
      expect(isian.foto, isNull);
    });

    testWidgets('foto ponsel biasa (4032 x 3024) dipakai', (tester) async {
      final isian = await _pasang(tester, pilih: () async => (nama: 'ponsel.png', bytes: _pngRaksasa(4032, 3024)));
      await tester.tap(_tombol);
      await tester.pumpAndSettle();
      expect(find.text(pesanFotoTerlaluBanyakPiksel), findsNothing);
      expect(isian.foto, isNotNull);
    });
  });
}
