import 'dart:typed_data';

/// Unduh berkas teks. Belum didukung di luar web.
Future<void> unduhTeks(String namaBerkas, String isi, {String mime = 'text/plain'}) async {
  throw UnsupportedError('Unduh berkas hanya tersedia di versi web.');
}

/// Unduh berkas biner (mis. PDF). Belum didukung di luar web.
Future<void> unduhByte(String namaBerkas, Uint8List data, {String mime = 'application/octet-stream'}) async {
  throw UnsupportedError('Unduh berkas hanya tersedia di versi web.');
}
