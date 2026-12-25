import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/csv.dart';
import 'package:portal/util/peramban.dart';
import 'package:portal/util/waktu.dart';

void main() {
  test('sel CSV menetralkan rumus Excel dan tetap valid', () {
    expect(selCsv('=HYPERLINK("http://contoh.id")'), '"\'=HYPERLINK(""http://contoh.id"")"');
    expect(selCsv('+6281234'), "'+6281234");
    expect(selCsv('-1'), "'-1");
    expect(selCsv('@SUM(A1)'), "'@SUM(A1)");
    expect(selCsv('\n=1+1'), '"\'\n=1+1"');
    // CR saja juga memulai baris baru di Excel: selnya harus dikutip supaya `=` sesudahnya tidak menjadi awal sel.
    expect(selCsv('a\r=1+1'), '"a\r=1+1"');
    expect(selCsv('Adik; Pejuang'), '"Adik; Pejuang"');
    expect(selCsv('Adik Pejuang'), 'Adik Pejuang');
    expect(selCsv(null), '');
    expect(selCsv(12), '12');
    expect(
      barisCsv([
        ['a', 'b'],
        ['c', null],
      ]),
      'a;b\nc;',
    );
  });

  test('nomorUntukCsv: angka panjang dikelompokkan per empat, teks lain apa adanya', () {
    expect(nomorUntukCsv('081234567890'), '0812 3456 7890');
    expect(nomorUntukCsv('0061234567'), '0061 2345 67');
    expect(nomorUntukCsv('3525011234567890'), '3525 0112 3456 7890');
    for (final teks in ['85', '61155', '08 dan catatan', 'NIS 0061234567', '+6591234567', '']) {
      expect(nomorUntukCsv(teks), teks, reason: teks);
    }
  });

  test('browser dalam aplikasi terdeteksi, Chrome dan Safari tidak', () {
    expect(adalahBrowserDalamAplikasi('Mozilla/5.0 (Linux; Android 13; wv) AppleWebKit/537.36 Instagram 300.0'), isTrue);
    expect(adalahBrowserDalamAplikasi('Mozilla/5.0 (Linux; Android 13; SM-A135F; wv) AppleWebKit/537.36 Chrome/120.0 Mobile'), isTrue);
    expect(
      adalahBrowserDalamAplikasi('Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 musical_ly_32.1'),
      isTrue,
    );
    expect(
      adalahBrowserDalamAplikasi('Mozilla/5.0 (Linux; Android 13; SM-A135F) AppleWebKit/537.36 Chrome/120.0 Mobile Safari/537.36'),
      isFalse,
    );
    expect(
      adalahBrowserDalamAplikasi(
        'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 Version/17.0 Mobile/15E148 Safari/604.1',
      ),
      isFalse,
    );
  });

  test('panjang jendela: hari dan jam mulai 24 jam, selain itu jam dan menit', () {
    expect(formatJendela(const Duration(hours: 51)), '2 hari 3 jam');
    expect(formatJendela(const Duration(hours: 48, minutes: 30)), '2 hari');
    expect(formatJendela(const Duration(hours: 24)), '1 hari');
    expect(formatJendela(const Duration(hours: 23, minutes: 59)), '23 jam 59 menit');
    expect(formatJendela(const Duration(minutes: 10)), '10 menit');
  });

  test('skor tryout: koma desimal dan tanpa titik ribuan, supaya 1000 tidak terbaca "satu koma nol" (A-224)', () {
    expect(formatSkor(650.5, desimal: 2), '650,50');
    expect(formatSkor(689.794, desimal: 2), '689,79');
    expect(formatSkor(1000, desimal: 2), '1000,00');
    expect(formatSkor(1000), '1000');
    expect(formatSkor(512.6), '513');
    expect(formatSkor(200.0), '200');
  });

  test('durasi subtes yang diketik: 1 sampai 240 menit, dengan koma atau titik; selain itu ditolak', () {
    for (final (teks, detik) in [('42,5', 2550), ('42.5', 2550), (' 30 ', 1800), ('240', 14400), ('1', 60)]) {
      expect(detikDariMenit(teks), detik, reason: teks);
    }
    for (final teks in ['0,001', '0,5', '0,99', '1.000', '241', '240,01', '-3', '1e3', 'Infinity', 'NaN', '30 menit', '']) {
      expect(detikDariMenit(teks), isNull, reason: teks);
    }
  });

  test('durasi subtes yang tersimpan kembali ke detik yang sama dari teks kolomnya', () {
    expect([1800, 2550, 6000, 2555].map(menitDariDetik), ['30', '42,5', '100', '42,58']);
    expect([for (var d = 60; d <= 14400; d++) if (detikDariMenit(menitDariDetik(d)) != d) d], isEmpty);
  });
}
