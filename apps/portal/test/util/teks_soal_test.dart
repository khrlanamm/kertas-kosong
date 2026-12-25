import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/teks_soal.dart';

void main() {
  test('tanda Markdown dan pembungkus rumus dibuang', () {
    expect(polosSoal('## Soal\n\n**Berapa** nilai `x` pada \$x^2 - 4 = 0\$? ![g](https://a.id/b.png)'), 'Soal Berapa nilai x pada x^2 - 4 = 0? [gambar]');
    expect(polosSoal('> Kutipan\n\n- satu\n- dua'), 'Kutipan satu dua');
    expect(polosSoal('| A | B |\n|---|---|\n| 1 | 2 |'), '| A | B | | 1 | 2 |');
  });

  test('tanda yang mengubah arti soal tetap ada', () {
    expect(polosSoal(r'bila $x > 0$ dan $|y| < 2$'), 'bila x > 0 dan |y| < 2');
    expect(polosSoal(r'$x \neq 0$, $a \leq b$, $\frac{1}{2} \times \pi$'), 'x ≠ 0, a ≤ b, 1/2 × π');
  });

  test('perintah LaTeX lain tidak tertinggal sebagai kata', () {
    expect(polosSoal(r'$\left( a_1 \right)$'), '( a1 )');
  });

  test('alamat gambar: menurut urutannya, tanpa pengulangan, dan tanpa yang bukan dari tempat sendiri', () {
    const situs = 'https://kertaskosong.id/gambar';
    expect(alamatGambar('![grafik]($situs/a.png) lalu ![120x80]( $situs/b.png ) dan ![]($situs/a.png)'), ['$situs/a.png', '$situs/b.png']);
    expect(alamatGambar('![](https://contoh.com/pelacak.gif) ![](http://kertaskosong.id/c.png) [tautan]($situs/d.png)'), isEmpty);
    expect(alamatGambar('Soal tanpa gambar'), isEmpty);
  });
}
