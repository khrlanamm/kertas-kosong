import 'dart:typed_data';

/// Pembaca ukuran gambar (lebar dan tinggi piksel) dari header berkas PNG, JPEG, dan WebP, tanpa mendekode pikselnya.
/// Murni (tanpa dart:html atau dart:js), jadi teruji di VM. Dipakai `siapkanFoto` untuk menolak gambar yang dekodenya
/// akan menghabiskan memori tab sebelum gambar itu didekode.

/// Batas lebar kali tinggi gambar masukan (piksel). Dekode memakai sekitar 4 byte per piksel, jadi 50 juta piksel sekitar
/// 200 MB. Batas byte berkas ([masukanMaksByte] di gambar.dart) tidak cukup: PNG satu warna berukuran 30000 x 30000
/// hanya puluhan KB tetapi butuh beberapa GB saat didekode.
const int batasPikselMasukan = 50 * 1000 * 1000;

/// Lebar dan tinggi gambar dalam piksel.
typedef DimensiGambar = ({int lebar, int tinggi});

/// Ukuran gambar menurut header [b], atau null bila bukan PNG, JPEG, atau WebP, headernya terpotong atau rusak, atau ukurannya
/// tidak positif. Hanya membaca header: tidak ada jaminan bahwa isi gambarnya sah.
DimensiGambar? bacaDimensiGambar(Uint8List b) {
  if (b.length >= 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4e && b[3] == 0x47) return _dimensiPng(b);
  if (b.length >= 4 && b[0] == 0xff && b[1] == 0xd8 && b[2] == 0xff) return _dimensiJpeg(b);
  if (b.length >= 12 && _ascii(b, 0, 'RIFF') && _ascii(b, 8, 'WEBP')) return _dimensiWebp(b);
  return null;
}

/// Apakah [lebar] kali [tinggi] melebihi [batas] piksel. Dibandingkan lewat pembagian supaya tidak meluap untuk ukuran
/// sangat besar (lebar PNG bisa mencapai 4 miliar).
bool melebihiBatasPiksel(int lebar, int tinggi, {int batas = batasPikselMasukan}) => lebar > 0 && tinggi > 0 && lebar > batas ~/ tinggi;

bool _ascii(Uint8List b, int dari, String s) {
  if (dari + s.length > b.length) return false;
  for (var i = 0; i < s.length; i++) {
    if (b[dari + i] != s.codeUnitAt(i)) return false;
  }
  return true;
}

DimensiGambar? _ukuran(int lebar, int tinggi) => lebar > 0 && tinggi > 0 ? (lebar: lebar, tinggi: tinggi) : null;

/// Bilangan 32 bit big-endian. Memakai perkalian, bukan geser, karena geser di dart2js bertanda 32 bit.
int _u32Be(Uint8List b, int o) => b[o] * 0x1000000 + ((b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3]);

int _u16Be(Uint8List b, int o) => (b[o] << 8) | b[o + 1];

int _u16Le(Uint8List b, int o) => b[o] | (b[o + 1] << 8);

/// PNG: tanda tangan 8 byte, lalu bagian IHDR (panjang 4 byte, "IHDR", lebar 4 byte, tinggi 4 byte).
DimensiGambar? _dimensiPng(Uint8List b) {
  if (b.length < 24 || !_ascii(b, 12, 'IHDR')) return null;
  return _ukuran(_u32Be(b, 16), _u32Be(b, 20));
}

/// JPEG: menelusuri segmen sampai penanda SOF (awal bingkai) yang memuat tinggi dan lebar.
DimensiGambar? _dimensiJpeg(Uint8List b) {
  var i = 2; // melewati penanda awal gambar (FFD8)
  while (i + 1 < b.length) {
    if (b[i] != 0xff) return null;
    // Penanda boleh didahului byte pengisi 0xFF.
    var posisi = i + 1;
    while (b[posisi] == 0xff) {
      posisi++;
      if (posisi >= b.length) return null;
    }
    final penanda = b[posisi];
    i = posisi + 1; // awal bidang panjang segmen
    // Penanda tanpa isi: TEM, RST0..RST7, dan SOI.
    if (penanda == 0x01 || (penanda >= 0xd0 && penanda <= 0xd8)) continue;
    // Akhir gambar atau awal data piksel tanpa bingkai ditemukan: header tidak memuat ukuran.
    if (penanda == 0xd9 || penanda == 0xda) return null;
    if (i + 2 > b.length) return null;
    final panjang = _u16Be(b, i);
    if (panjang < 2) return null;
    final bingkai = penanda >= 0xc0 && penanda <= 0xcf && penanda != 0xc4 && penanda != 0xc8 && penanda != 0xcc;
    if (bingkai) {
      // Panjang (2), presisi (1), tinggi (2), lebar (2).
      if (i + 7 > b.length) return null;
      return _ukuran(_u16Be(b, i + 5), _u16Be(b, i + 3));
    }
    i += panjang;
  }
  return null;
}

/// WebP: bagian pertama setelah "RIFF....WEBP" adalah `VP8 ` (lossy), `VP8L` (lossless), atau `VP8X` (diperluas, memuat
/// ukuran kanvas).
DimensiGambar? _dimensiWebp(Uint8List b) {
  if (_ascii(b, 12, 'VP8 ')) {
    // Tag bingkai 3 byte, kode awal 9D 01 2A, lalu lebar dan tinggi 14 bit little-endian.
    if (b.length < 30 || b[23] != 0x9d || b[24] != 0x01 || b[25] != 0x2a) return null;
    return _ukuran(_u16Le(b, 26) & 0x3fff, _u16Le(b, 28) & 0x3fff);
  }
  if (_ascii(b, 12, 'VP8L')) {
    // Tanda tangan 0x2F, lalu (lebar - 1) 14 bit dan (tinggi - 1) 14 bit yang dikemas dalam 4 byte little-endian.
    if (b.length < 25 || b[20] != 0x2f) return null;
    final lebar = (b[21] | ((b[22] & 0x3f) << 8)) + 1;
    final tinggi = ((b[22] >> 6) | (b[23] << 2) | ((b[24] & 0x0f) << 10)) + 1;
    return _ukuran(lebar, tinggi);
  }
  if (_ascii(b, 12, 'VP8X')) {
    // Bendera (1) dan cadangan (3), lalu (lebar kanvas - 1) dan (tinggi kanvas - 1), masing-masing 24 bit little-endian.
    if (b.length < 30) return null;
    final lebar = (b[24] | (b[25] << 8) | (b[26] << 16)) + 1;
    final tinggi = (b[27] | (b[28] << 8) | (b[29] << 16)) + 1;
    return _ukuran(lebar, tinggi);
  }
  return null;
}
