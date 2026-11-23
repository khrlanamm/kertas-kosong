import 'package:material_ui/material_ui.dart';

import '../../../../tema.dart';

/// Konfirmasi hapus data satu pendaftar: admin harus mengetik [kata]. Isinya bisa digulir, jadi tetap muat di layar kecil
/// dan pada teks besar. Mengembalikan true bila dikonfirmasi.
Future<bool> konfirmasiHapusPendaftar(BuildContext context, {required String judul, required String isi, String kata = 'HAPUS'}) async {
  final hasil = await showDialog<bool>(
    context: context,
    builder: (_) => _DialogHapus(judul: judul, isi: isi, kata: kata),
  );
  return hasil ?? false;
}

class _DialogHapus extends StatefulWidget {
  const _DialogHapus({required this.judul, required this.isi, required this.kata});

  final String judul;
  final String isi;
  final String kata;

  @override
  State<_DialogHapus> createState() => _DialogHapusState();
}

class _DialogHapusState extends State<_DialogHapus> {
  bool _cocok = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.judul),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.isi),
        const SizedBox(height: 16),
        TextField(
          autofocus: true,
          decoration: InputDecoration(labelText: 'Ketik ${widget.kata} untuk melanjutkan'),
          onChanged: (v) => setState(() => _cocok = v.trim() == widget.kata),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: Warna.salah),
        onPressed: _cocok ? () => Navigator.pop(context, true) : null,
        child: const Text('Hapus data'),
      ),
    ],
  );
}
