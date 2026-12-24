import 'package:material_ui/material_ui.dart';

import '../../../tema.dart';
import '../../../widget/umum.dart' show KolomKetikKonfirmasi, batasDialog, ketikanCocok;

/// Konfirmasi tindakan yang tidak bisa dibatalkan: pengguna harus mengetik [kata] (huruf besar atau kecil sama saja,
/// spasi di tepi diabaikan).
///
/// Serupa `konfirmasiKetik` di widget/umum.dart, tetapi isinya bisa digulir dan kata yang harus diketik ditampilkan
/// sebagai kalimat petunjuk tersendiri. Dengan begitu dialog tetap muat di layar kecil dengan teks besar, dan kata yang
/// panjang tidak terpotong di label kolom isian. Pemakai di Data saya memakai kata pendek tetap (KELUAR, HAPUS).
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
        // Bukan SelectableText: kata ini harus diketik, dan di web teks yang bisa dipilih tidak terbaca pembaca layar.
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Ketik '),
              TextSpan(
                text: widget.kata,
                style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.tintaTua),
              ),
              const TextSpan(text: ' untuk melanjutkan.'),
            ],
          ),
        ),
        const SizedBox(height: Jarak.s3),
        KolomKetikKonfirmasi(kata: widget.kata, ketikan: _ketikan, label: 'Ketik di sini', padaUbah: (v) => setState(() => _ketikan = v)),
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
        onPressed: ketikanCocok(_ketikan, widget.kata) ? () => Navigator.pop(context, true) : null,
        child: Text(widget.ya),
      ),
    ],
  );
}
