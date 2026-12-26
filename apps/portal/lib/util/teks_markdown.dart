import 'package:gpt_markdown/plusparse/scanner.dart';

/// Menyiapkan teks penulis supaya yang bukan format tampil apa adanya di `Konten`.
///
/// Paket Markdown membaca `2*3*4` sebagai huruf miring, `> 5` sebagai kutipan, dan `- 5` sebagai butir daftar. Fungsi ini menaruh
/// garis miring terbalik di depan tanda yang bukan format; paket lalu menampilkannya sebagai teks biasa.
///
/// Berlaku untuk semua teks:
/// - bintang di antara dua nilai adalah tanda kali (`2*3*4`, `panjang*lebar*tinggi`, `2**3`), bukan huruf miring atau tebal;
/// - tiga garis bawah atau lebih di tengah kalimat adalah tempat isian (`(1)____`);
/// - `[12]` adalah nomor kalimat, dan `US$ 5 juta dan US$ 10 juta` adalah harga;
/// - tabel yang menempel di bawah kalimat diberi baris kosong, supaya terbaca sebagai tabel.
///
/// Dengan [soal], hanya format di dialog Format teks soal yang berlaku: tebal, miring, daftar "- " dan "1. ", tabel, gambar, dan
/// rumus. Tanda lain (`>`, `#`, `+ `, `1) `, `_`, garis pemisah, kotak centang) tampil sebagai teks. Daftar perlu paling sedikit dua
/// butir, karena satu baris "- 5" di pilihan jawaban adalah minus lima.
///
/// Rumus, gambar, alamat tautan, kode, dan tanda yang sudah diberi garis miring terbalik tidak disentuh.
String amankanMarkdown(String teks, {bool soal = false}) {
  final s = teks.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  return _Pengaman(s, soal).jalankan();
}

const int _teks = 0, _rumus = 1, _tetap = 2;

final _nilaiKiri = RegExp(r'[\p{L}\p{N})\]}%°∞]', unicode: true);
final _nilaiKanan = RegExp(r'[\p{L}\p{N}(\[{√∛∞]', unicode: true);
final _huruf = RegExp(r'\p{L}', unicode: true);
final _hurufAngka = RegExp(r'[\p{L}\p{N}]', unicode: true);
final _url = RegExp(r'(?:https?://|www\.)[^\s<>"*]+', caseSensitive: false);
final _gambar = RegExp(r'!\[[^\]\n]*\]\([^)\n]*\)');
final _tujuanTautan = RegExp(r'\]\((?:https?:|mailto:|www\.|assets/|/|#)[^)\n]*\)', caseSensitive: false);
final _alamatNomor = RegExp(r'^[ \t]*\[(\d+)\]:', multiLine: true);
final _hargaSesudah = RegExp('\\\$[ \u00a0]?\\d');
final _kodeUang = RegExp(r'(?:^|[^A-Za-z])(?:US|AU|CA|SG|HK|NZ|S|A)$');
final _pemisahTabel = RegExp(r'^[ \t]*\|?[ \t]*:?-+:?[ \t]*(?:\|[ \t]*:?-+:?[ \t]*)*\|?[ \t]*$');

/// Tanda baca yang mengapit satu bintang: "(*) wajib diisi".
const _apit = {'()', '[]', '{}', '""', "''", '“”', '‘’'};

final _hanyaTanda = RegExp(r'()([-*_=+])(?:[ \t]*\2)*[ \t]*$', multiLine: true);
final _butir = RegExp(r'[-*][ \t]+(?=\S)');
final _nomor = RegExp(r'\d{1,9}\.[ \t]+(?=\S)');
final _blok = RegExp(r'>|(?:#{1,6}|[-*+]|\d{1,9}[.)])\s');

/// Tanda di awal baris yang bukan format soal. Garis miring terbalik ditaruh sesudah grup 1.
final _tandaBaris = <RegExp>[
  _hanyaTanda, // -, ---, ===, * * *, ____
  RegExp(r'()>'),
  RegExp(r'()#{1,6}(?=\s|$)'),
  RegExp(r'()[-*+](?=\s|$)'),
  RegExp(r'(\d{1,9})[.)](?=\s|$)'),
  RegExp(r'(\[[ xX])\](?=\s|$)'),
  RegExp(r'(\([ xX])\)(?=\s|$)'),
];

class _Pengaman {
  _Pengaman(this.s, this.soal) : jenis = List.filled(s.length, _teks);

  final String s;
  final bool soal;

  /// Jenis tiap karakter: teks biasa, isi rumus, atau bagian yang tidak boleh disentuh.
  final List<int> jenis;

  /// Awal baris yang berada di dalam rumus atau blok kode beberapa baris.
  final terkunci = <int>{};

