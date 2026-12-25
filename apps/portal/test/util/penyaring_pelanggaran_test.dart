import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/penyaring_pelanggaran.dart';

void main() {
  final awal = DateTime.utc(2027, 5, 1, 3);
  DateTime sesudah(int ms) => awal.add(Duration(milliseconds: ms));

  test('kejadian sejenis yang beruntun dicatat sekali, dan jedanya dihitung dari yang dicatat', () {
    final p = PenyaringPelanggaran();
    expect([for (final ms in [0, 500, 1000]) p.catat('salin', sesudah(ms))], [true, false, false]);
    // Yang tidak dicatat tidak memperpanjang jeda: menahan tombol terus-menerus tetap terlihat di catatan.
    expect(p.catat('salin', sesudah(1500)), isTrue);
    expect(p.catat('salin', sesudah(2999)), isFalse);
  });

  test('pindah tab, kehilangan jendela, dan keluar layar penuh adalah satu perbuatan, apa pun urutannya', () {
    for (final urutan in [
      ['keluarTab', 'keluarLayarPenuh', 'keluarJendela'],
      ['keluarLayarPenuh', 'keluarTab', 'keluarJendela'],
    ]) {
      final p = PenyaringPelanggaran();
      expect([for (final (i, jenis) in urutan.indexed) p.catat(jenis, sesudah(i * 200))], [true, false, false], reason: '$urutan');
    }
  });

  test('perbuatan yang berbeda tetap dicatat masing-masing', () {
    final p = PenyaringPelanggaran();
    expect([for (final jenis in ['salin', 'cetak', 'keluarTab']) p.catat(jenis, awal)], [true, true, true]);
  });

  test('jam perangkat yang dimundurkan tidak menghentikan pencatatan', () {
    final p = PenyaringPelanggaran();
    expect(p.catat('salin', awal), isTrue);
    expect(p.catat('salin', awal.subtract(const Duration(minutes: 10))), isTrue);
    expect(p.catat('salin', awal.subtract(const Duration(minutes: 10) - const Duration(milliseconds: 300))), isFalse);
  });
}
