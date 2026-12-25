import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/periksa_versi.dart';

void main() {
  test('versi dibaca dari versi.json', () {
    expect(bacaVersi('{"versi":"2026-12-26-1000-bbbbbbb"}\n'), '2026-12-26-1000-bbbbbbb');
  });

  test('jawaban lain tidak pernah dianggap versi', () {
    // Hosting menjawab index.html dengan status 200 selama versi.json belum pernah dirilis.
    for (final isi in [null, '', '<!DOCTYPE html><html></html>', '"2026"', '[]', '{}', '{"versi":3}', '{"versi":""}']) {
      expect(bacaVersi(isi), isNull, reason: '$isi');
    }
  });

  test('di luar browser tidak ada yang diperiksa', () async {
    expect(await ambilVersiTerpasang(), isNull);
  });
}