  /// Teks yang disisipkan tepat sebelum posisi ini.
  final sisip = <int, String>{};

  /// Nomor yang punya alamat di bawah teks ("[1]: https://..."), jadi "[teks][1]" memang tautan. Tidak dipakai di soal.
  late final Set<String?> _beralamat = soal ? const {} : {for (final m in _alamatNomor.allMatches(s)) m[1]};

  String jalankan() {
    _tandaiSebaris();
    _periksaBaris();
    if (sisip.isEmpty) return s;
    final out = StringBuffer();
    var dari = 0;
    for (final i in sisip.keys.toList()..sort()) {
      out
        ..write(s.substring(dari, i))
        ..write(sisip[i]);
      dari = i;
    }
    return (out..write(s.substring(dari))).toString();
  }

  void _lolos(int i) {
    final ada = sisip[i] ?? '';
    if (!ada.endsWith(r'\')) sisip[i] = '$ada\\';
  }

  void _lolosDeret(int dari, int sampai) {
    for (var i = dari; i < sampai; i++) {
      _lolos(i);
    }
  }

  void _tandai(int dari, int sampai, int j) {
    jenis.fillRange(dari, sampai, j);
    for (var i = s.indexOf('\n', dari); i != -1 && i + 1 < sampai; i = s.indexOf('\n', i + 1)) {
      terkunci.add(i + 1);
    }
  }

  int _akhirBaris(int i) {
    final e = s.indexOf('\n', i);
    return e == -1 ? s.length : e;
  }

  // ---- 1. rumus, kode, gambar, alamat: urutan yang sama dengan paket ----

  void _tandaiSebaris() {
    final n = s.length;
    final dolar = DollarMathCloser(s);
    FenceOpen? pagar;
    var i = 0;
    while (i < n) {
      if (!soal && (i == 0 || s[i - 1] == '\n')) {
        final akhir = _akhirBaris(i);
        final baris = unquoted(s.substring(i, akhir));
        final buka = pagar;
        final mulai = buka == null ? fenceOpen(baris) : null;
        if (buka != null || mulai != null) {
          pagar = buka == null ? mulai : (isFenceClose(baris, buka) ? null : buka);
          _tandai(i, akhir, _tetap);
          terkunci.add(i);
          i = akhir + 1;
          continue;
        }
      }
      switch (s[i]) {
        case r'\':
          i = _garisMiring(i);
        case r'$':
          i = _dolar(i, dolar);
        case '`' when soal:
          _lolos(i++);
        case '`':
          final kode = codeSpanAt(s, i, end: paragraphEnd(s, i));
          final akhir = kode == null ? i + backtickRunAt(s, i) : kode.close + kode.run;
          _tandai(i, akhir, _tetap);
          i = akhir;
        case '!':
          final g = _gambar.matchAsPrefix(s, i);
          if (g != null) _tandai(i, g.end, _tetap);
          i = g?.end ?? i + 1;
        case ']':
          i = _tutupKurung(i);
        case 'h' || 'H' || 'w' || 'W' when i == 0 || !_hurufAngka.hasMatch(s[i - 1]):
          final u = _url.matchAsPrefix(s, i);
          if (u != null) _tandai(i, u.end, _tetap);
          i = u?.end ?? i + 1;
        default:
          i++;
      }
    }
  }

  int _garisMiring(int i) {
    if (i + 1 >= s.length || s[i + 1] == '\n') {
      // Di ujung baris, garis miring terbalik berarti pindah baris dan hilang dari tampilan.
      if (soal) _lolos(i);
      return i + 1;
    }
    final c = s[i + 1];
    final tutup = c == '('
        ? s.indexOf(r'\)', i + 2)
        : c == '['
        ? s.indexOf(r'\]', i + 2)
        : -1;
    if (tutup != -1 && (c == '[' || tutup < paragraphEnd(s, i))) {
      _tandai(i, tutup + 2, _rumus);
      return tutup + 2;
    }
    if (!isAsciiPunctuation(s.codeUnitAt(i + 1))) return i + 1;
    _tandai(i, i + 2, _tetap);
    return i + 2;
  }

  int _dolar(int i, DollarMathCloser dolar) {
    if (s.startsWith(r'$$', i)) {
      var tutup = s.indexOf(r'$$', i + 2);
      while (tutup > 0 && s[tutup - 1] == r'\') {
        tutup = s.indexOf(r'$$', tutup + 1);
      }
      if (tutup == -1) return i + 2;
      _tandai(i, tutup + 2, _rumus);
      return tutup + 2;
    }
    final harga = _hargaSesudah.matchAsPrefix(s, i) != null;
    if (harga && _uang(i)) {
      _lolos(i);
      return i + 1;
    }
    final tutup = dolar.find(i);
    if (tutup == -1) return i + 1;
    // "$ 5 juta dan $ 10 juta" dan "$5 atau US$ 10": kedua tanda dolar memimpin angka, jadi keduanya harga.
    if (harga && _hargaSesudah.matchAsPrefix(s, tutup) != null && (s[tutup - 1].trim().isEmpty || _uang(tutup))) {
      _lolos(i);
      return i + 1;
    }
    _tandai(i, tutup + 1, _rumus);
    return tutup + 1;
  }

  bool _uang(int i) => _kodeUang.hasMatch(s.substring(i < 3 ? 0 : i - 3, i));

  int _tutupKurung(int i) {
    final tujuan = _tujuanTautan.matchAsPrefix(s, i);
    if (tujuan != null) {
      _tandai(i, tujuan.end, _tetap);
      return tujuan.end;
    }
    final sesudah = i + 1 < s.length ? s[i + 1] : '';
    var k = i - 1;
    while (k >= 0 && s.codeUnitAt(k) >= 0x30 && s.codeUnitAt(k) <= 0x39) {
      k--;
    }
    final nomor = k >= 0 && k < i - 1 && s[k] == '[' && jenis[k] == _teks;
    // "f[x](y)" bukan tautan dan "[Sumber]: https://..." bukan definisi tautan (paket menyembunyikan baris itu).
    if (sesudah == '(' ? soal : nomor && !_beralamat.contains(s.substring(k + 1, i)) || soal && sesudah == ':') _lolos(i);
    return i + 1;
  }

  // ---- 2. tanda di awal baris dan tabel ----

  void _periksaBaris() {
    final baris = <(int, int)>[];
    for (var i = 0; i <= s.length; i = baris.last.$2 + 1) {
      baris.add((i, _akhirBaris(i)));
    }
    final isi = [for (final (a, z) in baris) s.substring(a, z)];
    bool kosong(int k) => isi[k].trim().isEmpty;
    bool kunci(int k) => terkunci.contains(baris[k].$1);

    final tabel = <int>{};
    for (var k = 0; k + 1 < baris.length; k++) {
      if (kunci(k) || !isi[k].contains('|') || !isi[k + 1].contains('|') || !_pemisahTabel.hasMatch(isi[k + 1])) continue;
      if (k > 0 && !kosong(k - 1)) sisip[baris[k].$1] = '\n';
      var m = k;
      while (m < baris.length && isi[m].contains('|') && !kunci(m)) {
        tabel.add(m++);
      }
      k = m - 1;
    }

    int awal(int k) => baris[k].$1 + isi[k].length - isi[k].trimLeft().length;
    Match? tanda(RegExp pola, int k) {
      if (tabel.contains(k) || kosong(k) || kunci(k) || _hanyaTanda.matchAsPrefix(s, awal(k)) != null) return null;
      return pola.matchAsPrefix(s, awal(k));
    }

    bool berlaku(RegExp pola) => !soal || [for (var k = 0; k < baris.length; k++) tanda(pola, k)].nonNulls.length > 1;
    final daftar = [_butir, _nomor].where(berlaku).toList();

    // Potongan tempat pasangan bintang dicari: satu paragraf, satu butir daftar, atau satu sel tabel.
    final bagian = <(int, int)>[];
    var sambung = false;
    for (var k = 0; k < baris.length; k++) {
      final (a, z) = baris[k];
      if (tabel.contains(k)) {
        var dari = a;
        for (var p = a; p <= z; p++) {
          if (p == z || s[p] == '|' && jenis[p] == _teks) {
            bagian.add((dari, p));
            dari = p + 1;
          }
        }
        sambung = false;
        continue;
      }
      if (kosong(k)) {
        sambung = false;
        continue;
      }
      final butir = daftar.map((pola) => tanda(pola, k)).nonNulls.firstOrNull;
      final p = butir?.end ?? awal(k);
      if (soal && !kunci(k)) {
        for (final pola in _tandaBaris) {
          final m = pola.matchAsPrefix(s, p);
          if (m == null || m.end > z) continue;
          _lolos(p + m.group(1)!.length);
          break;
        }
      }
      if (sambung && butir == null && (soal || _blok.matchAsPrefix(s, p) == null)) {
        bagian.last = (bagian.last.$1, z);
      } else {
        bagian.add((p, z));
      }
      sambung = true;
    }

    for (final (a, z) in bagian) {
      _bintang(a, z);
      _tandaLain(a, z);
    }
  }

  // ---- 3. bintang ----

  void _bintang(int awal, int akhir) {
    final deret = <(int, int)>[];
    for (var i = awal; i < akhir; i++) {
      if (s[i] != '*' || jenis[i] != _teks) continue;
      var e = i;
      while (e < akhir && s[e] == '*') {
        e++;
      }
      deret.add((i, e));
      i = e - 1;
    }

    // Kata (dua huruf atau lebih, tanpa angka) yang menempel di posisi ini.
    bool kata(int dari, int langkah) {
      var n = 0;
      for (var i = dari; i >= awal && i < akhir && jenis[i] == _teks && _hurufAngka.hasMatch(s[i]); i += langkah) {
        if (!_huruf.hasMatch(s[i])) return false;
        n++;
      }
      return n > 1;
    }

    bool kiri((int, int) r) {
      var i = r.$1 - 1;
      // Faktorial dan aksen: 5!*3, n!*2, x'*y.
      if (i > awal && "!'’′".contains(s[i]) && !kata(i - 1, -1)) i--;
      return i >= awal && (jenis[i] == _rumus || _nilaiKiri.hasMatch(s[i]));
    }

    bool kanan((int, int) r) {
      var i = r.$2;
      if (i + 1 < akhir && '-+−±'.contains(s[i])) i++;
      return i < akhir && (jenis[i] == _rumus || _nilaiKanan.hasMatch(s[i]));
    }

    bool spasiKiri((int, int) r) => r.$1 <= awal || s[r.$1 - 1].trim().isEmpty;
    bool spasiKanan((int, int) r) => r.$2 >= akhir || s[r.$2].trim().isEmpty;
    bool diapit((int, int) r) => !spasiKanan(r) && (spasiKiri(r) ? ')]'.contains(s[r.$2]) : _apit.contains('${s[r.$1 - 1]}${s[r.$2]}'));
    bool berspasi(int dari, int sampai) {
      for (var i = dari; i < sampai; i++) {
        if (jenis[i] == _teks && s[i].trim().isEmpty) return true;
      }
      return false;
    }

    int? miring, tebal; // awal isi yang sedang terbuka
    for (var k = 0; k < deret.length; k++) {
      final r = deret[k];
      final lebar = r.$2 - r.$1;
      final m = lebar != 2, t = lebar > 1;

      if (!kiri(r) || !kanan(r)) {
        if (diapit(r) || soal && spasiKiri(r) && spasiKanan(r)) {
          // Tanda catatan "*) belum termasuk pajak" dan "(*) wajib diisi", atau tanda kali berspasi "2 * 3".
          _lolosDeret(r.$1, r.$2);
        } else if (!spasiKiri(r) && (m && miring != null || t && tebal != null)) {
          if (m) miring = null;
          if (t) tebal = null;
        } else if (!spasiKanan(r)) {
          if (m) miring = r.$2;
          if (t) tebal = r.$2;
        }
        continue;
      }

      // Di antara dua nilai: tanda kali, kecuali jelas format di tengah kata ("**k**apital", "di**tulis**kan").
      final lanjut = deret.skip(k + 1).where((x) => x.$2 - x.$1 == lebar).firstOrNull;
      final penutup = lanjut != null && kiri(lanjut) && !kanan(lanjut);
      final kataKiri = kata(r.$1 - 1, -1), kataKanan = kata(r.$2, 1);
      final hitungan = !kataKiri && !kataKanan;
      final buka = t ? tebal : miring;
      final bool format;
      if (buka != null) {
        format = t || !hitungan || !berspasi(buka, r.$1) && !penutup;
        if (format && m) miring = null;
        if (format && t) tebal = null;
      } else if (lanjut == null) {
        format = false;
      } else {
        final rapat = !berspasi(r.$2, lanjut.$1);
        if (!t) {
          // Juga satu huruf variabel yang menempel pada angka atau kurung: 2*x* + 3*y*, *f*(*x*).
          format = penutup && rapat;
        } else if (penutup) {
          format = !hitungan;
        } else {
          format = rapat && (kataKiri || kata(lanjut.$2, 1));
        }
        if (format && m) miring = r.$2;
        if (format && t) tebal = r.$2;
      }
      if (!format) _lolosDeret(r.$1, r.$2);
    }
  }

  // ---- 4. garis bawah, coret, kurung sudut, catatan kaki ----

  void _tandaLain(int awal, int akhir) {
    for (var i = awal; i < akhir; i++) {
      if (jenis[i] != _teks) continue;
      final c = s[i];
      if (soal && c == '<' && !s.startsWith('<http', i)) _lolos(i); // komentar HTML disembunyikan paket
      if (soal && c == '^' && i > 0 && s[i - 1] == '[') _lolos(i);
      if (c != '_' && (c != '~' || !soal)) continue;
      var e = i + 1;
      while (e < akhir && s[e] == c) {
        e++;
      }
      final baris = s.substring(s.lastIndexOf('\n', i) + 1, _akhirBaris(i)).trim();
      if (c == '~' ? e - i > 1 : soal || e - i > 2 && baris.length > e - i) _lolosDeret(i, e);
      i = e - 1;
    }
  }
}
