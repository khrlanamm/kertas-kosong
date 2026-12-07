import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `pilih_foto_web.dart` tidak dikompilasi oleh flutter test, jadi pembacaan berkas di sana dijaga lewat pemindaian sumber
/// (seperti `web_js_test.dart`): isi berkas hanya boleh dibaca lewat `bacaBerkasFoto`, yang memeriksa ukuran lebih dulu
/// (logikanya teruji di VM pada bimbel/daftar/bagian_foto_test.dart). Berkas video atau RAW ratusan MB tidak boleh sampai ke `arrayBuffer`.
void main() {
  test('pilih_foto_web.dart memeriksa ukuran berkas sebelum arrayBuffer lewat bacaBerkasFoto', () {
    final isi = File('lib/layanan/bimbel/pilih_foto_web.dart').readAsStringSync();
    expect(RegExp(r'\barrayBuffer\(').allMatches(isi), hasLength(1), reason: 'satu-satunya pembacaan isi berkas');
    final panggilan = isi.indexOf('bacaBerkasFoto(');
    expect(panggilan, greaterThanOrEqualTo(0), reason: 'pembacaan harus lewat bacaBerkasFoto');
    expect(isi.indexOf('arrayBuffer('), greaterThan(panggilan), reason: 'arrayBuffer hanya boleh ada di dalam pembaca yang diberikan ke bacaBerkasFoto');
    expect(isi, contains('ukuran: berkas.size'), reason: 'ukuran dari peramban, tanpa membaca isi');
  });
}
