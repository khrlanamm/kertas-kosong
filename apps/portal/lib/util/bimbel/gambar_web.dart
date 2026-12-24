import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'gambar.dart';
import 'potong_persegi.dart';

/// Perkecil foto di browser: dekode lewat `HTMLImageElement`, gambar ulang di kanvas berlatar putih,
/// lalu `toBlob('image/jpeg')`. Hanya dikompilasi untuk web (`flutter build web`). Bila [potong] ada, hasilnya persegi
/// dari potongan itu (sisi paling besar [sisiMaks], tidak diperbesar). Browser memutar foto menurut EXIF saat dekode,
/// jadi `naturalWidth`/`naturalHeight` dan potongan (pecahan) mengikuti foto yang tampil tegak.
Future<FotoSiap> siapkanFotoPlatform(Uint8List bytes, int sisiMaks, double mutu, {Potongan? potong, required int maksByte}) async {
  final tipeMasukan = tipeDariBytes(bytes);
  if (tipeMasukan == null) throw const FormatException('Berkas harus berupa gambar JPEG, PNG, atau WebP.');

  final blobMasukan = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: tipeMasukan));
  final url = web.URL.createObjectURL(blobMasukan);
  try {
    final img = web.HTMLImageElement()..src = url;
    try {
      await img.decode().toDart;
    } catch (_) {
      throw const FormatException('Berkas gambar tidak bisa dibaca.');
    }
    final asalLebar = img.naturalWidth;
    final asalTinggi = img.naturalHeight;
    if (asalLebar <= 0 || asalTinggi <= 0) throw const FormatException('Ukuran gambar tidak terbaca.');

    final web.HTMLCanvasElement kanvas;
    if (potong == null) {
      final target = ukuranTarget(asalLebar, asalTinggi, sisiMaks);
      kanvas = _kanvasPutih(target.lebar, target.tinggi);
      _konteks(kanvas).drawImage(img, 0, 0, target.lebar, target.tinggi);
    } else {
      final p = potonganPiksel(potong, asalLebar, asalTinggi);
      kanvas = _perkecilPersegi(img, p.x, p.y, p.sisi, sisiHasilPersegi(p.sisi, sisiMaks: sisiMaks));
    }

    // Bila hasil masih melewati batas, turunkan mutu bertahap (maksimal 3 kali).
    var m = mutu;
    for (var i = 0; ; i++) {
      final hasil = await _keJpeg(kanvas, m);
      if (hasil.length <= maksByte || i >= 3 || m <= 0.3) {
        return (bytes: hasil, lebar: kanvas.width, tinggi: kanvas.height, tipe: 'image/jpeg');
      }
      m = m * 0.75;
    }
  } finally {
    web.URL.revokeObjectURL(url);
  }
}

web.HTMLCanvasElement _kanvasPutih(int lebar, int tinggi) {
  final kanvas = web.HTMLCanvasElement()
    ..width = lebar
    ..height = tinggi;
  // Latar putih: PNG/WebP transparan jadi putih, bukan hitam, saat dikonversi ke JPEG.
  final ctx = _konteks(kanvas)
    ..fillStyle = '#ffffff'.toJS
    ..fillRect(0, 0, lebar, tinggi);
  ctx.imageSmoothingQuality = 'high';
  return kanvas;
}

web.CanvasRenderingContext2D _konteks(web.HTMLCanvasElement kanvas) {
  final ctx = kanvas.getContext('2d') as web.CanvasRenderingContext2D?;
  if (ctx == null) throw const FormatException('Browser ini tidak mendukung pengolahan gambar.');
  return ctx;
}

/// Potong persegi ([sx], [sy], [sisi]) dari [img] lalu perkecil ke [target]. Pengecilan besar (mis. 3024 ke 1080) dibagi
/// beberapa langkah setengah ukuran: satu langkah besar di kanvas membuat foto tampak kasar di beberapa browser.
web.HTMLCanvasElement _perkecilPersegi(web.HTMLImageElement img, int sx, int sy, int sisi, int target) {
  int berikutnya(int s) => s > target * 2 ? math.max(target, s ~/ 2) : target;
  var ukuran = berikutnya(sisi);
  var kanvas = _kanvasPutih(ukuran, ukuran);
  _konteks(kanvas).drawImage(img, sx, sy, sisi, sisi, 0, 0, ukuran, ukuran);
  while (ukuran > target) {
    final baru = berikutnya(ukuran);
    final berikut = _kanvasPutih(baru, baru);
    _konteks(berikut).drawImage(kanvas, 0, 0, ukuran, ukuran, 0, 0, baru, baru);
    kanvas = berikut;
    ukuran = baru;
  }
  return kanvas;
}

Future<Uint8List> _keJpeg(web.HTMLCanvasElement kanvas, double mutu) async {
  final selesai = Completer<web.Blob?>();
  kanvas.toBlob(((web.Blob? b) => selesai.complete(b)).toJS, 'image/jpeg', mutu.toJS);
  final blob = await selesai.future;
  if (blob == null) throw const FormatException('Gagal membuat gambar JPEG.');
  final buf = await blob.arrayBuffer().toDart;
  return buf.toDart.asUint8List();
}
