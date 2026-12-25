import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:val_latex_flutter/val_latex_flutter.dart' show parseLatex;

import '../konfigurasi.dart';
import '../tema.dart';
import '../util/bimbel/tautan.dart' show hostBerbentukAngka;
import '../util/teks_markdown.dart';
import '../util/teks_rumus.dart';
import 'gambar_jaringan.dart';
import 'rumus_lebar.dart';

/// Aturan keamanan Markdown di [Konten]; satu aturan untuk semua pemakai (soal, pembahasan, deskripsi, materi, panduan).
///
/// Konten ditulis admin dan tentor tetapi dibaca banyak orang, jadi Markdown diperlakukan seperti masukan tak tepercaya:
///
/// - Gambar HANYA dimuat bila `https` dan berasal dari tempat sendiri: bucket Storage proyek ini
///   (`firebasestorage.googleapis.com/v0/b/{bucket}/...` atau `storage.googleapis.com/{bucket}/...`), situs portal sendiri,
///   aset bawaan (`assets/...`), atau host pada [hostGambarTambahan]. Gambar dari tempat lain TIDAK dimuat (gambar pelacak
///   dan gambar yang bisa diganti diam-diam oleh pihak luar); pembaca hanya melihat pemberitahuan dan, bila alamatnya
///   `https`, tombol untuk membukanya sendiri.
/// - Tautan HANYA skema `https` (bukan `javascript:`, `data:`, `http:`, `mailto:`), host ditampilkan di samping teks tautan,
///   dan dibuka di tab baru. Alamat polos `http://` dan `www.` dinaikkan ke https ([keHttps]); alamat `mailto:`, `tel:`, dan
///   `http://` di balik label tetap ditulis supaya terbaca ([alamatTertulis]).
/// - HTML mentah tidak ditafsirkan; tampil sebagai teks.
/// - Teks lebih panjang dari [batasPanjang] dipotong.
abstract final class KebijakanKonten {
  /// Karakter (UTF-16) paling banyak yang ditampilkan.
  static const int batasPanjang = 30000;

  /// Panjang alamat paling banyak yang dianggap sah.
  static const int batasUrl = 2000;

  /// Daftar host gambar tepercaya tambahan, satu-satunya tempat melonggarkan aturan gambar. Isi hanya nama host persis
  /// (huruf kecil, tanpa subdomain bebas). `kertas-kosong.web.app` adalah alamat lama website sebelum pindah ke
  /// kertaskosong.id; konten lama yang menautkan gambar dari sana tetap tampil.
  static const List<String> hostGambarTambahan = <String>['kertas-kosong.web.app'];

  static final RegExp _terlarang = RegExp(r'[^\x21-\x7e]|[\\"<>`]');
  static final RegExp _punycode = RegExp(r'(^|\.)xn--', caseSensitive: false);
  static final RegExp _ekstensiAset = RegExp(r'^assets/[A-Za-z0-9_./-]{1,200}$');

  /// Uraikan [url] menjadi alamat https yang aman dibuka, atau null. Menolak skema lain (termasuk skema ganda seperti
  /// `https://https://x`, `javascript:...https://x`), karakter di luar ASCII tercetak (spasi, kontrol, huruf non-Latin
  /// penyamar), kredensial `user@`, port, host tanpa titik, alamat IP (termasuk bentuk yang dibaca peramban sebagai IPv4,
  /// seperti `0x7f.0.0.1`), dan host punycode (`xn--`).
  static Uri? tautanAman(String? url) {
    if (url == null || url.isEmpty || url.length > batasUrl) return null;
    if (_terlarang.hasMatch(url)) return null;
    if (!url.toLowerCase().startsWith('https://')) return null;
    final u = Uri.tryParse(url);
    if (u == null || u.scheme != 'https') return null;
    if (u.userInfo.isNotEmpty || u.hasPort) return null;
    final host = u.host;
    if (host.isEmpty || !host.contains('.') || host.startsWith('.') || host.endsWith('.')) return null;
    if (host.contains(':') || host.contains('%') || host.contains('@') || hostBerbentukAngka(host) || _punycode.hasMatch(host)) return null;
    return u;
  }

