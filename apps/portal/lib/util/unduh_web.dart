import 'dart:js_interop';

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
