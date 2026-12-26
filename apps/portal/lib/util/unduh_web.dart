import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'unduh_isi.dart';

/// Unduh berkas teks lewat browser.
Future<void> unduhTeks(String namaBerkas, String isi, {String mime = 'text/plain'}) async =>
    _unduhBlob(namaBerkas, web.Blob([byteUnduhan(isi, mime).toJS].toJS, web.BlobPropertyBag(type: '$mime;charset=utf-8')));

/// Unduh berkas biner (mis. PDF jawaban formulir) lewat browser.
Future<void> unduhByte(String namaBerkas, Uint8List data, {String mime = 'application/octet-stream'}) async =>
    _unduhBlob(namaBerkas, web.Blob([data.toJS].toJS, web.BlobPropertyBag(type: mime)));

/// Klik tautan unduhan untuk [blob]. Alamatnya baru dicabut belakangan: Safari di iPhone membaca berkasnya sesudah pengguna menyetujui
/// unduhannya, jadi alamat yang langsung dicabut tidak mengunduh apa pun.
void _unduhBlob(String namaBerkas, web.Blob blob) {
  final url = web.URL.createObjectURL(blob);
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = namaBerkas;
  web.document.body?.append(a);
  a.click();
  a.remove();
  Timer(const Duration(seconds: 40), () => web.URL.revokeObjectURL(url));
}
