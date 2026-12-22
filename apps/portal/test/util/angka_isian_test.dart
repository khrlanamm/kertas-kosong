import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:portal/data/model.dart';
import 'package:portal/util/angka_isian.dart';

// Cara portal membaca isian angka harus sama dengan server (functions/src/penilaian.ts, `keAngka`).

Soal _isian(List<String> kunci, {bool numerik = true}) =>
    Soal(id: 's', subtesId: 'pk', urutan: 1, tipe: TipeSoal.isian, teks: 'Berapa?', kunciIsian: KunciIsian(jawaban: kunci, numerik: numerik));

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  test('bentuk yang diterima server', () {
    const contoh = <String, double?>{
      '12': 12,
      ' 12 ': 12,
      '+7': 7,
      '-3': -3,
      '2,5': 2.5,
      '2.5': 2.5,
      '1.250,5': 1250.5,
      '1.250': 1.25,
      '3/4': 0.75,
      '-1/2': -0.5,
      '3/0': null,
      '': null,
      'dua': null,
      '1,2,3': null,
      '1.2.3': null,
      '-': null,
    };
    for (final e in contoh.entries) {
      expect(keAngkaIsian(e.key), e.value, reason: '"${e.key}"');
    }
  });

  test('keterangan untuk peserta', () {
    expect(keteranganAngka(''), isNull);
    expect(keteranganAngka('12'), isNull);
    expect(keteranganAngka('-3'), isNull);
    expect(keteranganAngka('3/4'), 'Terbaca sebagai 0,75.');
    expect(keteranganAngka('dua'), 'Belum terbaca sebagai angka.');
    expect(keteranganAngka('1.250'), 'Terbaca sebagai 1,25. Untuk ribuan, tulis tanpa titik: 1250.');
    expect(keteranganAngka('10,0'), 'Terbaca sebagai 10.');
  });

  group('kunci isian angka', () {
    test('kunci yang bukan angka ditolak, karena semua peserta akan dinilai salah', () {
      expect(_isian(['dua setengah']).periksa(), contains('bukan angka'));
      expect(_isian(['12', 'dua belas']).periksa(), contains('dua belas'));
      expect(_isian(['fotosintesis'], numerik: false).periksa(), isNull);
    });

    test('titik ribuan yang terbaca desimal ditolak', () {
      expect(_isian(['1.000']).periksa(), contains('1000'));
      expect(_isian(['0.125']).periksa(), isNull);
      expect(_isian(['1.250,5', '3/4', '']).periksa(), isNull);
    });
  });
}
