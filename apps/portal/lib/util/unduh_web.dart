import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'unduh_isi.dart';

/// Unduh berkas teks lewat browser.
Future<void> unduhTeks(String namaBerkas, String isi, {String mime = 'text/plain'}) async {
  final data = byteUnduhan(isi, mime);
  final blob = web.Blob([data.toJS].toJS, web.BlobPropertyBag(type: '$mime;charset=utf-8'));
  final url = web.URL.createObjectURL(blob);
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = namaBerkas;
  web.document.body?.append(a);
  a.click();
  a.remove();
  web.URL.revokeObjectURL(url);
}

/// Unduh berkas biner (mis. PDF jawaban formulir) lewat browser.
Future<void> unduhByte(String namaBerkas, Uint8List data, {String mime = 'application/octet-stream'}) async {
  final blob = web.Blob([data.toJS].toJS, web.BlobPropertyBag(type: mime));
  final url = web.URL.createObjectURL(blob);
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = namaBerkas;
  web.document.body?.append(a);
  a.click();
  a.remove();
  web.URL.revokeObjectURL(url);
}
