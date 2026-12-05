import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:qr/qr.dart';

import '../../data/bimbel/model_sertifikat.dart';
import 'sertifikat.dart';

// Gambar QR verifikasi sertifikat untuk dicetak (Canva): PNG hitam-putih 1 bit, koreksi galat tinggi (H) supaya tetap
// terbaca walau tercetak kecil atau sedikit kotor, zona tenang 4 modul, dan sisi minimal [sisiQrMinimal] piksel. PNG dan ZIP
// dibuat di peramban dengan Dart murni (tanpa dart:ui), jadi bisa diuji tanpa layar.

/// Sisi gambar QR paling kecil (piksel), termasuk zona tenang.
const int sisiQrMinimal = 600;

/// Lebar zona tenang dalam modul (standar QR).
const int zonaTenangQr = 4;

/// Matriks modul QR (true = gelap) untuk [data] dengan koreksi galat H.
List<List<bool>> matriksQrSertifikat(String data) {
  final kode = QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.H);
  final gambar = QrImage(kode);
  final n = gambar.moduleCount;
  return List.generate(n, (b) => List.generate(n, (k) => gambar.isDark(b, k), growable: false), growable: false);
}

/// PNG QR untuk [data]: tiap modul [skala] piksel (bulat, minimal cukup untuk [sisiMinimal]) ditambah zona tenang.
Uint8List pngQr(String data, {int sisiMinimal = sisiQrMinimal}) {
  final matriks = matriksQrSertifikat(data);
  final modul = matriks.length + 2 * zonaTenangQr;
  final skala = (sisiMinimal + modul - 1) ~/ modul;
  final sisi = modul * skala;
  final bytePerBaris = (sisi + 7) ~/ 8;
  // Satu baris piksel: bit 1 = putih, 0 = hitam (grayscale 1 bit), diawali byte filter 0.
  final mentah = Uint8List((bytePerBaris + 1) * sisi);
  for (var y = 0; y < sisi; y++) {
    final barisModul = y ~/ skala - zonaTenangQr;
    final awal = y * (bytePerBaris + 1);
    for (var x = 0; x < sisi; x++) {
      final kolomModul = x ~/ skala - zonaTenangQr;
      final gelap =
          barisModul >= 0 && barisModul < matriks.length && kolomModul >= 0 && kolomModul < matriks.length && matriks[barisModul][kolomModul];
      if (!gelap) mentah[awal + 1 + (x >> 3)] |= 0x80 >> (x & 7);
    }
  }
  final ihdr = ByteData(13)
    ..setUint32(0, sisi)
    ..setUint32(4, sisi)
    ..setUint8(8, 1) // kedalaman bit
    ..setUint8(9, 0) // grayscale
    ..setUint8(10, 0)
    ..setUint8(11, 0)
    ..setUint8(12, 0);
  final keluar = BytesBuilder(copy: false)
    ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    ..add(_potongan('IHDR', ihdr.buffer.asUint8List()))
    ..add(_potongan('IDAT', const ZLibEncoder().encodeBytes(mentah)))
    ..add(_potongan('IEND', Uint8List(0)));
  return keluar.toBytes();
}

Uint8List _potongan(String jenis, List<int> isi) {
  final jenisByte = jenis.codeUnits;
  final b = BytesBuilder(copy: false);
  final panjang = ByteData(4)..setUint32(0, isi.length);
  b.add(panjang.buffer.asUint8List());
  b.add(jenisByte);
  b.add(isi);
  final crc = ByteData(4)..setUint32(0, _crc32([...jenisByte, ...isi]));
  b.add(crc.buffer.asUint8List());
  return b.toBytes();
}

final List<int> _tabelCrc = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
  }
  return c;
}, growable: false);

int _crc32(List<int> data) {
  var c = 0xFFFFFFFF;
  for (final b in data) {
    c = _tabelCrc[(c ^ b) & 0xFF] ^ (c >>> 8);
  }
  return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

/// ZIP berisi satu PNG QR per sertifikat sah di [daftar] (nama berkas dari nomornya, lihat [namaBerkasQrSemua]); yang
/// dicabut tidak ikut. PNG sudah termampatkan, jadi disimpan tanpa kompresi ulang.
Uint8List zipQrSertifikat(List<SertifikatAdmin> daftar) {
  final nama = namaBerkasQrSemua(daftar);
  final arsip = Archive();
  for (final s in daftar) {
    final n = nama[s.kode];
    if (n == null) continue;
    final png = pngQr(urlVerifikasiSertifikat(s.kode));
    arsip.add(ArchiveFile.noCompress(n, png.length, png));
  }
  return ZipEncoder().encodeBytes(arsip);
}

/// Nama berkas ZIP QR untuk program berjudul [judul].
String namaBerkasZipQr(String judul) {
  final aman = judul.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return 'qr-sertifikat${aman.isEmpty ? '' : '-$aman'}.zip';
}

/// Nama berkas CSV sertifikat untuk program berjudul [judul].
String namaBerkasCsvSertifikat(String judul) {
  final aman = judul.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return 'sertifikat${aman.isEmpty ? '' : '-$aman'}.csv';
}
