import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:material_ui/material_ui.dart';
import 'package:val_latex_flutter/val_latex_flutter.dart' show parseLatex;

import '../tema.dart';
import '../util/teks_markdown.dart';
import '../util/teks_rumus.dart';
import 'gambar_jaringan.dart';
import 'konten.dart';
import 'rumus_lebar.dart';

// Bagian `Konten` yang diunduh belakangan: semua yang memakai paket Markdown dan paket rumus.

/// Yang digambar [Konten] sesudah [Konten.siapkan] selesai; arti isiannya sama. Hanya konten.dart yang boleh mengimpor berkas ini, dan
/// hanya dengan `deferred as`: satu impor biasa di tempat lain mengembalikan kedua paketnya ke unduhan pertama.
class KontenTampil extends StatelessWidget {
  const KontenTampil(this.teks, {super.key, this.style, this.bucket, required this.soal, required this.tautanAktif});

  final String teks;
  final TextStyle? style;
  final bool soal;
  final bool tautanAktif;
  final String? bucket;

  /// Dipanggil paketnya dengan alamat apa adanya, juga saat gambar di dalam label tautan diketuk. Gambar itu tidak melewati [_tautan],
  /// jadi aturannya diperiksa lagi: hanya alamat polos, yang [judul]-nya alamat itu sendiri, yang dinaikkan ke https.
  static void _bukaTautan(String url, String judul) {
    final https = KebijakanKonten.keHttps(url);
    final u = KebijakanKonten.tautanAman(KebijakanKonten.keHttps(judul) == https ? https : url);
    if (u == null) return;
    Konten.pembuka(u);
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
    // Kepala bawaannya berbahasa Inggris ("Code", "Copy code"). Font kode bawaan paketnya tidak diunduh (tool/ramping.mjs).
    codeBlock: CodeBlockStyle(fontFamily: keluargaFont, showLanguageLabel: false, showCopyButton: false),
    inlineCode: InlineCodeStyle(fontFamily: keluargaFont),
  );

  static (TextTheme, GptMarkdownThemeData)? _temaTerakhir;

  /// Judul di dalam isi tidak boleh lebih besar daripada judul halaman, dan tautannya berkontras >= 4,5:1 di atas putih dan kertas
  /// (bawaan paket: 57 sp dan biru muda). Disimpan supaya isi yang dibangun ulang memakai objek tema yang sama.
  static GptMarkdownThemeData _tema(TextTheme teks) {
    if (_temaTerakhir case (final dari, final tema) when dari == teks) return tema;
    final tema = GptMarkdownThemeData(
      brightness: Brightness.light,
      h1: teks.titleLarge?.copyWith(fontSize: 20),
      h2: teks.titleLarge?.copyWith(fontSize: 18),
      h3: teks.titleMedium,
      h4: teks.titleMedium,
      h5: teks.titleSmall,
      h6: teks.titleSmall,
      hrLineColor: Warna.garis,
      linkColor: Warna.tinta600,
      linkHoverColor: Warna.tinta800,
    );
    _temaTerakhir = (teks, tema);
    return tema;
  }

  @override
  Widget build(BuildContext context) {
    final gayaTema = Theme.of(context).textTheme;
    final gaya = style ?? gayaTema.bodyLarge?.copyWith(height: 1.6);
    final terpotong = teks.length > KebijakanKonten.batasPanjang;
    final markdown = GptMarkdownTheme(
      gptThemeData: _tema(gayaTema),
      child: GptMarkdown(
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
      ),
    );
    if (!terpotong) return markdown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        markdown,
        const SizedBox(height: Jarak.s2),
        Text('Teks terlalu panjang, sebagian tidak ditampilkan.', style: gayaTema.bodySmall),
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
