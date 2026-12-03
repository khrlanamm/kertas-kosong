import 'package:material_ui/material_ui.dart';

import '../../../../tema.dart';

/// Satu kotak catatan dengan tombol simpan. [awal] = isi tersimpan saat ini; kotak ditandai "Belum disimpan" selama isinya
/// berbeda. [simpan] mengembalikan null bila berhasil, selain itu pesan galat yang ditampilkan di bawah kotak.
class EditorCatatan extends StatefulWidget {
  const EditorCatatan({
    super.key,
    required this.judul,
    required this.keterangan,
    required this.awal,
    required this.maks,
    required this.simpan,
    this.aktif = true,
    this.labelSimpan = 'Simpan catatan',
  });

  final String judul;
  final String keterangan;
  final String awal;
  final int maks;
  final Future<String?> Function(String teks) simpan;
  final bool aktif;
  final String labelSimpan;

  @override
  State<EditorCatatan> createState() => _EditorCatatanState();
}

class _EditorCatatanState extends State<EditorCatatan> {
  late final TextEditingController _teks = TextEditingController(text: widget.awal)..addListener(_berubah);
  late String _dasar = widget.awal;
  bool _sibuk = false;
  String? _galat;

  bool get _kotor => _teks.text != _dasar;

  void _berubah() => setState(() {});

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
  }

  @override
  void dispose() {
    _teks.dispose();
    super.dispose();
  }

  Future<void> _simpan() async {
    final teks = _teks.text.trim();
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    final galat = await widget.simpan(teks);
    if (!mounted) return;
    setState(() {
      _sibuk = false;
      _galat = galat;
      if (galat == null) {
        _dasar = teks;
        _teks.text = teks;
      }
    });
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
