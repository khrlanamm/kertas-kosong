import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../layanan/bimbel/galat_bimbel.dart';
import '../layanan/bimbel/pilih_foto.dart' show PemerkecilFotoBersisi, siapkanFotoBersisiProvider;
import '../layanan/bimbel/tulis_bank.dart' show batasGambarBankByte, jenisGambarBank, periksaGambarBank;
import '../tema.dart';
import '../util/bimbel/dimensi_gambar.dart' show bacaDimensiGambar;
import '../util/bimbel/kabar.dart' show sisiMaksGambarJawaban;
import 'konten.dart';
import 'umum.dart';

/// Mengunggah satu gambar bertipe [tipe] (dari isinya, bukan dari nama berkasnya) dan mengembalikan URL yang disisipkan ke teks.
/// Tanpa callback ini [EditorKonten] memakai `Repo.unggahGambar(ujianId, ...)` (gambar soal tryout).
typedef UnggahGambar = Future<String> Function(Uint8List data, String tipe);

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

/// Pemilih berkas [EditorKonten] yang tidak diberi `pemilih`; diganti di tes.
final pemilihGambarProvider = Provider<PemilihGambar>((ref) => pilihGambarDariPerangkat);

/// Kenapa tombol simpan mati selama gambar masih dikirim ([EditorKonten.onUnggah]).
class TungguGambar extends StatelessWidget {
  const TungguGambar({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text('Tunggu gambar selesai diunggah.', style: Theme.of(context).textTheme.bodySmall),
  );
}

/// Gambar yang tidak jadi diunggah, dengan sebabnya untuk pengguna.
class _GambarDitolak implements Exception {
  const _GambarDitolak(this.pesan);

  final String pesan;
}

/// Kolom isi soal: tebal, miring, daftar, tabel, rumus LaTeX, dan gambar, lengkap dengan pratinjau.
///
/// Dipakai editor tryout (gambar ke `soal/{ujianId}/`) dan editor bank soal (dengan [unggah], [periksa], dan [pemilih]). Foto yang
/// besar diperkecil sebelum diunggah.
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
    this.onUnggah,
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

  /// Pemeriksa berkas pengganti; null memakai [periksaGambarBank].
  final PeriksaGambar? periksa;

  /// Pemilih berkas pengganti (untuk tes); null memakai [pemilihGambarProvider].
  final PemilihGambar? pemilih;

  /// Dipanggil true saat sebuah gambar mulai diolah dan dikirim, lalu false sesudahnya, juga bila gagal atau editornya sudah ditutup.
  /// Halaman mematikan tombol simpannya selama itu: isi yang disimpan belum memuat gambarnya.
  final ValueChanged<bool>? onUnggah;

  /// True memberi tombol alat sasaran sentuh minimal 48 dp (editor baru); false mempertahankan tampilan padat editor tryout.
  final bool sasaranBesar;

  @override
  ConsumerState<EditorKonten> createState() => _EditorKontenState();
}

class _EditorKontenState extends ConsumerState<EditorKonten> {
  /// Batas menunggu satu unggahan. Storage sendiri mencoba ulang sampai 10 menit, dan selama itu tombol simpan halamannya mati.
  static const _batasUnggah = Duration(seconds: 90);

  bool _pratinjau = false;
  bool _mengunggah = false;

  /// Sebab gambar terakhir tidak masuk. Ditulis di bawah tombolnya: di dalam dialog, snackbar tertutup tirainya.
  String? _galatGambar;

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

  /// Foto (JPEG dan WebP) diperkecil bila sisinya lebih dari [sisiMaksGambarJawaban]. PNG biasanya diagram atau tangkapan layar, jadi
  /// hanya yang 2 MB ke atas, supaya garis dan tulisannya tetap tajam.
  static bool _perluDiperkecil(Uint8List data) {
    final jenis = jenisGambarBank(data);
    if (jenis == null) return false;
    if (data.length >= batasGambarBankByte) return true;
    final ukuran = bacaDimensiGambar(data);
    return jenis != 'image/png' && ukuran != null && math.max(ukuran.lebar, ukuran.tinggi) > sisiMaksGambarJawaban;
  }

  /// Isi yang diunggah: foto besar diperkecil dulu, lalu hasilnya diperiksa. Melempar [_GambarDitolak] bila tidak bisa dipakai.
  Future<Uint8List> _siapkan(BerkasGambar berkas, PemerkecilFotoBersisi perkecil) async {
    final Uint8List data;
    try {
      data = _perluDiperkecil(berkas.data) ? (await perkecil(berkas.data, sisiMaks: sisiMaksGambarJawaban)).bytes : berkas.data;
    } on FormatException catch (e) {
      throw _GambarDitolak(e.message);
    } catch (_) {
      throw const _GambarDitolak('Gambar tidak bisa dibaca. Coba pilih gambar lain.');
    }
    final salah = (widget.periksa ?? periksaGambarBank)(berkas.nama, berkas.ekstensi, data);
    if (salah != null) throw _GambarDitolak(salah);
    return data;
  }

  UnggahGambar _unggahTryout() {
    final repo = ref.read(repoProvider);
    final ujianId = widget.ujianId;
    return (data, tipe) => repo.unggahGambar(ujianId, data, tipe);
  }

  void _gagalGambar(String pesan) {
    if (mounted) setState(() => _galatGambar = pesan);
  }

  Future<void> _unggahGambar() async {
    setState(() => _galatGambar = null);
    // Dibaca sebelum menunggu: editornya bisa ditutup selagi berkas dipilih atau dikirim.
    final PemilihGambar pilih = widget.pemilih ?? ref.read(pemilihGambarProvider);
    final perkecil = ref.read(siapkanFotoBersisiProvider);
    final unggah = widget.unggah ?? _unggahTryout();
    final lapor = widget.onUnggah;
    final BerkasGambar? berkas;
    try {
      berkas = await pilih();
    } catch (_) {
      _gagalGambar('Berkas tidak bisa dibaca. Coba pilih ulang.');
      return;
    }
    if (berkas == null || !mounted) return;
    setState(() => _mengunggah = true);
    lapor?.call(true);
    try {
      final data = await _siapkan(berkas, perkecil);
      if (!mounted) return;
      final url = await unggah(data, jenisGambarBank(data)!).timeout(_batasUnggah);
      if (mounted) _sisipkan('\n![gambar]($url)\n');
    } on _GambarDitolak catch (e) {
      _gagalGambar(e.pesan);
    } on TimeoutException {
      _gagalGambar('Gambar belum terkirim. Periksa koneksi, lalu pilih gambarnya lagi.');
    } catch (e) {
      _gagalGambar('Gagal mengunggah gambar. ${GalatBimbel.dari(e).pesan}');
    } finally {
      if (mounted) setState(() => _mengunggah = false);
      lapor?.call(false);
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
        if (_galatGambar case final galat?)
          Padding(
            padding: const EdgeInsets.only(top: Jarak.s1),
            child: Semantics(liveRegion: true, child: Text(galat, style: const TextStyle(color: Warna.salah))),
          ),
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
    'Gambar (grafik, diagram): tekan tombol Gambar. Pakai JPEG, PNG, atau WebP. Foto yang besar diperkecil otomatis.';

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
