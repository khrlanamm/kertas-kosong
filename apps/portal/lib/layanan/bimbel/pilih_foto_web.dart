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

  input.addEventListener(
    'change',
    ((web.Event _) async {
      final berkas = input.files?.item(0);
      if (berkas == null) {
        if (!selesai.isCompleted) selesai.complete(null);
        return;
      }
      try {
        final buf = await berkas.arrayBuffer().toDart;
        final bytes = Uint8List.fromList(buf.toDart.asUint8List());
        if (!selesai.isCompleted) selesai.complete((nama: berkas.name, bytes: bytes));
      } catch (e) {
        if (!selesai.isCompleted) selesai.completeError(e);
      }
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
