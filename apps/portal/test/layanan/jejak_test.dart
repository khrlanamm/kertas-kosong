import 'package:flutter_test/flutter_test.dart';
import 'package:portal/layanan/repo.dart';

// Catatan pengawasan tryout: ditulis browser peserta, dibaca admin.

void main() {
  final waktu = DateTime.utc(2027, 5, 3, 4);
  final ms = waktu.millisecondsSinceEpoch;

  test('butir yang bentuk atau waktunya tidak sah dilewati, yang sah tetap terbaca menurut urutannya', () {
    final catatan = uraiJejak('pu', [
      'salin@$ms',
      'salin@99999999999999999',
      'salin@abc',
      'salin@-5',
      'salin',
      'salin@$ms@$ms',
      42,
      {'jenis': 'salin'},
      null,
      'keluarTab@${ms + 1000}',
    ]);
    expect([for (final c in catatan) (c.subtesId, c.jenis, c.waktu.toUtc())], [
      ('pu', 'salin', waktu),
      ('pu', 'keluarTab', waktu.add(const Duration(seconds: 1))),
    ]);
  });

  test('sesudah 300 catatan hanya hitungannya yang ditulis: rules menolak jejak yang lebih panjang bersama hitungannya', () {
    expect(isianPelanggaran('salin', waktu: waktu, tercatat: maksJejak - 1).keys, ['pelanggaran', 'jejak']);
    expect(isianPelanggaran('salin', waktu: waktu, tercatat: maksJejak).keys, ['pelanggaran']);
  });
}
