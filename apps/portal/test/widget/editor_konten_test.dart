import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/pilih_foto.dart';
import 'package:portal/layanan/bimbel/tulis_bank.dart' show batasGambarBankByte;
import 'package:portal/util/bimbel/gambar.dart' show FotoSiap;
import 'package:portal/widget/editor_konten.dart';

import '../bimbel/banksoal/bantu_bank.dart' show jpegKecil, pngKecil, webpKecil;
import '../halaman/admin/bantu_tryout.dart';

// Gambar di EditorKonten tanpa parameter: jalur yang dipakai editor soal tryout dan dialog bacaan. Editor bank soal memakai
// jalur yang sama dengan pengunggahnya sendiri.

/// JPEG sebesar [byte] yang headernya menyebut [lebar] x [tinggi] piksel.
Uint8List _jpeg({int byte = 300 * 1024, int lebar = 1200, int tinggi = 900}) => Uint8List(byte)
  ..setAll(0, [0xFF, 0xD8, 0xFF, 0xC0, 0, 0x11, 8, tinggi >> 8, tinggi & 0xFF, lebar >> 8, lebar & 0xFF, 3]);

/// PNG sebesar [byte] yang headernya menyebut [lebar] x [tinggi] piksel.
Uint8List _png({int byte = 400 * 1024, int lebar = 3000, int tinggi = 2000}) => Uint8List(byte)
  ..setAll(0, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52])
  ..setAll(16, [0, 0, lebar >> 8, lebar & 0xFF, 0, 0, tinggi >> 8, tinggi & 0xFF]);

BerkasGambar _berkas(String nama, Uint8List data) => (nama: nama, ekstensi: nama.split('.').last, data: data);

const _tigaMb = 3 * 1024 * 1024;

class _Pasangan {
  final repo = RepoTryoutPalsu(const []);
  final c = TextEditingController(text: 'Perhatikan gambar.');

  /// Sisi terpanjang yang diminta tiap kali gambar diperkecil.
  final sisi = <int>[];

  /// Berkas yang dipilih; diganti di tengah tes untuk pilihan berikutnya.
  BerkasGambar? berkas;
  Object? galatPemilih;
}

Future<_Pasangan> _pasang(WidgetTester tester, BerkasGambar? berkas, {Uint8List? hasil, Object? galatPerkecil, bool ringkas = false}) async {
  final p = _Pasangan()..berkas = berkas;
  addTearDown(p.repo.tutup);
  addTearDown(p.c.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        repoProvider.overrideWithValue(p.repo),
        siapkanFotoBersisiProvider.overrideWithValue((bytes, {required sisiMaks}) async {
          p.sisi.add(sisiMaks);
          if (galatPerkecil != null) throw galatPerkecil;
          return FotoSiapUji.jpeg(hasil ?? jpegKecil());
        }),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: EditorKonten(
              controller: p.c,
              label: 'Isi',
              ujianId: 'u1',
              ringkas: ringkas,
              pemilih: () async => p.galatPemilih == null ? p.berkas : throw p.galatPemilih!,
            ),
          ),
        ),
      ),
    ),
  );
  return p;
}

abstract final class FotoSiapUji {
  static FotoSiap jpeg(Uint8List bytes) => (bytes: bytes, lebar: 1600, tinggi: 1200, tipe: 'image/jpeg');
}

Finder get _tombol => find.byWidgetPredicate((w) => w is Icon && w.icon == Icons.image_outlined);

Future<void> _pilih(WidgetTester tester) async {
  await tester.tap(_tombol);
  await tester.pumpAndSettle();
}

/// Pesan di dalam editornya sendiri, dibacakan pembaca layar, dan bukan snackbar: editor ini juga dipakai di dalam dialog, dan snackbar
/// tertutup tirai dialog.
void _harapGalat(String pesan) {
  expect(find.descendant(of: find.byType(EditorKonten), matching: find.text(pesan)), findsOneWidget);
  expect(find.semantics.byPredicate((n) => n.label == pesan && n.flagsCollection.isLiveRegion), findsOne);
  expect(find.byType(SnackBar), findsNothing);
}

