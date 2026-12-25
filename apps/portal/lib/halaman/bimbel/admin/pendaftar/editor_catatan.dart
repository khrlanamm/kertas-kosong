import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../tema.dart';
import '../../../../util/bimbel/suntingan_belum_disimpan.dart';

/// Keadaan satu [EditorCatatan] bagi panel yang memuatnya: apakah ada ketikan yang belum disimpan, dan cara menyimpannya
/// sebelum panel mengirim keputusan.
class PengendaliCatatan extends ChangeNotifier {
  _EditorCatatanState? _editor;
  bool _kotor = false;

  bool get kotor => _kotor;

  /// Simpan ketikan yang belum tersimpan. True bila tidak ada yang tertinggal.
  Future<bool> simpanBilaPerlu() async {
    final editor = _editor;
    if (editor == null || !_kotor) return true;
    return editor._simpan();
  }

  void _pasang(_EditorCatatanState editor) {
    _editor = editor;
    _kotor = false;
  }

  void _atur(_EditorCatatanState editor, bool kotor) {
    _editor = editor;
    if (kotor == _kotor) return;
    _kotor = kotor;
    notifyListeners();
  }

  void _lepas(_EditorCatatanState editor) {
    // Editor pendaftar berikutnya sudah terpasang lebih dulu: jangan hapus tandanya.
    if (!identical(_editor, editor)) return;
    _editor = null;
    _kotor = false;
  }
}

/// Satu kotak catatan dengan tombol simpan. [awal] = isi tersimpan saat ini; kotak ditandai "Belum disimpan" selama isinya
/// berbeda, dan Back peramban bertanya dulu. [simpan] mengembalikan null bila berhasil, selain itu pesan galat yang ditampilkan di
/// bawah kotak.
class EditorCatatan extends ConsumerStatefulWidget {
  const EditorCatatan({
    super.key,
    required this.judul,
    required this.keterangan,
    required this.awal,
    required this.maks,
    required this.simpan,
    this.aktif = true,
    this.labelSimpan = 'Simpan catatan',
    this.pengendali,
  });

  final String judul;
  final String keterangan;
  final String awal;
  final int maks;
  final Future<String?> Function(String teks) simpan;
  final bool aktif;
  final String labelSimpan;
  final PengendaliCatatan? pengendali;

  @override
  ConsumerState<EditorCatatan> createState() => _EditorCatatanState();
}

class _EditorCatatanState extends ConsumerState<EditorCatatan> with LaporIsianDialog {
  late final TextEditingController _teks = TextEditingController(text: widget.awal)..addListener(_berubah);
  late String _dasar = widget.awal;
  bool _sibuk = false;
  String? _galat;

  bool get _kotor => _teks.text != _dasar;

  @override
  void initState() {
    super.initState();
    widget.pengendali?._pasang(this);
  }

  void _berubah() {
    setState(() {});
    widget.pengendali?._atur(this, _kotor);
    laporIsian(_kotor);
  }

  @override
  void didUpdateWidget(EditorCatatan lama) {
    super.didUpdateWidget(lama);
    // Isi tersimpan berubah dari luar (mis. admin lain): ikuti hanya bila kotak belum diedit.
    if (lama.awal != widget.awal && !_kotor) {
      _dasar = widget.awal;
      _teks.text = widget.awal;
    } else if (lama.awal != widget.awal) {
      _dasar = widget.awal;
    }
    laporIsian(_kotor);
  }

  @override
  void dispose() {
    widget.pengendali?._lepas(this);
    _teks.dispose();
    super.dispose();
  }

  Future<bool> _simpan() async {
    final teks = _teks.text.trim();
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    final galat = await widget.simpan(teks);
    if (!mounted) return galat == null;
    setState(() {
      _sibuk = false;
      _galat = galat;
      if (galat == null) {
        _dasar = teks;
        _teks.text = teks;
      }
    });
    widget.pengendali?._atur(this, _kotor);
    laporIsian(_kotor);
    return galat == null;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.judul, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(widget.keterangan, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: Jarak.s2),
        TextField(
          controller: _teks,
          enabled: widget.aktif && !_sibuk,
          maxLength: widget.maks,
          maxLines: 3,
          minLines: 2,
          decoration: InputDecoration(labelText: widget.judul, errorText: _galat),
        ),
        const SizedBox(height: Jarak.s1),
        Wrap(
          spacing: Jarak.s3,
          runSpacing: Jarak.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton(
              onPressed: widget.aktif && !_sibuk && _kotor ? _simpan : null,
              child: _sibuk
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(widget.labelSimpan),
            ),
            if (_kotor && !_sibuk)
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.edit_note, size: 20, color: Warna.raguTeks),
                  SizedBox(width: Jarak.s1),
                  Flexible(child: Text('Belum disimpan', style: TextStyle(color: Warna.raguTeks, fontWeight: FontWeight.w600))),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
