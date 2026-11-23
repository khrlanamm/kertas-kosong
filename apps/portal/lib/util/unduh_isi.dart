import 'dart:convert';
import 'dart:typed_data';

/// Byte berkas unduhan. Hanya CSV yang diberi BOM UTF-8 (supaya Excel membaca UTF-8 dengan benar); JSON dan
/// teks lain tidak boleh berawalan BOM karena banyak pembaca JSON menolaknya.
Uint8List byteUnduhan(String isi, String mime) {
  final csv = mime.toLowerCase().startsWith('text/csv');
  return utf8.encode(csv ? '\uFEFF$isi' : isi);
}
