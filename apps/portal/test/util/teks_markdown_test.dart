import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/teks_markdown.dart';

import 'bantu_tampil_markdown.dart';

// Masukan penulis dan yang dilihat pembaca. Yang dibandingkan hasil pengurai paketnya sendiri (bantu_tampil_markdown.dart), jadi
// berkas ini juga menjaga kenaikan versi gpt_markdown.

/// Harus tampil persis seperti diketik (mode soal).
const _apaAdanya = <String>[
  '2*3*4 = 24',
  '2*3 + 4*5',
  '2*x + 3*y = 6',
  '2*3*(4 + 5)',
  'a*b = 2a + b, nilai 3*4',
  '(a*b)*(c*d)',
  '5*x + 3*y = 10',
  'panjang*lebar*tinggi',
  'V = panjang*lebar*tinggi, L = 2*(p*l + p*t)',
  '2**3 + 3**2',
  'sisi**2 + alas**2',
  'x**y**z',
  '2 * 3 * 4',
  '*belum termasuk 5*6',
  '*catatan: a*b',
  '*) catatan',
  '*) harga belum pajak, berat*) kotor',
  '(*) wajib, (*) pilihan',
  'tanda "*" wajib, tanda "*" pilihan',
  '5!*3!*2',
  '5!*3*2',
  'n!*(n-1)!*2',
  "x'*y*z",
  '5*(-3)*2',
  '5*-3*2',
  '10%*200 + 5%*300',
  '√2*√3*√5',
  '5²*3²*2',
  'Harga* dan berat*',
  '(1)____, (2)____, dan (3)____',
  '____',
  '_ _ _ _',
  '(1)__, (2)__',
  '_____ adalah ibu kota',
  'Isi ___ dan ___',
  'nama_file_baru',
  'kata _miring_ di soal',
  '> 5',
  '>',
  '>= 3',
  '> > 5',
  '<',
  '< 5',
  '=',
  '==',
  '+',
  '-',
  '--',
  '*',
  '**',
  '#',
  '# 5',
  '## Judul',
  '- 5',
  '+ 5',
  '* 5',
  '5.',
  '5)',
  '1) satu',
  '1) satu\n2) dua',
  '2. dua',
  'Data\n---',
  'Data\n===',
  'x\n=\n5',
  'x\n-\n5',
  '---',
  '***',
  '- - -',
  '* * *',
  '( ) Benar',
  '(x) dan',
  '[ ] pilih',
  '[x] pilih',
  '[1] Kalimat',
  '[1] Satu. [2] Dua. [13] Tiga.',
  '[1][2] rujukan',
  '[Sumber]: https://a.b/c',
  '[^1] catatan',
  '[^1]: catatan',
  'f[x](y)',
  '[2](3)',
  r'US$ 5 juta dan US$ 10 juta',
  r'US$5 dan US$10',
  r'$ 5 juta dan $ 10 juta',
  r'harga $5 atau US$ 10',
  r'S$ 3 lalu A$ 4 lalu US$ 5',
  r'harga $5',
  'Syafi`i dan Rifa`i',
  '`kode`',
  'a ~~ b ~~ c',
  '~~~\nteks\n~~~',
  '```\nteks\n```',
  'a <!-- b --> c',
  '~5 dan ~6',
  'Diketahui:\n> 5\n< 3',
  'A\\',
  'baris\\\nbaru',
  r'A\B',
  r'C:\data\baru',
  '- > 5',
  '1. - 5',
  'x > 5 dan y < 3',
  '-5',
  '−5',
  'https://a.b/c_d_e*f',
  'https://a.b/c_d_e',
  'a|b dan c|d',
  '3 x 4 = 12',
  '10.000',
  '17 Agustus 1945.',
  '1945. Kemudian',
  'Rp5.000*3 = Rp15.000*1',
];

