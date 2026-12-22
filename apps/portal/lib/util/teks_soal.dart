// Teks soal (Markdown dan rumus LaTeX) sebagai kalimat polos satu baris untuk daftar soal.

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
};

final RegExp _gambar = RegExp(r'!\[[^\]]*\]\([^)]*\)');
final RegExp _awalBaris = RegExp(r'^\s*(?:>+|#{1,6}|[-*+])\s+', multiLine: true);
final RegExp _garisTabel = RegExp(r'^\s*\|?[\s:|-]*-{3,}[\s:|-]*$', multiLine: true);
final RegExp _pecahan = RegExp(r'\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}');
final RegExp _perintah = RegExp(r'\\([a-zA-Z]+)');

/// Kalimat polos: gambar menjadi "[gambar]", tanda Markdown dan pembungkus rumus dibuang, simbol LaTeX yang umum menjadi
/// hurufnya. Tanda yang mengubah arti soal (`<`, `>`, `|x|`) dipertahankan.
String polosSoal(String teks) => teks
    .replaceAll(_gambar, '[gambar]')
    .replaceAll(_garisTabel, ' ')
    .replaceAll(_awalBaris, '')
    .replaceAllMapped(_pecahan, (m) => '${m[1]}/${m[2]}')
    .replaceAllMapped(_perintah, (m) => _simbol[m[1]] ?? '')
    .replaceAll(RegExp(r'[#*_`$\\{}]'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
