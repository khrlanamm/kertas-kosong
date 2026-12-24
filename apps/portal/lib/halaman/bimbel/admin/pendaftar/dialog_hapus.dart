import 'package:material_ui/material_ui.dart';

import '../../../../tema.dart';
import '../../../../widget/umum.dart' show KolomKetikKonfirmasi, batasDialog, ketikanCocok;

/// Konfirmasi hapus data satu pendaftar: admin harus mengetik [kata] (huruf besar atau kecil sama saja). Isinya bisa
/// digulir, jadi tetap muat di layar kecil dan pada teks besar. Mengembalikan true bila dikonfirmasi.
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
  String _ketikan = '';

  @override
  Widget build(BuildContext context) => AlertDialog(
    constraints: batasDialog,
    scrollable: true,
    title: Text(widget.judul),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.isi),
        const SizedBox(height: Jarak.s4),
        KolomKetikKonfirmasi(kata: widget.kata, ketikan: _ketikan, padaUbah: (v) => setState(() => _ketikan = v)),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: Warna.salah),
        onPressed: ketikanCocok(_ketikan, widget.kata) ? () => Navigator.pop(context, true) : null,
        child: const Text('Hapus data'),
      ),
    ],
  );
}
