import '../konfigurasi.dart';
import '../widget/konten.dart' show KebijakanKonten;
import 'teks_markdown.dart';

// Teks soal (Markdown dan rumus LaTeX) sebagai kalimat polos satu baris untuk daftar soal, dan alamat gambar di dalamnya.

const Map<String, String> _simbol = {
  'neq': '≠',
  'ne': '≠',
  'leq': '≤',
  'le': '≤',
  'geq': '≥',
  'ge': '≥',
  'times': '×',
  'cdot': '·',
  'div': '÷',
  'pm': '±',
  'pi': 'π',
  'alpha': 'α',
  'beta': 'β',
  'theta': 'θ',
  'degree': '°',
  'circ': '°',
  'infty': '∞',
  'sqrt': '√',
  'to': '→',
  'rightarrow': '→',
  'lt': '<',
  'gt': '>',
  'sum': 'Σ',
  'int': '∫',
  'approx': '≈',
  'angle': '∠',
  'Delta': 'Δ',
};

/// Grup 1 alamatnya, tanpa judul yang boleh menyusul di belakangnya.
final RegExp _gambar = RegExp(r'!\[[^\]]*\]\(\s*([^)\s]*)[^)]*\)');

/// Baris kepala, baris pemisah, lalu isinya. Baris ber-"|" tanpa baris pemisah bukan tabel (nilai mutlak).
final RegExp _tabel = RegExp(r'^[^\n]*\|[^\n]*\n(?=[^\n]*\|)[ \t:|]*-[ \t:|-]*$(?:\n[^\n]*\|[^\n]*)*', multiLine: true);

/// Butir daftar yang tersisa sesudah [amankanMarkdown]; tanda hubung lain di awal baris sudah diberi garis miring terbalik.
final RegExp _awalButir = RegExp(r'^[ \t]*[-*][ \t]+', multiLine: true);

/// Rumus, atau tanda yang diberi garis miring terbalik supaya tampil apa adanya. Grup 1 atau 2 isi rumus yang ditulis dengan
/// `\( ... \)` atau `\[ ... \]`.
final RegExp _rumusAtauTanda = RegExp(r'\$\$[\s\S]*?\$\$|\$[^$\n]+\$|\\\(([\s\S]*?)\\\)|\\\[([\s\S]*?)\\\]|\\[^\n]');

final RegExp _pecahan = RegExp(r'\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}');

/// Nama fungsi, dengan pangkat atau basis yang menempel padanya: tetap ada sebagai kata.
final RegExp _fungsi = RegExp(r'\\(sin|cos|tan|log|ln|lim|max|min)(?![a-zA-Z])([\^_]?)');

final RegExp _perintah = RegExp(r'\\([a-zA-Z]+)');

/// Isi rumus: simbol LaTeX yang umum menjadi hurufnya, pembungkus dan perintah lain dibuang.
String _polosRumus(String rumus) => rumus
    .replaceAllMapped(_pecahan, (m) => '${m[1]}/${m[2]}')
    // "lim_{x \to 0}" dibaca "lim x → 0", "log_2 8" tetap "log2 8".
    .replaceAllMapped(_fungsi, (m) => m[2]!.isEmpty || m[1] == 'lim' ? '${m[1]} ' : '${m[1]}${m[2]}')
    .replaceAllMapped(_perintah, (m) => _simbol[m[1]] ?? '')
    .replaceAll(RegExp(r'[_$\\{}]'), '');

/// Kalimat polos dari isi soal: gambar menjadi "[gambar]", tabel menjadi "[tabel]", tanda tebal, miring, dan daftar dibuang, rumus
/// menjadi hurufnya. Tanda lain (`2*3`, `> 5`, `(1)____`, `US$ 5`) tetap ada, sama seperti di layar soal ([amankanMarkdown]).
String polosSoal(String teks) => amankanMarkdown(teks.replaceAll(_gambar, '[gambar]').replaceAll(_tabel, '[tabel]'), soal: true)
    .replaceAll(_awalButir, '')
    .splitMapJoin(
      _rumusAtauTanda,
      onMatch: (m) => switch (m[1] ?? m[2]) {
        final isi? => _polosRumus(isi),
        _ when m[0]!.startsWith(r'\') => m[0]!.substring(1),
        _ => _polosRumus(m[0]!),
      },
      onNonMatch: (t) => t.replaceAll('*', ''),
    )
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Alamat gambar di [teks] yang boleh dimuat ([KebijakanKonten.gambarTepercaya]), menurut urutannya dan tanpa pengulangan.
List<String> alamatGambar(String teks) => [
  ...{
    for (final m in _gambar.allMatches(teks))
      if (KebijakanKonten.gambarTepercaya(m[1]!)) m[1]!,
  },
];

/// Pesan bila ada gambar di [teks] yang tidak akan tampil karena disimpan di situs luar ([KebijakanKonten]); null bila tidak ada.
/// Diperiksa halaman editor sebelum menyimpan: penulisnya sendiri mungkin mengira gambarnya cuma belum termuat.
String? masalahGambarLuar(Iterable<String> teks) {
  bool tampil(String alamat) =>
      KebijakanKonten.asetSendiri(alamat) != null ||
      KebijakanKonten.gambarTepercaya(alamat) ||
      // Unggahan di emulator Storage beralamat http://127.0.0.1, yang memang tidak bisa tampil.
      (Konfigurasi.pakaiEmulator && alamat.startsWith('http://${Konfigurasi.hostEmulator}:'));
  final semuaTampil = teks.every((t) => _gambar.allMatches(t).every((m) => tampil(m[1]!)));
  return semuaTampil ? null : 'Ada gambar dari situs luar yang tidak akan tampil. Unggah gambarnya lewat tombol gambar.';
}
