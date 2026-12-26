import 'package:flutter_test/flutter_test.dart';
import 'package:portal/widget/tabel_muat.dart';

void main() {
  const tabel = '| a | b |\n|---|:-:|\n| 1 | 2 |';

  test('pisahkanTabel: tabel berdiri sendiri, sisanya tetap menyatu', () {
    for (final (isi, bagian) in const <(String, List<BagianIsi>)>[
      ('Teks biasa.\n\nTeks lain | dengan garis.', [(teks: 'Teks biasa.\n\nTeks lain | dengan garis.', kolom: null)]),
      (tabel, [(teks: tabel, kolom: 2)]),
      ('Satu.\n\nDua.\n\n$tabel\n\nTiga.', [(teks: 'Satu.\n\nDua.', kolom: null), (teks: tabel, kolom: 2), (teks: 'Tiga.', kolom: null)]),
      // Baris tepat di bawah tabel bukan baris tabel, dan menyatu dengan isi berikutnya.
      ('$tabel\nSumber: BPS\n\nTiga.', [(teks: tabel, kolom: 2), (teks: 'Sumber: BPS\n\nTiga.', kolom: null)]),
      ('$tabel\n\n$tabel', [(teks: tabel, kolom: 2), (teks: tabel, kolom: 2)]),
      ('a | b\n---|---\n1 | 2', [(teks: 'a | b\n---|---\n1 | 2', kolom: 2)]),
      // Tidak dipisah: di dalam daftar, di dalam kode, dan bila alamat tautannya ditulis di baris sendiri.
      ('- butir\n\n  | a | b |\n  |---|---|\n  | 1 | 2 |', [(teks: '- butir\n\n  | a | b |\n  |---|---|\n  | 1 | 2 |', kolom: null)]),
      ('```\n$tabel\n```', [(teks: '```\n$tabel\n```', kolom: null)]),
      ('$tabel\n\n[x]: https://contoh.id', [(teks: '$tabel\n\n[x]: https://contoh.id', kolom: null)]),
      ('', [(teks: '', kolom: null)]),
    ]) {
      expect(pisahkanTabel(isi), bagian, reason: isi);
    }
  });

  test('batasKolom: hanya kolom berkata panjang yang menyempit', () {
    expect(batasKolom([50, 60, 70], 180), double.infinity);
    expect(batasKolom([50, 60, 200], 210), 100);
    expect(batasKolom([200, 50, 200], 210), 80);
    expect(batasKolom([90, 90, 90], 210), 70);
    expect(batasKolom([], 100), double.infinity);
  });
}
