import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../../data/bimbel/kontrak.dart';
import 'gambar.dart';

/// Perkecil foto di browser: dekode lewat `HTMLImageElement`, gambar ulang di kanvas berlatar putih,
/// lalu `toBlob('image/jpeg')`. Hanya dikompilasi untuk web (`flutter build web`).
Future<FotoSiap> siapkanFotoPlatform(Uint8List bytes, int sisiMaks, double mutu) async {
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

    final target = ukuranTarget(asalLebar, asalTinggi, sisiMaks);
    final kanvas = web.HTMLCanvasElement()
      ..width = target.lebar
      ..height = target.tinggi;
    final ctx = kanvas.getContext('2d') as web.CanvasRenderingContext2D?;
    if (ctx == null) throw const FormatException('Peramban tidak mendukung pengolahan gambar.');
    // Latar putih: PNG/WebP transparan jadi putih, bukan hitam, saat dikonversi ke JPEG.
    ctx.fillStyle = '#ffffff'.toJS;
    ctx.fillRect(0, 0, target.lebar, target.tinggi);
    ctx.drawImage(img, 0, 0, target.lebar, target.tinggi);

    // Bila hasil masih melewati batas foto server, turunkan mutu bertahap (maksimal 3 kali).
    var m = mutu;
    for (var i = 0; ; i++) {
      final hasil = await _keJpeg(kanvas, m);
      if (hasil.length <= Kontrak.batasFotoMaksByte|| i >= 3 || m <= 0.3) {
        return (bytes: hasil, lebar: target.lebar, tinggi: target.tinggi, tipe: 'image/jpeg');
      }
      m = m * 0.75;
    }
  } finally {
    web.URL.revokeObjectURL(url);
  }
}

Future<Uint8List> _keJpeg(web.HTMLCanvasElement kanvas, double mutu) async {
  final selesai = Completer<web.Blob?>();
  kanvas.toBlob(((web.Blob? b) => selesai.complete(b)).toJS, 'image/jpeg', mutu.toJS);
  final blob = await selesai.future;
  if (blob == null) throw const FormatException('Gagal membuat gambar JPEG.');
  final buf = await blob.arrayBuffer().toDart;
  return buf.toDart.asUint8List();
}
