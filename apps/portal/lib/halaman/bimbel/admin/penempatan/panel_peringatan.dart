import 'package:material_ui/material_ui.dart';

import '../../../../tema.dart';
import '../../../../util/bimbel/penempatan.dart';

/// Daftar peringatan penempatan. Peringatan keras (server menolak) dipisah dari yang lunak (hanya saran). [ramah] mengubah
/// pesan mentah menjadi sebutan yang mudah dibaca.
class PanelPeringatanPenempatan extends StatelessWidget {
  const PanelPeringatanPenempatan({super.key, required this.peringatan, required this.ramah});

  final List<PeringatanPenempatan> peringatan;
  final String Function(String pesan) ramah;

  @override
  Widget build(BuildContext context) {
    final keras = [for (final p in peringatan) if (!p.lunak) p];
    final lunak = [for (final p in peringatan) if (p.lunak) p];
    if (peringatan.isEmpty) {
      return const Row(
        children: [
          Icon(Icons.check_circle_outline, color: Warna.benar),
          SizedBox(width: 8),
          Expanded(child: Text('Tidak ada peringatan. Penempatan sudah lengkap.')),
        ],
      );
    }
    Widget bagian(String judul, IconData ikon, Color warna, List<PeringatanPenempatan> daftar, Key kunci) => Column(
      key: kunci,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(ikon, color: warna),
            const SizedBox(width: 8),
            Expanded(child: Text(judul, style: TextStyle(fontWeight: FontWeight.w700, color: warna))),
          ],
        ),
        const SizedBox(height: 6),
        for (final p in daftar)
          Padding(
            padding: const EdgeInsets.only(left: 32, bottom: 4),
            child: Text('• ${ramah(p.pesan)}'),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (keras.isNotEmpty)
          bagian('Harus diperbaiki sebelum disimpan (${keras.length})', Icons.error_outline, Warna.salah, keras, const ValueKey('peringatan-keras')),
        if (keras.isNotEmpty && lunak.isNotEmpty) const SizedBox(height: 12),
        if (lunak.isNotEmpty)
          bagian('Perlu diperhatikan (${lunak.length}), tetap bisa disimpan', Icons.warning_amber_rounded, Warna.raguTeks, lunak, const ValueKey('peringatan-lunak')),
      ],
    );
  }
}