void main() {
  group('berkas yang bukan gambar ditolak sebelum diunggah', () {
    const format = 'Gambar harus berformat JPEG, PNG, atau WebP.';
    for (final (nama, isi, pesan) in [
      ('soal.pdf', '%PDF-1.7 isi'.codeUnits, format),
      ('catatan.txt', 'halo'.codeUnits, format),
      ('bagan.svg', '<svg></svg>'.codeUnits, format),
      ('IMG_0001.HEIC', [0, 0, 0, 0x18, ...'ftypheic'.codeUnits, 0, 0, 0, 0], format),
      ('anim.gif', 'GIF89a'.codeUnits, format),
      ('palsu.png', 'berkas teks'.codeUnits, 'Isi berkas bukan gambar JPEG, PNG, atau WebP yang sah.'),
    ]) {
      testWidgets(nama, (tester) async {
        final p = await _pasang(tester, _berkas(nama, Uint8List.fromList(isi)));
        await _pilih(tester);
        _harapGalat(pesan);
        expect(p.repo.unggahan, isEmpty);
        expect(p.sisi, isEmpty);
        expect(p.c.text, 'Perhatikan gambar.');
      });
    }
  });

  testWidgets('tipe diambil dari isi berkas, bukan dari akhiran namanya', (tester) async {
    for (final (nama, data, tipe) in [
      ('foto.png', jpegKecil(), 'image/jpeg'),
      ('grafik.webp', webpKecil(), 'image/webp'),
      ('grafik.PNG', pngKecil(), 'image/png'),
    ]) {
      final p = await _pasang(tester, _berkas(nama, data));
      await _pilih(tester);
      expect(p.repo.unggahan.single, (ujianId: 'u1', tipe: tipe, ukuran: data.length), reason: nama);
      expect(p.c.text, contains('\n![gambar](https://kertaskosong.id/soal/u1/gambar-1.png)\n'));
    }
  });

  group('foto besar diperkecil otomatis', () {
    for (final (nama, data, tipe) in [
      ('JPEG 3 MB', _jpeg(byte: _tigaMb), 'foto.jpg'),
      ('JPEG bersisi 4000 piksel', _jpeg(lebar: 3000, tinggi: 4000), 'foto.jpg'),
      ('PNG 3 MB', _png(byte: _tigaMb), 'grafik.png'),
    ]) {
      testWidgets(nama, (tester) async {
        final p = await _pasang(tester, _berkas(tipe, data));
        await _pilih(tester);
        expect(p.sisi, [1600]);
        expect(p.repo.unggahan.single, (ujianId: 'u1', tipe: 'image/jpeg', ukuran: jpegKecil().length));
      });
    }

    testWidgets('JPEG bersisi 1200 piksel dan PNG di bawah 2 MB dikirim apa adanya', (tester) async {
      for (final (nama, data, tipe) in [('foto.jpg', _jpeg(), 'image/jpeg'), ('grafik.png', _png(), 'image/png')]) {
        final p = await _pasang(tester, _berkas(nama, data));
        await _pilih(tester);
        expect(p.sisi, isEmpty, reason: nama);
        expect(p.repo.unggahan.single, (ujianId: 'u1', tipe: tipe, ukuran: data.length));
      }
    });

    testWidgets('gambar yang tidak bisa diperkecil: sebabnya tampil dan tidak ada yang diunggah', (tester) async {
      for (final (galat, pesan) in [
        (const FormatException('Resolusi foto terlalu tinggi.'), 'Resolusi foto terlalu tinggi.'),
        (StateError('kanvas'), 'Gambar tidak bisa dibaca. Coba pilih gambar lain.'),
      ]) {
        final p = await _pasang(tester, _berkas('foto.jpg', _jpeg(byte: _tigaMb)), galatPerkecil: galat);
        await _pilih(tester);
        _harapGalat(pesan);
        expect(p.repo.unggahan, isEmpty);
      }
    });

    testWidgets('hasil yang masih 2 MB ditolak', (tester) async {
      final p = await _pasang(tester, _berkas('foto.jpg', _jpeg(byte: _tigaMb)), hasil: _jpeg(byte: batasGambarBankByte));
      await _pilih(tester);
      _harapGalat('Ukuran gambar harus kurang dari 2 MB.');
      expect(p.repo.unggahan, isEmpty);
    });
  });

  testWidgets('pemilih berkas yang gagal: pesan tampil, lalu memilih lagi menghapusnya', (tester) async {
    for (final ringkas in [false, true]) {
      final p = await _pasang(tester, _berkas('grafik.png', pngKecil()), ringkas: ringkas);
      p.galatPemilih = StateError('berkas hilang');
      await _pilih(tester);
      _harapGalat('Berkas tidak bisa dibaca. Coba pilih ulang.');
      p.galatPemilih = null;
      await _pilih(tester);
      expect(find.text('Berkas tidak bisa dibaca. Coba pilih ulang.'), findsNothing);
      expect(p.repo.unggahan, hasLength(1));
    }
  });

  testWidgets('unggahan yang ditolak: sebabnya tampil dan teksnya tetap', (tester) async {
    final p = await _pasang(tester, _berkas('grafik.png', pngKecil()));
    p.repo.galatUnggah = const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
    await _pilih(tester);
    _harapGalat('Gagal mengunggah gambar. Kamu tidak punya izin untuk melakukan ini.');
    expect(p.c.text, 'Perhatikan gambar.');
  });

  testWidgets('unggahan yang belum selesai sesudah 90 detik dianggap gagal, dan hasil yang terlambat tidak disisipkan', (tester) async {
    final p = await _pasang(tester, _berkas('grafik.png', pngKecil()));
    p.repo.tahanUnggah = Completer<void>();
    await tester.tap(find.text('Gambar'));
    await tester.pump();
    expect(find.text('Mengunggah...'), findsOneWidget);
    await tester.pump(const Duration(seconds: 89));
    expect(find.text('Mengunggah...'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    _harapGalat('Gambar belum terkirim. Periksa koneksi, lalu pilih gambarnya lagi.');
    expect(find.text('Gambar'), findsOneWidget);
    p.repo.tahanUnggah!.complete();
    await tester.pumpAndSettle();
    expect(p.c.text, 'Perhatikan gambar.');
  });

  testWidgets('editor yang ditutup selagi mengunggah: hasilnya tidak ditulis ke mana pun', (tester) async {
    final p = await _pasang(tester, _berkas('grafik.png', pngKecil()));
    p.repo.tahanUnggah = Completer<void>();
    await tester.tap(find.text('Gambar'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    p.repo.tahanUnggah!.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(p.c.text, 'Perhatikan gambar.');
  });

  testWidgets('Bantuan menyebut format yang diterima dan foto besar yang diperkecil', (tester) async {
    await _pasang(tester, null);
    await tester.tap(find.text('Bantuan'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SelectableText>(find.byType(SelectableText)).data,
      endsWith('Gambar (grafik, diagram): tekan tombol Gambar. Pakai JPEG, PNG, atau WebP. Foto yang besar diperkecil otomatis.'),
    );
  });
}
