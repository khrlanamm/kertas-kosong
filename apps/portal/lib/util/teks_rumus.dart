import 'package:val_latex_flutter/val_latex_flutter.dart' show ParseOptions, ParseResult, Strict, toSpeech;

// Rumus LaTeX yang ditulis panitia dan relawan: persen dan pagar tampil apa adanya, dan bacaannya untuk pembaca layar.

/// Cara mengurai rumus, sama dengan yang dipakai paket Markdown saat menggambarnya: perintah yang belum selesai bukan galat.
const ParseOptions opsiUrai = ParseOptions(strict: Strict.ignore, streaming: true);

/// Rumus yang siap diserahkan ke paket rumus: "%" dan "#" tampil sebagai tandanya sendiri.
///
/// Di LaTeX "%" memulai komentar: semua sesudahnya sampai akhir baris dibuang tanpa galat, termasuk "}" penutup pecahan,
/// dan "#" hanya berlaku di dalam definisi makro. Penulis soal dan kabar selalu memaksudkan tandanya, jadi keduanya diberi
/// garis miring terbalik. Tanda yang sudah diberi garis miring terbalik tidak berubah, jadi aman dijalankan dua kali.
String amankanRumus(String tex) {
  if (!tex.contains('%') && !tex.contains('#')) return tex;
  // "#" tetap berarti pagar LaTeX di definisi makro dan warna, misalnya \textcolor{#c00000}{x}.
  final pagar = !_pakaiPagar.hasMatch(tex);
  final hasil = StringBuffer();
  for (var i = 0; i < tex.length; i++) {
    final c = tex[i];
    if (c == r'\' && i + 1 < tex.length) {
      // Pasangan "\%", "\#", dan "\\" disalin utuh, supaya "\\%" (ganti baris lalu persen) tetap ditangani.
      hasil
        ..write(c)
        ..write(tex[++i]);
    } else if (c == '%' || (c == '#' && pagar)) {
      hasil
        ..write(r'\')
        ..write(c);
    } else {
      hasil.write(c);
    }
  }
  return hasil.toString();
}

final _pakaiPagar = RegExp(r'\\(?:[a-zA-Z]*color[a-zA-Z]*|[egx]?def|(?:re|provide)?(?:new)?command)');

/// Bacaan rumus untuk pembaca layar, dalam bahasa Indonesia ("1 per 4", "h sama dengan 3 t plus 2").
///
/// Paket rumus hanya punya delapan bahasa, tanpa bahasa Indonesia. Strukturnya (mana pembilang, mana penyebut) dipakai apa
/// adanya; hanya kata Inggrisnya yang diganti. Kata yang tidak ada di daftar dibiarkan.
String ucapanRumus(ParseResult rumus) => toSpeech(rumus).replaceAllMapped(_kataInggris, (m) => _kata[m[0]]!).replaceAll(RegExp(r' {2,}'), ' ').trim();

final _kataInggris = RegExp(r'\b(?:' + ((_kata.keys.toList()..sort((a, b) => b.length.compareTo(a.length))).join('|')) + r')\b');

const _kata = <String, String>{
  'equals': 'sama dengan',
  'is not equal to': 'tidak sama dengan',
  'is less than or equal to': 'kurang dari atau sama dengan',
  'is greater than or equal to': 'lebih dari atau sama dengan',
  'is less than': 'kurang dari',
  'is greater than': 'lebih dari',
  'is approximately equal to': 'kira-kira sama dengan',
  'is equivalent to': 'ekuivalen dengan',
  'is similar to': 'sebangun dengan',
  'is congruent to': 'kongruen dengan',
  'is proportional to': 'sebanding dengan',
  'is an element of': 'anggota',
  'is not an element of': 'bukan anggota',
  'is a subset of or equal to': 'himpunan bagian atau sama dengan',
  'is a subset of': 'himpunan bagian dari',
  'is a superset of': 'memuat',
  'is parallel to': 'sejajar dengan',
  'is perpendicular to': 'tegak lurus dengan',
  'plus or minus': 'plus minus',
  'minus or plus': 'minus plus',
  'times': 'kali',
  'divided by': 'dibagi',
  'divides': 'dengan syarat',
  'over': 'per',
  'the fraction with numerator': 'pecahan dengan pembilang',
  'and denominator': 'dan penyebut',
  'end fraction': 'akhir pecahan',
  'the square root of': 'akar',
  'the cube root of': 'akar pangkat tiga',
  'the root of index': 'akar pangkat',
  'end root': 'akhir akar',
  'squared': 'kuadrat',
  'cubed': 'pangkat tiga',
  'to the power of composed with': 'derajat',
  'to the power of prime': 'aksen',
  'to the power of': 'pangkat',
  'end exponent': 'akhir pangkat',
  'composed with': 'komposisi',
  'sub': 'indeks',
  'the sum': 'jumlah',
  'the product': 'hasil kali',
  'the integral': 'integral',
  'the limit as': 'limit untuk',
  'goes to': 'menuju',
  'maps to': 'dipetakan ke',
  'from': 'dari',
  'to': 'sampai',
  'of': 'dari',
  'choose': 'pilih',
  'union': 'gabungan',
  'intersection': 'irisan',
  'set minus': 'selisih',
  'the empty set': 'himpunan kosong',
  'the real numbers': 'bilangan real',
  'the natural numbers': 'bilangan asli',
  'the integers': 'bilangan bulat',
  'the rational numbers': 'bilangan rasional',
  'the complex numbers': 'bilangan kompleks',
  'implies': 'maka',
  'if and only if': 'jika dan hanya jika',
  'for all': 'untuk semua',
  'there exists': 'ada',
  'and': 'dan',
  'or': 'atau',
  'not': 'bukan',
  'infinity': 'tak hingga',
  'factorial': 'faktorial',
  'prime': 'aksen',
  'degrees': 'derajat',
  'percent sign': 'persen',
  'comma': 'koma',
  'full stop': 'titik',
  'semicolon': 'titik koma',
  'colon': 'titik dua',
  'dot dot dot': 'dan seterusnya',
  'open paren': 'kurung buka',
  'close paren': 'kurung tutup',
  'left parenthesis': 'kurung buka',
  'right parenthesis': 'kurung tutup',
  'left square bracket': 'kurung siku buka',
  'right square bracket': 'kurung siku tutup',
  'left curly bracket': 'kurung kurawal buka',
  'right curly bracket': 'kurung kurawal tutup',
  'vertical line': 'garis tegak',
  'number sign': 'pagar',
  'dollar sign': 'dolar',
  'angle': 'sudut',
  'commercial at': 'at',
  'circled plus': 'plus dalam lingkaran',
  'circled times': 'kali dalam lingkaran',
  'circled dot operator': 'titik dalam lingkaran',
  'matrix': 'matriks',
  'end matrix': 'akhir matriks',
  'row': 'baris',
  'by': 'kali',
  'vector': 'vektor',
  'hat': 'topi',
  'cases': 'kasus',
  'dot': 'titik',
};
