import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../layanan/bimbel/galat_bimbel.dart';
import '../tema.dart';
import 'konten.dart';
import 'umum.dart';

/// Mengunggah satu gambar dan mengembalikan URL yang disisipkan ke teks. Tanpa callback ini [EditorKonten] memakai
/// `Repo.unggahGambar(ujianId, ...)` (gambar soal tryout).
typedef UnggahGambar = Future<String> Function(Uint8List data, String nama, String mime);

/// Memeriksa berkas gambar sebelum diunggah. Mengembalikan pesan galat Indonesia, atau null bila boleh diunggah.
/// [ekstensi] apa adanya dari pemilih berkas (bisa berawalan titik, huruf besar, atau null).
typedef PeriksaGambar = String? Function(String nama, String? ekstensi, Uint8List data);

/// Berkas gambar yang dipilih pengguna.
typedef BerkasGambar = ({String nama, String? ekstensi, Uint8List data});

/// Membuka pemilih berkas; null bila dibatalkan.
typedef PemilihGambar = Future<BerkasGambar?> Function();

/// Pemilih berkas bawaan (dialog berkas sistem, hanya gambar).
Future<BerkasGambar?> pilihGambarDariPerangkat() async {
  final berkas = await FilePicker.pickFiles(type: FileType.image);
  if (berkas.isEmpty) return null;
  final f = berkas.first;
  return (nama: f.name, ekstensi: f.extension, data: await f.readAsBytes());
}

/// Kolom isi soal: tebal, miring, daftar, tabel, rumus LaTeX, dan gambar, lengkap dengan pratinjau.
///
/// Dipakai editor tryout (tanpa parameter tambahan; gambar ke `soal/{ujianId}/`) dan editor bank soal (dengan [unggah],
/// [periksa], dan [pemilih]).
class EditorKonten extends ConsumerStatefulWidget {
  const EditorKonten({
    super.key,
    required this.controller,
    required this.label,
    this.ujianId = '',
    this.minBaris = 3,
    this.onChanged,
    this.ringkas = false,
    this.unggah,
    this.periksa,
    this.pemilih,
    this.sasaranBesar = false,
  });

  final TextEditingController controller;
  final String label;

  /// Id tryout untuk unggahan bawaan; boleh kosong bila [unggah] diberikan.
  final String ujianId;
  final int minBaris;
  final VoidCallback? onChanged;

  /// Untuk kolom pendek seperti pilihan jawaban: tanpa pratinjau berdampingan.
  final bool ringkas;

  /// Pengunggah gambar pengganti; null memakai unggahan bawaan ke `soal/{ujianId}/`.
  final UnggahGambar? unggah;

  /// Pemeriksa berkas pengganti; null memakai pemeriksa bawaan (maksimal 2 MB).
  final PeriksaGambar? periksa;

  /// Pemilih berkas pengganti (untuk tes); null memakai dialog berkas sistem.
  final PemilihGambar? pemilih;

  /// True memberi tombol alat sasaran sentuh minimal 48 dp (editor baru); false mempertahankan tampilan padat editor tryout.
  final bool sasaranBesar;

  @override
  ConsumerState<EditorKonten> createState() => _EditorKontenState();
}

class _EditorKontenState extends ConsumerState<EditorKonten> {
  bool _pratinjau = false;
  bool _mengunggah = false;

  void _sisipkan(String teks) {
    final c = widget.controller;
    final pilihan = c.selection.isValid ? c.selection : TextSelection.collapsed(offset: c.text.length);
    c.value = c.value.copyWith(
      text: c.text.replaceRange(pilihan.start, pilihan.end, teks),
      selection: TextSelection.collapsed(offset: pilihan.start + teks.length),
    );
    widget.onChanged?.call();
  }

  /// Tabel contoh, dengan satu baris kosong di atasnya bila ada tulisan sebelum kursor.
  void _sisipkanTabel() {
    final c = widget.controller;
    final sebelum = c.selection.isValid ? c.selection.textBefore(c.text) : c.text;
    final jarak = sebelum.trim().isEmpty || sebelum.endsWith('\n\n') ? '' : (sebelum.endsWith('\n') ? '\n' : '\n\n');
    _sisipkan('$jarak| Kolom 1 | Kolom 2 |\n|---|---|\n| isi | isi |\n');
  }

  /// Pemeriksa bawaan editor tryout: maksimal 2 MB.
  static String? _periksaBawaan(String nama, String? ekstensi, Uint8List data) =>
      data.length > 2 * 1024 * 1024 ? 'Ukuran gambar maksimal 2 MB.' : null;

  static String _mimeDari(String? ekstensi) => switch ((ekstensi ?? 'png').toLowerCase()) {
    '.jpg' || 'jpg' || '.jpeg' || 'jpeg' => 'image/jpeg',
    '.gif' || 'gif' => 'image/gif',
    '.webp' || 'webp' => 'image/webp',
    _ => 'image/png',
  };