  /// Bentuk https dari alamat polos `http://` atau `www.`; alamat lain dikembalikan apa adanya.
  static String keHttps(String alamat) {
    final rendah = alamat.toLowerCase();
    if (rendah.startsWith('http://')) return 'https://${alamat.substring('http://'.length)}';
    return rendah.startsWith('www.') ? 'https://$alamat' : alamat;
  }

  static final RegExp _terbaca = RegExp(r'^[\x21-\x7e]{1,100}$');

  /// Alamat yang tidak boleh dibuka dari label tautannya tetapi berguna dibaca: isi `mailto:` dan `tel:` sampai sebelum "?", serta
  /// alamat `http://` dan `www.` apa adanya. Null untuk skema lain dan untuk alamat yang terlalu panjang atau tidak terbaca.
  static String? alamatTertulis(String url) {
    final rendah = url.toLowerCase();
    final alamat = switch (rendah) {
      _ when rendah.startsWith('mailto:') || rendah.startsWith('tel:') => url.substring(url.indexOf(':') + 1).split('?').first,
      _ when rendah.startsWith('http://') || rendah.startsWith('www.') => url,
      _ => '',
    };
    return _terbaca.hasMatch(alamat) ? alamat : null;
  }

  /// Ada segmen `.` atau `..` (setelah dekode) yang dapat dipakai menyeberang folder.
  static bool _adaSegmenLompat(Uri u) => u.pathSegments.any((s) => s == '.' || s == '..');

  /// Gambar dari tempat sendiri: https dengan host dan jalur yang cocok persis. [bucket] bawaan [Konfigurasi.storageBucket].
  static bool gambarTepercaya(String url, {String? bucket}) {
    final u = tautanAman(url);
    if (u == null) return false;
    final host = u.host.toLowerCase();
    final nama = (bucket ?? Konfigurasi.storageBucket).trim();
    final segmen = u.pathSegments;
    if (_adaSegmenLompat(u)) return false;
    if (nama.isNotEmpty) {
      // https://firebasestorage.googleapis.com/v0/b/{bucket}/o/{objek}?alt=media&token=...
      if (host == 'firebasestorage.googleapis.com' && segmen.length >= 5 && segmen[0] == 'v0' && segmen[1] == 'b' && segmen[2] == nama && segmen[3] == 'o') {
        return true;
      }
      // https://storage.googleapis.com/{bucket}/{objek}
      if (host == 'storage.googleapis.com' && segmen.length >= 2 && segmen[0] == nama) return true;
    }
    final situs = Uri.tryParse(Konfigurasi.urlWebsite);
    if (situs != null && situs.scheme == 'https' && situs.host.isNotEmpty && host == situs.host.toLowerCase()) return true;
    return hostGambarTambahan.contains(host);
  }

  /// Jalur aset bawaan (`assets/...`) tanpa `..`, atau null bila [url] bukan aset sendiri.
  static String? asetSendiri(String url) {
    if (!_ekstensiAset.hasMatch(url)) return null;
    if (url.split('/').any((s) => s == '.' || s == '..' || s.isEmpty)) return null;
    return url;
  }
}

/// Keterangan di bawah kolom yang isinya ditampilkan dengan [Konten]. Penulisnya panitia dan relawan yang belum tentu mengenal
/// kata "Markdown", jadi yang ditulis cara memakainya.
const String bantuanMarkdown = 'Tebal: **teks**. Daftar: awali baris dengan "- ". Tautan harus diawali https://.';

/// `helperMaxLines` untuk [bantuanMarkdown]: di layar 320 px dengan teks dua kali, kalimatnya perlu lebih dari tiga baris bawaan tema.
const int barisBantuanMarkdown = 12;

/// Menampilkan teks soal, bacaan, atau pembahasan: Markdown, tabel, gambar, dan rumus LaTeX.
///
/// Rumus ditulis di antara tanda dolar: `$\frac{a}{b}$` untuk rumus dalam kalimat,
/// atau `$$x^2 + y^2 = r^2$$` untuk rumus di baris sendiri.
///
/// Aman untuk masukan tak tepercaya: lihat [KebijakanKonten].
class Konten extends StatelessWidget {
  const Konten(this.teks, {super.key, this.style, this.bucket, this.soal = false, this.tautanAktif = true});

  final String teks;
  final TextStyle? style;