/// Format yang harus tetap berlaku (mode soal), masukan -> tampilan bertanda.
const _format = <String, String>{
  '*miring*': '<i>miring</i>',
  '**tebal**': '<b>tebal</b>',
  '***keduanya***': '<i><b>keduanya</b></i>',
  '**Luas = 2*3*4** cm': '<b>Luas = 2*3*4</b> cm',
  '*2*3*': '<i>2*3</i>',
  '*2*3 = 6*': '<i>2*3 = 6</i>',
  '*Homo sapiens* dan *Homo erectus*': '<i>Homo sapiens</i> dan <i>Homo erectus</i>',
  '*meng*ajar': '<i>meng</i>ajar',
  'meng*ajar*': 'meng<i>ajar</i>',
  '**k**apital': '<b>k</b>apital',
  '**5**kg': '<b>5</b>kg',
  'di**tulis**kan': 'di<b>tulis</b>kan',
  '*social media*nya': '<i>social media</i>nya',
  '(*kata*)': '(<i>kata</i>)',
  '"*kata*"': '"<i>kata</i>"',
  '*"kata"*': '<i>"kata"</i>',
  '*kata*, **kata**.': '<i>kata</i>, <b>kata</b>.',
  '**Catatan:**teks': '<b>Catatan:</b>teks',
  '**Catatan**(lihat *b*)': '<b>Catatan</b>(lihat <i>b</i>)',
  '**a *b***': '<b>a <i>b</i></b>',
  '**baris satu\nbaris dua**': '<b>baris satu\nbaris dua</b>',
  '**1.** satu': '<b>1.</b> satu',
  '**(1)** satu, **(2)** dua': '<b>(1)</b> satu, <b>(2)</b> dua',
  '*x* + *y* = 10': '<i>x</i> + <i>y</i> = 10',
  // Satu huruf variabel yang menempel pada angka atau kurung.
  '2*x* + 3*y* = 6': '2<i>x</i> + 3<i>y</i> = 6',
  '*y* = 2*x* + 3': '<i>y</i> = 2<i>x</i> + 3',
  '*f*(*x*) = 2*x* + 1.': '<i>f</i>(<i>x</i>) = 2<i>x</i> + 1.',
  '*P*(*A*) = 0,5': '<i>P</i>(<i>A</i>) = 0,5',
  'titik *A*(*x*, *y*)': 'titik <i>A</i>(<i>x</i>, <i>y</i>)',
  '*n*(*n* + 1)/2': '<i>n</i>(<i>n</i> + 1)/2',
  '*x*, *y*, dan 2*3': '<i>x</i>, <i>y</i>, dan 2*3',
  '- a\n- b': '<butir>a\n<butir>b',
  '- *a*: 2*3*4\n- **b**': '<butir><i>a</i>: 2*3*4\n<butir><b>b</b>',
  '1. a\n2. b': '<angka 1>a\n<angka 2>b',
  '1. a\n\n2. b': '<angka 1>a\n<angka 2>b',
  '* a\n* b': '<butir>a\n<butir>b',
  'Perhatikan:\n- a\n- b': 'Perhatikan:\n\n<butir>a\n<butir>b',
  '- - 5\n- + 7': '<butir>- 5\n<butir>+ 7',
  '1. > 5\n2. # 7': '<angka 1>> 5\n<angka 2># 7',
  '| a | b |\n|---|---|\n| 1 | 2 |': '<tabel>a | b\n1 | 2</tabel>',
  'Perhatikan tabel.\n| a | b |\n|---|---|\n| 1 | 2 |': 'Perhatikan tabel.\n\n<tabel>a | b\n1 | 2</tabel>',
  'Perhatikan tabel.\n\n| a | b |\n|---|---|\n| 1 | 2 |\nSesudah.': 'Perhatikan tabel.\n\n<tabel>a | b\n1 | 2</tabel>\n\nSesudah.',
  '| *a* | 2*3 |\n|---|---|\n| 4*5*6 | - 5 |\n| > 5 | __ |': '<tabel><i>a</i> | 2*3\n4*5*6 | - 5\n> 5 | __</tabel>',
  'a | b\n---|---\n1 | 2': '<tabel>a | b\n1 | 2</tabel>',
  r'$x$ | $y$'
          '\n---|---\n1 | 2':
      '<tabel><rumus>x</rumus> | <rumus>y</rumus>\n1 | 2</tabel>',
  r'| $|x|$ | b |'
          '\n|---|---|\n| 1 | 2 |':
      '<tabel><rumus>|x|</rumus> | b\n1 | 2</tabel>',
  r'$x$': '<rumus>x</rumus>',
  r'$x_1*x_2$ dan $\frac{a}{b}$': r'<rumus>x_1*x_2</rumus> dan <rumus>\frac{a}{b}</rumus>',
  r'$a$*$b$*$c$': '<rumus>a</rumus>*<rumus>b</rumus>*<rumus>c</rumus>',
  r'*$x$* dan **$y$**': '<i><rumus>x</rumus></i> dan <b><rumus>y</rumus></b>',
  r'$$x^2$$': '<rumusblok>x^2</rumusblok>',
  '\$\$\nx_1\n> 3\n- 5\n\$\$': '<rumusblok>x_1\n> 3\n- 5</rumusblok>',
  r'Harga US$ 5 dan $x$': r'Harga US$ 5 dan <rumus>x</rumus>',
  r'$5$ dan $10$': '<rumus>5</rumus> dan <rumus>10</rumus>',
  r'$ x $ dan $ y $': '<rumus>x</rumus> dan <rumus>y</rumus>',
  r'$2 + 3$ adalah $5$': '<rumus>2 + 3</rumus> adalah <rumus>5</rumus>',
  r'\(x*y\) dan a*b*c': '<rumus>x*y</rumus> dan a*b*c',
  '![grafik](https://a.b/c_d*e*f.png)': '<gambar grafik https://a.b/c_d*e*f.png>',
  '[1](https://a.b/c_d)': '<tautan https://a.b/c_d>1</tautan>',
  '[Kompas](https://a.b/c_d) 2*3*4': '<tautan https://a.b/c_d>Kompas</tautan> 2*3*4',
  r'2\*3\*4 dan \> 5 dan \_ dan \$5': r'2*3*4 dan > 5 dan _ dan $5',
  r'\- 5': '- 5',
};