  Future<void> _unggahGambar() async {
    final berkas = await (widget.pemilih ?? pilihGambarDariPerangkat)();
    if (berkas == null) return;
    final salah = (widget.periksa ?? _periksaBawaan)(berkas.nama, berkas.ekstensi, berkas.data);
    if (salah != null) {
      if (mounted) tampilkanPesan(context, salah, galat: true);
      return;
    }
    setState(() => _mengunggah = true);
    try {
      final mime = _mimeDari(berkas.ekstensi);
      final unggah = widget.unggah;
      final url = unggah != null
          ? await unggah(berkas.data, berkas.nama, mime)
          : await ref.read(repoProvider).unggahGambar(widget.ujianId, berkas.data, berkas.nama, mime);
      _sisipkan('\n![gambar]($url)\n');
    } catch (e) {
      if (mounted) tampilkanPesan(context, 'Gagal mengunggah gambar. ${GalatBimbel.dari(e).pesan}', galat: true);
    } finally {
      if (mounted) setState(() => _mengunggah = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final kolom = TextField(
      controller: widget.controller,
      minLines: widget.minBaris,
      maxLines: widget.ringkas ? 6 : 24,
      decoration: InputDecoration(label: LabelKolom(widget.label), alignLabelWithHint: true),
      onChanged: (_) {
        widget.onChanged?.call();
        if (_pratinjau) setState(() {});
      },
    );

    final Widget alat = widget.ringkas
        ? Row(
            children: [
              IconButton(
                tooltip: 'Sisipkan gambar',
                visualDensity: widget.sasaranBesar ? VisualDensity.standard : VisualDensity.compact,
                icon: _mengunggah
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.image_outlined, size: 18),
                onPressed: _mengunggah ? null : _unggahGambar,
              ),
              IconButton(
                tooltip: 'Sisipkan rumus',
                visualDensity: widget.sasaranBesar ? VisualDensity.standard : VisualDensity.compact,
                icon: const Icon(Icons.functions, size: 18),
                onPressed: () => _sisipkan(r'$\frac{a}{b}$'),
              ),
            ],
          )
        : Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              _Alat(besar: widget.sasaranBesar, ikon: Icons.image_outlined, label: _mengunggah ? 'Mengunggah...' : 'Gambar', onTap: _mengunggah ? null : _unggahGambar),
              _Alat(besar: widget.sasaranBesar, ikon: Icons.functions, label: 'Rumus', onTap: () => _sisipkan(r'$\frac{a}{b}$')),
              _Alat(besar: widget.sasaranBesar, ikon: Icons.table_chart_outlined, label: 'Tabel', onTap: _sisipkanTabel),
              _Alat(besar: widget.sasaranBesar, ikon: Icons.help_outline, label: 'Bantuan', onTap: () => bantuanFormat(context)),
              _Alat(
                besar: widget.sasaranBesar,
                ikon: _pratinjau ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                label: _pratinjau ? 'Tutup pratinjau' : 'Pratinjau',
                onTap: () => setState(() => _pratinjau = !_pratinjau),
              ),
            ],
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        kolom,
        if (!widget.ringkas) const SizedBox(height: Jarak.s1),
        alat,
        if (_pratinjau)
          Container(
            margin: const EdgeInsets.only(top: Jarak.s2),
            padding: const EdgeInsets.all(Jarak.s4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: Sudut.rSedang,
              border: Border.all(color: Warna.garis),
            ),
            child: widget.controller.text.trim().isEmpty ? const Text('(kosong)') : Konten(widget.controller.text, soal: true),
          ),
      ],
    );
  }
}

class _Alat extends StatelessWidget {
  const _Alat({required this.ikon, required this.label, this.onTap, this.besar = false});

  final bool besar;
  final IconData ikon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onTap,
    style: TextButton.styleFrom(
      visualDensity: besar ? VisualDensity.standard : VisualDensity.compact,
      minimumSize: besar ? const Size(48, 48) : null,
      padding: const EdgeInsets.symmetric(horizontal: Jarak.s2),
    ),
    icon: Icon(ikon, size: 18),
    label: Text(label),
  );
}

const String _teksBantuanFormat =
    'Tebal: **teks**\n'
    'Miring: *teks*\n'
    'Daftar: paling sedikit dua baris yang diawali "- " atau "1. ".\n'
    'Baris baru: tekan Enter dua kali untuk paragraf baru.\n'
    'Tanda lain tampil apa adanya, misalnya 2*3*4, > 5, - 5, dan (1)____.\n'
    'Untuk menampilkan bintang di sekitar kata, tulis \\*kata\\*.\n\n'
    'Rumus dalam kalimat: \$\\frac{3}{4}\$, \$x^2\$, \$\\sqrt{2}\$, \$\\pi r^2\$\n'
    'Rumus di baris sendiri: \$\$x = \\frac{-b \\pm \\sqrt{b^2-4ac}}{2a}\$\$\n'
    'Pangkat dan indeks: \$a^{n+1}\$, \$x_1\$\n'
    'Lainnya: \\times \\div \\leq \\geq \\neq \\cdot \\angle \\degree\n'
    'Kurung kurawal di dalam rumus: \$\\{1, 2, 3\\}\$. Persen dan pagar boleh ditulis biasa: \$25%\$.\n'
    'Deret angka panjang ditulis sebagai teks biasa, bukan rumus.\n\n'
    'Tabel:\n'
    '| Tahun | Jumlah |\n'
    '|---|---|\n'
    '| 2024 | 120 |\n\n'
    'Gambar (grafik, diagram): tekan tombol Gambar. Ukuran maksimal 2 MB.';

Future<void> bantuanFormat(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Format teks soal'),
    content: const SizedBox(
      width: 520,
      child: SingleChildScrollView(
        // semanticsLabel: di web, SelectableText tanpa itu tidak terbaca pembaca layar.
        child: SelectableText(_teksBantuanFormat, semanticsLabel: _teksBantuanFormat),
      ),
    ),
    actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup'))],
  ),
);
