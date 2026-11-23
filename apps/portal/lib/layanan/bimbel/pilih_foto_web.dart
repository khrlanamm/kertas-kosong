import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'pilih_foto.dart';

/// Buka pemilih berkas browser (hanya JPEG, PNG, WebP; tanpa kamera aplikasi). Mengembalikan null bila dibatalkan.
Future<BerkasFoto?> pilihFotoPlatform() async {
  final selesai = Completer<BerkasFoto?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/jpeg,image/png,image/webp';

  Future<void> baca(web.File berkas) async {
    try {
      final buf = await berkas.arrayBuffer().toDart;
      final bytes = Uint8List.fromList(buf.toDart.asUint8List());
      if (!selesai.isCompleted) selesai.complete((nama: berkas.name, bytes: bytes));
    } catch (e) {
      if (!selesai.isCompleted) selesai.completeError(e);
    }
  }

  // Pendengar JS harus mengembalikan void (bukan Future), jadi pembacaan berkas dijalankan terpisah.
  input.addEventListener(
    'change',
    ((web.Event _) {
      final berkas = input.files?.item(0);
      if (berkas == null) {
        if (!selesai.isCompleted) selesai.complete(null);
        return;
      }
      unawaited(baca(berkas));
    }).toJS,
  );
  input.addEventListener(
    'cancel',
    ((web.Event _) {
      if (!selesai.isCompleted) selesai.complete(null);
    }).toJS,
  );

  input.click();
  return selesai.future;
}