/// Teks bukan soal (kabar, materi, panduan): Markdown lengkap tetap berlaku.
const _bukanSoal = <String, String>{
  '# Judul\n\n> kutipan\n\n---\n\n_miring_ `kode` ~~coret~~':
      '<judul1>Judul</judul>\n\n<kutip>kutipan</kutip>\n\n<garis>\n\n<i>miring</i> <kode>kode</kode> <s>coret</s>',
  '- satu': '<butir>satu',
  '1) satu': '<angka 1>satu',
  '2*3*4': '2*3*4',
  'Nilai 2*x* + 3*y* = 6 dan *f*(*x*)': 'Nilai 2<i>x</i> + 3<i>y</i> = 6 dan <i>f</i>(<i>x</i>)',
  '# Luas 2*3*4\nteks *miring*': '<judul1>Luas 2*3*4</judul>\n\nteks <i>miring</i>',
  'Nama: ____ Kelas: ____': 'Nama: ____ Kelas: ____',
  'Nama\n\n____': 'Nama\n\n<garis>',
  '[1] Kalimat': '[1] Kalimat',
  '[klik][1] lalu\n\n[1]: https://a.b/c': '<tautan https://a.b/c>klik</tautan> lalu',
  '[klik][1] lalu [2]\n\n[1]: https://a.b/c': '<tautan https://a.b/c>klik</tautan> lalu [2]',
  'Jadwal:\n| a | b |\n|---|---|\n| 1 | 2 |': 'Jadwal:\n\n<tabel>a | b\n1 | 2</tabel>',
  '```\n2*3*4\n| a |\n|---|\n```': '<blokkode>2*3*4\n| a |\n|---|</blokkode>',
  '`2*3*4` dan 2*3*4': '<kode>2*3*4</kode> dan 2*3*4',
  r'Bimbel \*Ayo\* [x\] \_y\_': 'Bimbel *Ayo* [x] _y_',
  '- **Senin**: 2*3\n- [Peta](https://a.b/c_d)': '<butir><b>Senin</b>: 2*3\n<butir><tautan https://a.b/c_d>Peta</tautan>',
};

String _satuBaris(String s) => s.replaceAll('\n', '⏎');

/// Kasus yang tampilannya tidak sesuai. Teks yang diamankan dua kali harus tetap tampil sama.
List<String> _beda(Map<String, String> kasus, {required bool soal, String Function(String tampilan)? rapikan}) {
  final hasil = <String>[];
  kasus.forEach((masuk, harap) {
    final aman = amankanMarkdown(masuk, soal: soal);
    for (final (nama, teks) in [('sekali', aman), ('dua kali', amankanMarkdown(aman, soal: soal))]) {
      final mentah = tampil(teks);
      final dapat = rapikan == null ? mentah : rapikan(mentah);
      if (dapat != harap) hasil.add('${_satuBaris(masuk)} ($nama) tampil ${_satuBaris(dapat)}, harusnya ${_satuBaris(harap)}');
    }
  });
  return hasil;
}

void main() {
  test('tanda yang bukan format soal tampil persis seperti diketik (A-226)', () {
    expect(
      _beda(
        {for (final k in _apaAdanya) k: k},
        soal: true,
        // Alamat polos menjadi tautan yang tulisannya sama; pindah baris dan paragraf baru sama-sama satu baris baru di sini.
        rapikan: (t) => t.replaceAll(RegExp('<tautan otomatis [^>]*>|</tautan>'), '').replaceAll(RegExp(r'\n+'), '\n'),
      ),
      isEmpty,
    );
  });

  test('format di dialog Format teks soal tetap berlaku di soal (A-226)', () {
    expect(_beda(_format, soal: true), isEmpty);
  });

  test('di luar soal Markdown tetap lengkap; tanda kali, tempat isian, dan nomor kalimat tampil apa adanya (A-226)', () {
    expect(_beda(_bukanSoal, soal: false), isEmpty);
  });

  test('teks tanpa tanda istimewa dikembalikan apa adanya, dan baris Windows disamakan', () {
    expect(amankanMarkdown('', soal: true), '');
    expect(amankanMarkdown('Berapa luasnya?', soal: true), 'Berapa luasnya?');
    expect(amankanMarkdown('satu\r\ndua', soal: true), 'satu\ndua');
  });
}
