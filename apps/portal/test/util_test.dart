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

  test('usia dihitung sampai tanggal', () {
    final sekarang = DateTime(2027, 2, 1);
    expect(usiaPada('2009-02-01', sekarang), 18);
    expect(usiaPada('2009-02-02', sekarang), 17);
    expect(usiaPada('2009-03-01', sekarang), 17);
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
}
