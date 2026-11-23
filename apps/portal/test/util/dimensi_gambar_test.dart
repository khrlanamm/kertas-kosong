import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/bimbel/dimensi_gambar.dart';
import 'package:portal/util/bimbel/gambar.dart';

// Pembaca ukuran gambar dari header (PNG, JPEG, WebP). Berkas contoh di bawah dibuat dengan Pillow dan cwebp, ukurannya 13 x 7
// piksel, supaya pembaca diuji terhadap berkas sungguhan dan bukan hanya header buatan.

const int _lebar = 13;
const int _tinggi = 7;

final Uint8List _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAA0AAAAHCAIAAABcElBNAAAAG0lEQVR42mNkYGAQZuAmiFgYlLkZGAij4aIOAHtrBa4PbV7dAAAAAElFTkSuQmCC');

final Uint8List _jpegDasar = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAA0JCgsKCA0LCgsODg0PEyAVExISEyccHhcgLikxMC4pLSwzOko+MzZGNywtQFdBRkxOUlNSMj5aYVpQYEpRUk//2wBDAQ4ODhMREyYVFSZPNS01T09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0//wAARCAAHAA0DASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDMsfDSccLW/b+Gk8v7q0UVhSrT7mGV46vy7n//2Q==',
);

final Uint8List _jpegProgresif = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAA0JCgsKCA0LCgsODg0PEyAVExISEyccHhcgLikxMC4pLSwzOko+MzZGNywtQFdBRkxOUlNSMj5aYVpQYEpRUk//2wBDAQ4ODhMREyYVFSZPNS01T09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0//wgARCAAHAA0DASIAAhEBAxEB/8QAFgABAQEAAAAAAAAAAAAAAAAAAAQF/8QAFAEBAAAAAAAAAAAAAAAAAAAAA//aAAwDAQACEAMQAAABl0Az/8QAFxAAAwEAAAAAAAAAAAAAAAAAAAIEIf/aAAgBAQABBQJJhZs//8QAGBEAAgMAAAAAAAAAAAAAAAAAAAIDBBH/2gAIAQMBAT8Bqzvh/8QAFhEBAQEAAAAAAAAAAAAAAAAAAgAB/9oACAECAQE/AS9v/8QAFBABAAAAAAAAAAAAAAAAAAAAEP/aAAgBAQAGPwI//8QAFxABAQEBAAAAAAAAAAAAAAAAAQBBYf/aAAgBAQABPyEuQYL/2gAMAwEAAgADAAAAEI//xAAVEQEBAAAAAAAAAAAAAAAAAAAAQf/aAAgBAwEBPxCk/8QAFREBAQAAAAAAAAAAAAAAAAAAAFH/2gAIAQIBAT8Qtf/EABUQAQEAAAAAAAAAAAAAAAAAACEQ/9oACAEBAAE/EBkMf//Z',
);

final Uint8List _webpLossy = base64Decode('UklGRkYAAABXRUJQVlA4IDoAAACwAQCdASoNAAcAAoBCJbACdAEOuwSAAP74ldqra1J1C/FhshrfWaVYfnFW/rbhPfzmkUB/2l3vSiAA');
final Uint8List _webpLossless = base64Decode('UklGRiwAAABXRUJQVlA4TB8AAAAvDIABALmM6H/sIqL/ASEB4Yv/NyUDZmIWYgKAs84AAA==');
final Uint8List _webpDiperluas = base64Decode(
  'UklGRmoAAABXRUJQVlA4WAoAAAAQAAAADAAABgAAQUxQSAoAAAABB1DAiAhERP8DVlA4IDoAAACwAQCdASoNAAcAAoBCJbACdAEOuwSAAP74ldqra1J1C/FhshrfWaVYfnFW/rbhPfzmkUB/2l3vSiAA',
);

Uint8List _u32(int n) => Uint8List.fromList([(n >> 24) & 0xff, (n >> 16) & 0xff, (n >> 8) & 0xff, n & 0xff]);

/// Berkas PNG yang hanya berisi tanda tangan dan bagian IHDR (cukup untuk pembaca header; bukan gambar yang bisa didekode).
Uint8List _pngHeader(int lebar, int tinggi) => Uint8List.fromList([
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, //
  0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52,
  ..._u32(lebar),
  ..._u32(tinggi),
  8, 2, 0, 0, 0, 0, 0, 0, 0,
]);

