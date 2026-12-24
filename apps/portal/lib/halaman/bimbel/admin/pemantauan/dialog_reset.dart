import 'package:material_ui/material_ui.dart';

import '../../../../tema.dart';
import '../../../../widget/umum.dart' show batasDialog;

/// Dialog "Reset kunci percobaan" satu pertemuan. Mengembalikan null bila dibatalkan; selain itu uid peserta yang diisi
/// (teks kosong berarti semua peserta di pertemuan itu).
Future<String?> tampilkanDialogReset(BuildContext context, {required String namaPertemuan}) =>
    showDialog<String>(context: context, builder: (_) => _DialogReset(namaPertemuan: namaPertemuan));

class _DialogReset extends StatefulWidget {
  const _DialogReset({required this.namaPertemuan});

  final String namaPertemuan;

  @override
  State<_DialogReset> createState() => _DialogResetState();
}

class _DialogResetState extends State<_DialogReset> {
  final TextEditingController _uid = TextEditingController();

  @override
  void dispose() {
    _uid.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    constraints: batasDialog,
    title: const Text('Reset kunci percobaan'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${widget.namaPertemuan}\n\nPeserta yang terkunci karena terlalu banyak salah memasukkan kode bisa mencoba lagi. '
          'Kosongkan kolom di bawah untuk mereset semua peserta, atau isi ID satu peserta saja.',
        ),
        const SizedBox(height: Jarak.s4),
        TextField(
          controller: _uid,
          autocorrect: false,
          decoration: const InputDecoration(labelText: 'ID peserta (boleh kosong)', helperText: 'Kosong = semua peserta'),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
      FilledButton(onPressed: () => Navigator.pop(context, _uid.text.trim()), child: const Text('Reset kunci')),
    ],
  );
}
