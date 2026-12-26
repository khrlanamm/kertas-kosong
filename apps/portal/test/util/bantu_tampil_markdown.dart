// Yang dilihat pembaca dari sebuah teks menurut pengurai gpt_markdown, tanpa memasang widget.
//
// [normalkan] menyalin langkah paket sebelum mengurai (gpt_markdown.dart: _normalizeMarkdownSource dan _rewriteDollarMath), yang
// tidak bisa dipanggil dari luar. Periksa lagi setiap kali versi paketnya dinaikkan.
import 'package:gpt_markdown/plusparse/plusparse.dart';
import 'package:gpt_markdown/plusparse/scanner.dart';

bool _lewatPagar(String isi) {
  if (!isi.contains('\n')) return false;
  for (final b in isi.split('\n').skip(1)) {
    if (fenceOpen(unquoted(b)) != null) return true;
  }
  return false;
}

String normalkan(String s) {
  final sumber = s.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
  if (!sumber.contains(r'$')) return sumber;
  final out = StringBuffer();
  final n = sumber.length;
  final dolar = DollarMathCloser(sumber);
  var i = 0;
  var awal = true;
  var akhirParagraf = -1;
  FenceOpen? pagar;
  var dalamPagar = 0;
  while (i < n) {
    if (awal) {
      final ujung = sumber.indexOf('\n', i);
      final end = ujung == -1 ? n : ujung;
      final baris = sumber.substring(i, end);
      if (pagar != null && quoteDepth(baris) < dalamPagar) pagar = null;
      final buka = pagar;
      final membuka = buka == null ? fenceOpen(unquoted(baris)) : null;
      if (buka != null || membuka != null) {
        if (buka != null && isFenceClose(unquoted(baris), buka)) {
          pagar = null;
        } else if (membuka != null) {
          pagar = membuka;
          dalamPagar = quoteDepth(baris);
        }
        out.write(baris);
        if (ujung != -1) out.write('\n');
        i = ujung == -1 ? n : ujung + 1;
        continue;
      }
      awal = false;
    }
    final c = sumber.codeUnitAt(i);
    if (c == 0x0A) {
      out.writeCharCode(c);
      i += 1;
      awal = true;
      continue;
    }
    if (c == 0x60) {
      if (i > akhirParagraf) akhirParagraf = paragraphEnd(sumber, i);
      final span = codeSpanAt(sumber, i, end: akhirParagraf);
      final end = span != null ? span.close + span.run : i + backtickRunAt(sumber, i);
      out.write(sumber.substring(i, end));
      i = end;
      continue;
    }
    if (c == 0x5C && i + 1 < n) {
      out.write(sumber.substring(i, i + 2));
      awal = sumber.codeUnitAt(i + 1) == 0x0A;
      i += 2;
      continue;
    }
    if (c == 0x24) {
      if (i + 1 < n && sumber.codeUnitAt(i + 1) == 0x24) {
        var end = sumber.indexOf(r'$$', i + 2);
        while (end > 0 && sumber.codeUnitAt(end - 1) == 0x5C) {
          end = sumber.indexOf(r'$$', end + 1);
        }
        if (end != -1 && !_lewatPagar(sumber.substring(i + 2, end))) {
          out
            ..write(r'\[')
            ..write(sumber.substring(i + 2, end))
            ..write(r'\]');
          i = end + 2;
          continue;
        }
        out.write(r'$$');
        i += 2;
        continue;
      }
      final end = dolar.find(i);
      if (end != -1) {
        out
          ..write(r'\(')
          ..write(sumber.substring(i + 1, end))
          ..write(r'\)');
        i = end + 1;
        continue;
      }
    }
    out.writeCharCode(c);
    i += 1;
  }
  return out.toString();
}

MdDocument urai(String s) => Plusparse.parse(normalkan(s), html: MarkdownHtml.none);

/// Teks yang terlihat. Format ditandai supaya tes bisa membedakannya dari teks biasa: `<b>`, `<i>`, `<s>`, `<kode>`, `<rumus>`,
/// `<chip>`, `<judul>`, `<kutip>`, `<garis>`, `<butir>`, `<angka N>`, `<tabel>`.
String tampil(String s) => _blok(urai(s).children);

String _blok(List<MdNode> n) => n.map(_satu).join('\n\n');

String _satu(MdNode n) => switch (n) {
  MdHeading(:final level, :final children) => '<judul$level>${_inline(children)}</judul>',
  MdParagraph(:final children) => _inline(children),
  MdBlockQuote(:final children) => '<kutip>${_blok(children)}</kutip>',
  MdCodeBlock(:final code) => '<blokkode>$code</blokkode>',
  MdUnorderedList(:final items) => items.map((i) => '<butir>${_campur(i.children)}').join('\n'),
  MdOrderedList(:final items) => items.map((i) => '<angka ${i.number}>${_campur(i.children)}').join('\n'),
  MdCheckbox(:final checked, :final children) => '<kotak ${checked ? 'x' : ''}>${_inline(children)}',
  MdRadio(:final selected, :final children) => '<radio ${selected ? 'x' : ''}>${_inline(children)}',
  MdTable(:final header, :final rows) =>
    '<tabel>${[header, ...rows].map((r) => r.cells.map((c) => _inline(c.content)).join(' | ')).join('\n')}</tabel>',
  MdBlockLatex(:final tex) => '<rumusblok>$tex</rumusblok>',
  MdHorizontalRule() => '<garis>',
  MdFootnoteDefinitions() => '<catatan kaki>',
  _ => _inline([n]),
};

bool _sebaris(MdNode n) => switch (n) {
  MdHeading() ||
  MdParagraph() ||
  MdBlockQuote() ||
  MdCodeBlock() ||
  MdUnorderedList() ||
  MdOrderedList() ||
  MdCheckbox() ||
  MdRadio() ||
  MdTable() ||
  MdHorizontalRule() ||
  MdFootnoteDefinitions() => false,
  _ => true,
};

String _campur(List<MdNode> n) {
  final b = StringBuffer();
  for (final x in n) {
    if (_sebaris(x)) {
      b.write(_inline([x]));
    } else {
      if (b.isNotEmpty) b.write('\n');
      b.write(_satu(x));
    }
  }
  return b.toString();
}

String _inline(List<MdNode> n) => n
    .map(
      (x) => switch (x) {
        MdText(:final text) => text,
        MdBold(:final children) => '<b>${_inline(children)}</b>',
        MdItalic(:final children) => '<i>${_inline(children)}</i>',
        MdStrike(:final children) => '<s>${_inline(children)}</s>',
        MdInlineCode(:final text) => '<kode>$text</kode>',
        MdInlineLatex(:final tex) => '<rumus>$tex</rumus>',
        MdBlockLatex(:final tex) => '<rumusblok>$tex</rumusblok>',
        MdLink(:final children, :final url, :final autolink) => '<tautan ${autolink ? 'otomatis ' : ''}$url>${_inline(children)}</tautan>',
        MdImage(:final url, :final alt) => '<gambar $alt $url>',
        MdSourceTag(:final id) => '<chip $id>',
        MdFootnoteReference(:final label) => '<catatan $label>',
        MdLineBreak() => '\n',
        _ => '<? ${x.runtimeType}>',
      },
    )
    .join();
