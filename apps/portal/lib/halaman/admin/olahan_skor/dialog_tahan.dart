import 'package:material_ui/material_ui.dart';

import '../../../tema.dart';

/// Batas panjang catatan untuk developer, sama dengan server.
const int catatanTahanMaks = 500;

/// Minta catatan untuk developer; null bila dibatalkan. [awal] = catatan yang sudah tersimpan.
Future<String?> tampilkanDialogTahan(BuildContext context, {String awal = ''}) =>
    showDialog<String>(context: context, builder: (_) => _DialogTahan(awal: awal));

class _DialogTahan extends StatefulWidget {
  const _DialogTahan({required this.awal});

  final String awal;

  @override
  State<_DialogTahan> createState() => _DialogTahanState();
}

class _DialogTahanState extends State<_DialogTahan> {
  late final TextEditingController _catatan = TextEditingController(text: widget.awal);
  bool _dicoba = false;

  @override
  void dispose() {
    _catatan.dispose();
    super.dispose();
  }

  void _tahan() {
    final catatan = _catatan.text.trim();
    if (catatan.isEmpty) {
      setState(() => _dicoba = true);
      return;
    }
    Navigator.pop(context, catatan);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Tahan untuk developer?'),
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Pratinjau ini ditandai ditahan, dan skor peserta tidak berubah. Kabari developer sendiri, karena portal tidak mengirim pesan.'),
          const SizedBox(height: Jarak.s4),
          TextField(
            key: const ValueKey('catatan-tahan'),
            controller: _catatan,
            autofocus: true,
            minLines: 3,
            maxLines: 8,
            maxLength: catatanTahanMaks,
            decoration: InputDecoration(
              labelText: 'Apa yang perlu diperiksa?',
              hintText: 'Contoh: skor PU terlihat terlalu rendah.',
              hintMaxLines: 3,
              alignLabelWithHint: true,
              errorText: _dicoba && _catatan.text.trim().isEmpty ? 'Catatan wajib diisi.' : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
      FilledButton(onPressed: _tahan, child: const Text('Tahan')),
    ],
  );
}