  /// Isi soal: pertanyaan, bacaan, pilihan, pernyataan, atau pembahasan. Yang berlaku sebagai format hanya yang ada di dialog Format
  /// teks soal; tanda lain, misalnya "- 5" dan "2*3*4", tampil apa adanya ([amankanMarkdown]).
  final bool soal;

  /// False selama mengerjakan tryout: tautan dan alamat hanya teks. Membukanya memindahkan peserta ke tab lain, yang dicatat pengawasan
  /// sebagai pelanggaran.
  final bool tautanAktif;

  /// Bucket Storage yang dianggap milik sendiri; bawaan [Konfigurasi.storageBucket]. Diubah hanya di tes.
  final String? bucket;

  /// Pembuka tautan. Bawaan membuka di tab baru (aplikasi luar di luar web); diganti di tes.
  @visibleForTesting
  static Future<bool> Function(Uri) pembuka = _bukaDiTabBaru;

  static Future<bool> _bukaDiTabBaru(Uri u) => launchUrl(u, mode: LaunchMode.externalApplication, webOnlyWindowName: '_blank');

  /// Dipanggil paketnya dengan alamat apa adanya, juga saat gambar di dalam label tautan diketuk. Gambar itu tidak melewati [_tautan],
  /// jadi aturannya diperiksa lagi: hanya alamat polos, yang [judul]-nya alamat itu sendiri, yang dinaikkan ke https.
  static void _bukaTautan(String url, String judul) {
    final https = KebijakanKonten.keHttps(url);
    final u = KebijakanKonten.tautanAman(KebijakanKonten.keHttps(judul) == https ? https : url);
    if (u == null) return;
    pembuka(u);
  }

  static String _potong(String s) {
    if (s.length <= KebijakanKonten.batasPanjang) return s;
    var akhir = KebijakanKonten.batasPanjang;
    // Jangan memotong di tengah pasangan surrogate (emoji).
    final c = s.codeUnitAt(akhir);
    if (c >= 0xDC00 && c <= 0xDFFF) akhir--;
    return s.substring(0, akhir);
  }