/// Sisipkan satu segmen JPEG [penanda] berisi [isi] tepat setelah penanda awal gambar.
Uint8List _sisipJpeg(Uint8List jpeg, int penanda, List<int> isi) {
  final panjang = isi.length + 2;
  return Uint8List.fromList([...jpeg.sublist(0, 2), 0xff, penanda, panjang >> 8, panjang & 0xff, ...isi, ...jpeg.sublist(2)]);
}

void main() {
  group('bacaDimensiGambar: berkas sungguhan', () {
    final kasus = <String, Uint8List>{
      'PNG': _png,
      'JPEG dasar': _jpegDasar,
      'JPEG progresif': _jpegProgresif,
      'WebP lossy (VP8)': _webpLossy,
      'WebP lossless (VP8L)': _webpLossless,
      'WebP diperluas (VP8X, beralfa)': _webpDiperluas,
    };
    for (final e in kasus.entries) {
      test(e.key, () {
        expect(bacaDimensiGambar(e.value), (lebar: _lebar, tinggi: _tinggi));
      });
    }

    test('berkas contoh dikenali oleh tipeDariBytes yang sama dengan yang dipakai pemilih foto', () {
      expect(tipeDariBytes(_png), 'image/png');
      expect(tipeDariBytes(_jpegDasar), 'image/jpeg');
      expect(tipeDariBytes(_webpLossy), 'image/webp');
    });
  });

  group('bacaDimensiGambar: JPEG', () {
    test('melompati segmen besar sebelum bingkai (EXIF 60 KB) dan segmen komentar', () {
      final besar = _sisipJpeg(_jpegDasar, 0xe1, List.filled(60000, 0x41));
      expect(bacaDimensiGambar(besar), (lebar: _lebar, tinggi: _tinggi));
      final komentar = _sisipJpeg(besar, 0xfe, 'foto kelas'.codeUnits);
      expect(bacaDimensiGambar(komentar), (lebar: _lebar, tinggi: _tinggi));
    });

    test('byte pengisi 0xFF sebelum penanda diperbolehkan', () {
      final isi = _jpegDasar.sublist(2);
      final dengan = Uint8List.fromList([0xff, 0xd8, 0xff, 0xff, 0xff, ...isi.sublist(1)]);
      expect(dengan.sublist(0, 5), [0xff, 0xd8, 0xff, 0xff, 0xff]);
      expect(bacaDimensiGambar(dengan), (lebar: _lebar, tinggi: _tinggi));
    });

    test('ukuran besar dibaca apa adanya (65535 x 65535 piksel melewati batas)', () {
      final sof = [8, 0xff, 0xff, 0xff, 0xff, 1, 1, 0x11, 0];
      final jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 0xc0, 0, sof.length + 2, ...sof]);
      expect(bacaDimensiGambar(jpeg), (lebar: 65535, tinggi: 65535));
      expect(melebihiBatasPiksel(65535, 65535), isTrue);
    });

    test('SOF progresif (0xC2) dikenali, tabel Huffman (0xC4) dan penanda JPG (0xC8) bukan bingkai', () {
      final sof = [8, 0, 5, 0, 9, 1, 1, 0x11, 0];
      final progresif = Uint8List.fromList([0xff, 0xd8, 0xff, 0xc2, 0, sof.length + 2, ...sof]);
      expect(bacaDimensiGambar(progresif), (lebar: 9, tinggi: 5));
      for (final bukan in [0xc4, 0xc8, 0xcc]) {
        final salah = Uint8List.fromList([0xff, 0xd8, 0xff, bukan, 0, sof.length + 2, ...sof]);
        expect(bacaDimensiGambar(salah), isNull, reason: 'penanda 0x${bukan.toRadixString(16)}');
      }
    });

    test('terpotong, berhenti di data piksel tanpa bingkai, atau tinggi 0 (ditentukan penanda DNL): null', () {
      expect(bacaDimensiGambar(_jpegDasar.sublist(0, 30)), isNull);
      expect(bacaDimensiGambar(Uint8List.fromList([0xff, 0xd8, 0xff, 0xda, 0, 2])), isNull);
      expect(bacaDimensiGambar(Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9])), isNull);
      final nol = Uint8List.fromList([0xff, 0xd8, 0xff, 0xc0, 0, 11, 8, 0, 0, 0, 13, 1, 1, 0x11, 0]);
      expect(bacaDimensiGambar(nol), isNull);
    });

    test('panjang segmen rusak (kurang dari 2) atau penanda tidak diawali 0xFF: null', () {
      expect(bacaDimensiGambar(Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 0, 1, 0, 0])), isNull);
      expect(bacaDimensiGambar(Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 0, 4, 0, 0, 0x12, 0x34, 0, 0])), isNull);
    });
  });

  group('bacaDimensiGambar: PNG', () {
    test('ukuran dibaca dari IHDR, termasuk di atas 2^31 tanpa meluap', () {
      expect(bacaDimensiGambar(_pngHeader(30000, 30000)), (lebar: 30000, tinggi: 30000));
      expect(bacaDimensiGambar(_pngHeader(0xffffffff, 0xffffffff)), (lebar: 4294967295, tinggi: 4294967295));
      expect(melebihiBatasPiksel(4294967295, 4294967295), isTrue, reason: 'hasil kali meluap 64 bit, tetapi pembandingan memakai pembagian');
    });

    test('bukan bagian IHDR di awal, terpotong, atau ukuran 0: null', () {
      final salah = _pngHeader(10, 10)..setRange(12, 16, 'IDAT'.codeUnits);
      expect(bacaDimensiGambar(salah), isNull);
      expect(bacaDimensiGambar(_pngHeader(10, 10).sublist(0, 23)), isNull);
      expect(bacaDimensiGambar(_pngHeader(0, 10)), isNull);
      expect(bacaDimensiGambar(_pngHeader(10, 0)), isNull);
    });
  });

  group('bacaDimensiGambar: WebP', () {
    Uint8List webp(List<int> setelahFourcc, String fourcc) => Uint8List.fromList([...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBP'.codeUnits, ...fourcc.codeUnits, 0, 0, 0, 0, ...setelahFourcc]);

    test('VP8X: ukuran kanvas 24 bit, sampai 16 juta piksel per sisi', () {
      final isi = [0, 0, 0, 0, 0xff, 0xff, 0xff, 0x09, 0x00, 0x00];
      expect(bacaDimensiGambar(webp(isi, 'VP8X')), (lebar: 16777216, tinggi: 10));
    });

    test('VP8L: lebar dan tinggi 14 bit dikemas dalam 4 byte', () {
      // lebar - 1 = 16383 (14 bit penuh), tinggi - 1 = 16383, bit alfa dan versi 0.
      final isi = [0x2f, 0xff, 0xff, 0xff, 0x0f];
      expect(bacaDimensiGambar(webp(isi, 'VP8L')), (lebar: 16384, tinggi: 16384));
      expect(melebihiBatasPiksel(16384, 16384), isTrue);
    });

    test('VP8: kode awal harus 9D 01 2A, ukuran 14 bit, dua bit teratas adalah skala dan diabaikan', () {
      final isi = [0, 0, 0, 0x9d, 0x01, 0x2a, 0x34, 0xc2, 0x12, 0x40];
      expect(bacaDimensiGambar(webp(isi, 'VP8 ')), (lebar: 0x0234, tinggi: 0x0012));
      final rusak = [0, 0, 0, 0x00, 0x01, 0x2a, 0x34, 0x02, 0x12, 0x00];
      expect(bacaDimensiGambar(webp(rusak, 'VP8 ')), isNull);
    });

    test('terpotong atau jenis bagian tidak dikenal: null', () {
      expect(bacaDimensiGambar(_webpLossy.sublist(0, 29)), isNull);
      expect(bacaDimensiGambar(_webpLossless.sublist(0, 24)), isNull);
      expect(bacaDimensiGambar(_webpDiperluas.sublist(0, 29)), isNull);
      expect(bacaDimensiGambar(webp([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], 'ANIM')), isNull);
    });
  });

  group('bacaDimensiGambar: bukan gambar', () {
    test('kosong, pendek, GIF, dan teks biasa: null', () {
      expect(bacaDimensiGambar(Uint8List(0)), isNull);
      expect(bacaDimensiGambar(Uint8List.fromList([1, 2, 3])), isNull);
      expect(bacaDimensiGambar(Uint8List.fromList('GIF89a\r\x00\x07\x00'.codeUnits)), isNull);
      expect(bacaDimensiGambar(Uint8List.fromList('halo dunia, ini bukan gambar'.codeUnits)), isNull);
    });
  });

  group('melebihiBatasPiksel', () {
    test('tepat di batas diizinkan, satu piksel lebih ditolak', () {
      expect(melebihiBatasPiksel(10000, 5000), isFalse, reason: '50.000.000 piksel');
      expect(melebihiBatasPiksel(10001, 5000), isTrue);
      expect(melebihiBatasPiksel(5000, 10001), isTrue);
      expect(melebihiBatasPiksel(7072, 7072), isTrue, reason: '50.013.184 piksel');
      expect(melebihiBatasPiksel(7071, 7071), isFalse, reason: '49.999.041 piksel');
    });

    test('foto kamera ponsel biasa (12 sampai 48 megapiksel) lolos, 30000 x 30000 ditolak', () {
      for (final (l, t) in [(4032, 3024), (4000, 3000), (8000, 6000), (6000, 8000)]) {
        expect(melebihiBatasPiksel(l, t), isFalse, reason: '$l x $t');
      }
      expect(melebihiBatasPiksel(30000, 30000), isTrue);
    });

    test('ukuran tidak positif tidak dianggap melebihi (pembaca sudah menolaknya)', () {
      expect(melebihiBatasPiksel(0, 5), isFalse);
      expect(melebihiBatasPiksel(5, 0), isFalse);
      expect(melebihiBatasPiksel(-1, 5), isFalse);
    });

    test('batas bisa diganti', () {
      expect(melebihiBatasPiksel(100, 100, batas: 9999), isTrue);
      expect(melebihiBatasPiksel(100, 100, batas: 10000), isFalse);
    });
  });

  group('siapkanFoto menolak gambar raksasa sebelum didekode', () {
    test('PNG 30000 x 30000 yang hanya puluhan KB: FormatException berpesan Indonesia, tanpa mengolah piksel', () async {
      final raksasa = _pngHeader(30000, 30000);
      await expectLater(
        siapkanFoto(raksasa),
        throwsA(isA<FormatException>().having((e) => e.message, 'pesan', pesanFotoTerlaluBanyakPiksel)),
      );
    });

    test('JPEG dan WebP raksasa juga ditolak', () async {
      final sof = [8, 0xff, 0xff, 0xff, 0xff, 1, 1, 0x11, 0];
      final jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 0xc0, 0, sof.length + 2, ...sof]);
      await expectLater(siapkanFoto(jpeg), throwsA(isA<FormatException>()));
      final webp = Uint8List.fromList([...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBP'.codeUnits, ...'VP8X'.codeUnits, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff]);
      await expectLater(siapkanFoto(webp), throwsA(isA<FormatException>()));
    });

    test('foto berukuran wajar diteruskan ke pengolah platform (di VM mengembalikan byte apa adanya)', () async {
      final hasil = await siapkanFoto(_png);
      expect(hasil.bytes, _png);
      expect(hasil.tipe, 'image/png');
    });

    test('gambar tepat di batas piksel diteruskan, satu piksel lebih ditolak', () async {
      expect((await siapkanFoto(_pngHeader(10000, 5000))).bytes, hasLength(_pngHeader(10000, 5000).length));
      await expectLater(siapkanFoto(_pngHeader(10001, 5000)), throwsA(isA<FormatException>()));
    });

    test('header yang tidak terbaca tidak menolak foto yang sah (dekode yang menentukan)', () async {
      final tanpaIhdr = _pngHeader(10, 10)..setRange(12, 16, 'IDAT'.codeUnits);
      final hasil = await siapkanFoto(tanpaIhdr);
      expect(hasil.bytes, tanpaIhdr);
    });

    test('pemeriksaan lama tetap: kosong dan lebih dari 20 MB', () async {
      await expectLater(siapkanFoto(Uint8List(0)), throwsA(isA<ArgumentError>()));
      await expectLater(siapkanFoto(Uint8List(masukanMaksByte + 1)), throwsA(isA<ArgumentError>()));
    });
  });
}
