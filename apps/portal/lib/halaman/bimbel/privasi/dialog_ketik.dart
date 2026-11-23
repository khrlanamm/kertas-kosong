import 'package:material_ui/material_ui.dart';

import '../../../tema.dart';

/// Konfirmasi tindakan yang tidak bisa dibatalkan: pengguna harus mengetik [kata] persis (spasi di tepi diabaikan).
///
/// Serupa `konfirmasiKetik` di widget/umum.dart, tetapi isinya bisa digulir dan kata yang harus diketik ditampilkan
/// sebagai teks tersendiri. Dengan begitu dialog tetap muat di layar kecil dengan teks besar, dan nama program yang
/// panjang tidak terpotong di label kolom isian.
Future<bool> konfirmasiKetikGulir(
  BuildContext context, {
  required String judul,
  required String isi,
  required String ya,
  required String kata,
}) async {
  final hasil = await showDialog<bool>(
    context: context,
    builder: (_) => _DialogKetikGulir(judul: judul, isi: isi, ya: ya, kata: kata.trim()),
  );
  return hasil ?? false;
}

class _DialogKetikGulir extends StatefulWidget {
  const _DialogKetikGulir({required this.judul, required this.isi, required this.ya, required this.kata});

  final String judul;
  final String isi;
  final String ya;
  final String kata;

  @override
  State<_DialogKetikGulir> createState() => _DialogKetikGulirState();
}

class _DialogKetikGulirState extends State<_DialogKetikGulir> {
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
        const Text('Untuk melanjutkan, ketik persis:'),
        const SizedBox(height: 4),
        SelectableText(widget.kata, style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.tintaTua)),
        const SizedBox(height: 12),
        TextField(
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Ketik di sini'),
          onChanged: (v) => setState(() => _cocok = v.trim() == widget.kata),
        ),
      ],
    ),
    actions: [
      TextButton(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Batal'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: Warna.salah, minimumSize: const Size(48, 48)),
        onPressed: _cocok ? () => Navigator.pop(context, true) : null,
        child: Text(widget.ya),
      ),
    ],
  );
}
