import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/teks_soal.dart';

void main() {
  test('tanda tebal, miring, dan daftar serta pembungkus rumus dibuang', () {
    expect(polosSoal('**Berapa** nilai *x* pada \$x^2 - 4 = 0\$? ![g](https://a.id/b.png)'), 'Berapa nilai x pada x^2 - 4 = 0? [gambar]');
    expect(polosSoal('Pilih:\n\n- satu\n- dua'), 'Pilih: satu dua');
  });

  test('tanda lain tetap ada, sama seperti di layar soal (A-226)', () {
    for (final apaAdanya in const [
      '2*3*4 = 24',
      '2 * 3 * 4',
      'Isi (1)____ dan (2)____',
      r'US$ 5 juta dan US$ 10 juta',
      '- 5',
      '> 5',
      '5.',
      '|y| < 2',
      '## Soal',
    ]) {
      expect(polosSoal(apaAdanya), apaAdanya);
    }
    expect(polosSoal(r'\*bukan miring\*'), '*bukan miring*');
    expect(polosSoal('## Soal\n\nBerapa nilai `x`?'), '## Soal Berapa nilai `x`?');
    expect(polosSoal('> Kutipan\n\n- satu\n- dua'), '> Kutipan satu dua');
    expect(polosSoal(r'$25\%$ dari 80'), '25% dari 80');
    expect(polosSoal(r'Hitung $\lim_{x \to 0} \frac{\sin x}{x}$'), 'Hitung lim x → 0 sin x/x');
  });

  test('tabel disebut, isinya tidak; kalimat di sekitarnya dan nilai mutlak tetap ada (A-224)', () {
    expect(polosSoal('| A | B |\n|---|---|\n| 1 | 2 |'), '[tabel]');
    expect(polosSoal('Tabel berikut:\n\n| Minggu | Tinggi |\n| :-- | --: |\n| 1 | 5 |\n| 2 | 8 |\n\nBerapa selisihnya?'), 'Tabel berikut: [tabel] Berapa selisihnya?');
    expect(polosSoal('Nilai \$|x|\$ terkecil?\n\n---\n\nPilih satu.'), 'Nilai |x| terkecil? --- Pilih satu.');
  });

  test('nama fungsi dan tanda jumlah pada rumus tetap terbaca (A-224)', () {
    expect(polosSoal(r'$\bar{x} = \frac{\sum x_i}{n}$'), 'x = Σ xi/n');
    expect(polosSoal(r'Nilai $\sin 30^\circ$ dan $2\cos\theta$, lalu $\sin^2 x$'), 'Nilai sin 30^° dan 2cos θ, lalu sin^2 x');
    expect(polosSoal(r'$\log_2 8 + \ln(x)$, $\lim_{x \to 0} f(x)$'), 'log2 8 + ln (x), lim x → 0 f(x)');
    expect(polosSoal(r'$\int_0^1 x$, $\angle A \approx 60$, $\Delta t$'), '∫0^1 x, ∠ A ≈ 60, Δ t');
  });

  test('tanda yang mengubah arti soal tetap ada', () {
    expect(polosSoal(r'bila $x > 0$ dan $|y| < 2$'), 'bila x > 0 dan |y| < 2');
    expect(polosSoal(r'$x \neq 0$, $a \leq b$, $\frac{1}{2} \times \pi$'), 'x ≠ 0, a ≤ b, 1/2 × π');
  });

  test('rumus dalam tanda kurung bergaris miring dirapikan seperti rumus bertanda dolar (A-227)', () {
    expect(polosSoal(r'Jika \(x \neq 3\), maka nilai \(\frac{1}{2}x\) adalah'), 'Jika x ≠ 3, maka nilai 1/2x adalah');
    expect(polosSoal(r'Hitung \[\lim_{x \to 0} \frac{\sin x}{x}\]'), 'Hitung lim x → 0 sin x/x');
    expect(polosSoal('Hitung\n\\[\nx \\leq 2\n\\]\nlalu'), 'Hitung x ≤ 2 lalu');
  });

  test('perintah LaTeX lain tidak tertinggal sebagai kata', () {
    expect(polosSoal(r'$\left( a_1 \right)$'), '( a1 )');
  });

  test('alamat gambar: menurut urutannya, tanpa pengulangan, dan tanpa yang bukan dari tempat sendiri', () {
    const situs = 'https://kertaskosong.id/gambar';
    expect(alamatGambar('![grafik]($situs/a.png) lalu ![120x80]( $situs/b.png ) dan ![]($situs/a.png)'), ['$situs/a.png', '$situs/b.png']);
    expect(alamatGambar('![](https://contoh.com/pelacak.gif) ![](http://kertaskosong.id/c.png) [tautan]($situs/d.png)'), isEmpty);
    expect(alamatGambar('Soal tanpa gambar'), isEmpty);
    expect(alamatGambar('![g]($situs/a.png "Grafik penjualan")'), ['$situs/a.png'], reason: 'judul di belakang alamat bukan bagian alamatnya');
  });

  test('gambar dari situs luar disebut sebelum disimpan (A-226)', () {
    const pesan = 'Ada gambar dari situs luar yang tidak akan tampil. Unggah gambarnya lewat tombol gambar.';
    const sendiri = '![g](https://kertaskosong.id/gambar/a.png)';
    for (final tampil in const ['', 'Soal tanpa gambar', sendiri, '![](https://kertas-kosong.web.app/a.png)', '![g](assets/a.png)', '[tautan](https://contoh.com/a.png)']) {
      expect(masalahGambarLuar([tampil]), isNull, reason: tampil);
    }
    for (final luar in const [
      '![g](https://i.imgur.com/a.png)',
      '![](http://kertaskosong.id/a.png)',
      '![g](https://kertaskosong.id.contoh.com/a.png)',
      '$sendiri ![g](https://contoh.com/a.png "Judul")',
    ]) {
      expect(masalahGambarLuar(['Soal', luar]), pesan, reason: luar);
    }
  });
}
