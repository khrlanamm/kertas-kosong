import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/teks_rumus.dart';
import 'package:val_latex_flutter/val_latex_flutter.dart' show LayoutOptions, ParseResult, layoutFormula, parseLatex, toSpeech;

ParseResult _urai(String tex) => parseLatex(tex, options: opsiUrai);

double _lebar(String tex) => layoutFormula(_urai(tex), options: const LayoutOptions(displayMode: true)).width;

/// Rumus yang ditulis penulis, bentuk amannya, dan berapa tanda persen yang harus terbaca.
const _aman = <(String, String, int)>[
  (r'25%', r'25\%', 1),
  (r'5%', r'5\%', 1),
  (r'%', r'\%', 1),
  (r'12% + 3', r'12\% + 3', 1),
  (r'x = 10% \times y', r'x = 10\% \times y', 1),
  (r'\frac{5%}{2}', r'\frac{5\%}{2}', 1),
  (r'\frac{5%}{20%}', r'\frac{5\%}{20\%}', 2),
  (r'(1 + 5%)^2', r'(1 + 5\%)^2', 1),
  (r'100% - 25% = 75%', r'100\% - 25\% = 75\%', 3),
  (r'25\%', r'25\%', 1),
  (r'25\% + 5%', r'25\% + 5\%', 2),
  (r'25 \% \times 80.000', r'25 \% \times 80.000', 1),
  (r'a \\% b', r'a \\\% b', 1),
  (r'\text{naik 5% per tahun}', r'\text{naik 5\% per tahun}', 0),
  (r'\boldsymbol{5%}', r'\boldsymbol{5\%}', 1),
  ('10% \\\\\n20%', '10\\% \\\\\n20\\%', 2),
  (r'\begin{pmatrix} 5% & 6 \\ 7 & 8% \end{pmatrix}', r'\begin{pmatrix} 5\% & 6 \\ 7 & 8\% \end{pmatrix}', 2),
  (r'5 # 3', r'5 \# 3', 0),
  (r'a \# b = 2a + b', r'a \# b = 2a + b', 0),
  (r'\textcolor{#c00000}{5%}', r'\textcolor{#c00000}{5\%}', 1),
  (r'\color{#c00000} x', r'\color{#c00000} x', 0),
  (r'\newcommand{\f}[1]{#1^2} \f{3}', r'\newcommand{\f}[1]{#1^2} \f{3}', 0),
  (r'\def\f#1{#1^2} \f{3}', r'\def\f#1{#1^2} \f{3}', 0),
  (r'\renewcommand{\f}[1]{#1} 1', r'\renewcommand{\f}[1]{#1} 1', 0),
  (r'\frac{1}{4}', r'\frac{1}{4}', 0),
  (r'a &= b \\ c &= d', r'a &= b \\ c &= d', 0),
  ('', '', 0),
  (r'5%\', r'5\%\', 1),
  ('\\', '\\', 0),
];

const _ucapan = <(String, String)>[
  (r'\frac{1}{4}', '1 per 4'),
  (r'h = 3t + 2', 'h sama dengan 3 t plus 2'),
  (r'2\frac{1}{2}', '2 1 per 2'),
  (r'\frac{x+1}{x-2}', 'pecahan dengan pembilang x plus 1 dan penyebut x minus 2 akhir pecahan'),
  (r'\sqrt{3}', 'akar 3'),
  (r'\sqrt{x^2+1}', 'akar x kuadrat plus 1 akhir akar'),
  (r'\sqrt[3]{8}', 'akar pangkat tiga 8'),
  (r'\sqrt[4]{16}', 'akar pangkat 4 dari 1 6'),
  (r'x^2 - 4x + 5', 'x kuadrat minus 4 x plus 5'),
  (r'2^{n+1}', '2 pangkat n plus 1 akhir pangkat'),
  (r'90^\circ', '9 0 derajat'),
  (r'25%', '2 5 persen'),
  (r'x \geq 5', 'x lebih dari atau sama dengan 5'),
  (r'a \neq b', 'a tidak sama dengan b'),
  (r'A \cap B', 'A irisan B'),
  (r'\{1, 2, 3\}', 'kurung kurawal buka 1 koma 2 koma 3 kurung kurawal tutup'),
  (r'\sum_{i=1}^{n} i', 'jumlah dari i sama dengan 1 sampai n dari i'),
  (r'\lim_{x \to 0} f(x)', 'limit untuk x menuju 0 dari f kurung buka x kurung tutup'),
  (r'\begin{pmatrix} 1 & 2 \\ 3 & 4 \end{pmatrix}', '2 kali 2 matriks baris 1 1 2 baris 2 3 4 akhir matriks'),
  (r'\text{luas} = p \times l', 'luas sama dengan p kali l'),
  (r'x_1 + x_2', 'x indeks 1 plus x indeks 2'),
  (r'|x - 3|', 'garis tegak x minus 3 garis tegak'),
  (r'5!', '5 faktorial'),
  (r'\pi r^2', 'pi r kuadrat'),
];

void main() {
  test('persen dan pagar di dalam rumus selalu berarti tandanya sendiri (A-226)', () {
    for (final (masuk, keluar, persen) in _aman) {
      final hasil = amankanRumus(masuk);
      expect(hasil, keluar, reason: masuk);
      expect(amankanRumus(hasil), hasil, reason: '$masuk, dijalankan dua kali');
      final rumus = _urai(hasil);
      expect(rumus.hasErrors, isFalse, reason: '$masuk: ${rumus.diagnostics.map((d) => d.code)}');
      expect('percent'.allMatches(toSpeech(rumus)), hasLength(persen), reason: '$masuk terbaca ${toSpeech(rumus)}');
    }
  });

  test('rumus dengan persen telanjang selebar rumus yang ditulis dengan garis miring terbalik (A-226)', () {
    for (final (telanjang, benar) in [(r'25%', r'25\%'), (r'\frac{5%}{2}', r'\frac{5\%}{2}'), (r'x = 10% \times y', r'x = 10\% \times y')]) {
      expect(_lebar(amankanRumus(telanjang)), closeTo(_lebar(benar), 1e-9), reason: telanjang);
    }
  });

  test('rumus dibacakan dalam bahasa Indonesia (A-226)', () {
    for (final (tex, harap) in _ucapan) {
      expect(ucapanRumus(_urai(amankanRumus(tex))), harap, reason: tex);
    }
  });
}