  Widget _gambar(BuildContext context, String url, double? lebar, double? tinggi) {
    final aset = KebijakanKonten.asetSendiri(url);
    final Widget isi;
    if (aset != null) {
      isi = Image.asset(
        aset,
        width: lebar,
        height: tinggi,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stack) => const Text('[Gambar tidak dapat dimuat]'),
      );
    } else if (KebijakanKonten.gambarTepercaya(url, bucket: bucket)) {
      isi = GambarJaringan(url, lebar: lebar, tinggi: tinggi);
    } else {
      return _GambarLuar(url: url, bisaDibuka: tautanAktif);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Jarak.s2),
      child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 420), child: isi),
    );
  }

  InlineSpan _tautan(LinkBuildDetails d) {
    // Alamat polos terlihat utuh, jadi "www." dan "http://" boleh dinaikkan ke https. Tautan berlabel tidak: labelnya bisa menutupi alamat.
    final u = KebijakanKonten.tautanAman(d.isAutolink ? KebijakanKonten.keHttps(d.url) : d.url);
    if (u == null || !tautanAktif) return _tautanMati(d, u?.host ?? KebijakanKonten.alamatTertulis(d.url));
    final span = d.defaultSpan();
    // Tautan otomatis sudah menampilkan alamatnya sendiri.
    if (d.isAutolink) return span;
    final dasar = d.style;
    return TextSpan(
      children: [
        span,
        TextSpan(
          text: ' (${u.host})',
          style: dasar.copyWith(
            fontSize: (dasar.fontSize ?? 14) * 0.85,
            color: Theme.of(d.context).colorScheme.onSurfaceVariant,
            decoration: TextDecoration.none,
          ),
        ),
      ],
    );
  }

  /// Tautan yang tidak bisa dibuka: teks biasa, dengan [alamat] dalam kurung bila labelnya belum memuatnya. TappableTextSpan tanpa onTap
  /// cukup bagi paketnya dan tidak dibacakan sebagai tautan.
  InlineSpan _tautanMati(LinkBuildDetails d, String? alamat) {
    final biasa = d.config.style ?? DefaultTextStyle.of(d.context).style;
    final tambahan = d.isAutolink || alamat == null || d.label.contains(alamat) ? '' : ' ($alamat)';
    // Label yang memuat gambar dipertahankan (gambarnya tetap lewat pemeriksaan sendiri); label teks digambar biasa.
    final adaWidget = d.labelSpans.any((s) => s.toPlainText() != s.toPlainText(includePlaceholders: false));
    if (adaWidget) {
      return TappableTextSpan.wrapping(children: [...d.labelSpans, TextSpan(text: tambahan)], style: biasa, mouseCursor: SystemMouseCursors.basic);
    }
    return TappableTextSpan(text: '${d.label}$tambahan', style: biasa, mouseCursor: SystemMouseCursors.basic);
  }

  /// Paket rumus merekam gambar tiap rumus lebih dulu. Di peramban, rekaman yang hanya berisi satu goresan ("\$x\$", "\$1\$")
  /// sering dibuang saat pemangkasan, jadi simbolnya tidak tampil: pilihan jawaban terlihat kosong. Garis berukuran
  /// nol menjadikannya selalu dua goresan; ukuran lain, sekecil apa pun, terbaca sebagai titik. Hanya terlihat di peramban,
  /// tidak di `flutter test`.
  @visibleForTesting
  static String rumusSelaluTampil(String tex) {
    final aman = amankanRumus(tex);
    if (aman.trim().isEmpty || aman.trimRight().endsWith(r'\')) return aman;
    final tampil = '$aman\\rule{0em}{0em}';
    if (!parseLatex(tampil, options: opsiUrai).hasErrors) return tampil;
    // Rumus yang gagal diurai dicetak paketnya sebagai teks, jadi yang diserahkan persis yang diketik penulisnya.
    return parseLatex(aman, options: opsiUrai).hasErrors ? tex : aman;
  }

  static const _gayaMarkdown = GptMarkdownStyleSheet(
    // Rumus yang lebar dilipat, dikecilkan, atau digeser oleh [rumusSebaris] dan [rumusBlok]. Penggulung bawaan paketnya memotong
    // goresan di tepi atas rumus.
    latex: LatexStyle(scrollBlockHorizontally: false),
    // Kalimat di dalam sel dilipat, jadi semua kolom selalu terlihat.
    table: TableStyle(borderColor: Warna.garisTegas, headerBackground: Warna.tinta50, overflow: TableOverflow.wrap),
    // Kepala bawaannya berbahasa Inggris ("Code", "Copy code").
    codeBlock: CodeBlockStyle(showLanguageLabel: false, showCopyButton: false),
  );

  @override
  Widget build(BuildContext context) {
    final gaya = style ?? Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.6);
    final terpotong = teks.length > KebijakanKonten.batasPanjang;
    final markdown = GptMarkdown(
      amankanMarkdown(_potong(teks), soal: soal),
      style: gaya,
      useDollarSignsForLatex: true,
      latexWorkaround: rumusSelaluTampil,
      inlineLatexBuilder: rumusSebaris,
      blockLatexBuilder: rumusBlok,
      styleSheet: _gayaMarkdown,
      // HTML mentah tidak ditafsirkan: tampil sebagai teks.
      html: false,
      autolink: tautanAktif,
      onLinkTap: tautanAktif ? _bukaTautan : null,
      inlineLinkBuilder: _tautan,
      imageBuilder: _gambar,
    );
    if (!terpotong) return markdown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        markdown,
        const SizedBox(height: Jarak.s2),
        Text('Teks terlalu panjang, sebagian tidak ditampilkan.', style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

/// Pengganti gambar dari situs luar: pemberitahuan dan, bila [bisaDibuka] dan alamatnya https yang sah, tombol untuk membukanya sendiri.
class _GambarLuar extends StatelessWidget {
  const _GambarLuar({required this.url, required this.bisaDibuka});

  final String url;
  final bool bisaDibuka;

  @override
  Widget build(BuildContext context) {
    final aman = bisaDibuka ? KebijakanKonten.tautanAman(url) : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Jarak.s2),
      child: Wrap(
        spacing: Jarak.s2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Icon(Icons.image_not_supported_outlined, size: 20, color: Warna.teksRedup),
          const Text('Gambar dari situs luar tidak ditampilkan'),
          if (aman != null)
            TextButton(
              onPressed: () => Konten.pembuka(aman),
              child: Text('Buka gambar di ${aman.host}'),
            ),
        ],
      ),
    );
  }
}
