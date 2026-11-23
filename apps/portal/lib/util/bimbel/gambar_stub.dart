import 'dart:typed_data';

import 'gambar.dart';

/// Platform tanpa pengolah gambar (uji unit, aplikasi non-web): bytes dikembalikan apa adanya.
/// Ukuran tidak diketahui (0); tipe diambil dari tanda tangan berkas, atau `application/octet-stream`.
Future<FotoSiap> siapkanFotoPlatform(Uint8List bytes, int sisiMaks, double mutu) async {
  return (bytes: bytes, lebar: 0, tinggi: 0, tipe: tipeDariBytes(bytes) ?? 'application/octet-stream');
}
