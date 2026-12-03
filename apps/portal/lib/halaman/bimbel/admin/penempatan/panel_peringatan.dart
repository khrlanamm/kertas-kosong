import 'package:material_ui/material_ui.dart';

import '../../../../tema.dart';
import '../../../../util/bimbel/penempatan.dart';
import '../../../../widget/spanduk.dart';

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
      return const Spanduk(nada: Nada.sukses, ikon: Icons.check_circle_outline, pesan: 'Tidak ada peringatan. Penempatan sudah lengkap.');
    }
    Widget bagian(String judul, IconData ikon, Nada nada, List<PeringatanPenempatan> daftar, Key kunci) => Spanduk(
      key: kunci,
      nada: nada,
      ikon: ikon,
      judul: judul,
      // Daftar bisa panjang (dua butir per kelas dan mapel): di layar lebar dipecah ke beberapa kolom supaya matriks di
      // bawahnya tidak terdorong jauh.
      isi: LayoutBuilder(
        builder: (context, c) {
          final skala = MediaQuery.textScalerOf(context).scale(10) / 10;
          final kolom = skala > 1.3 ? 1 : (c.maxWidth >= 840 ? 3 : (c.maxWidth >= 520 ? 2 : 1));
          final lebar = (c.maxWidth - Jarak.s4 * (kolom - 1)) / kolom;
          return Wrap(
            spacing: Jarak.s4,
            runSpacing: 2,
            children: [
              for (final p in daftar) SizedBox(width: lebar, child: Text('• ${ramah(p.pesan)}')),
            ],
          );
        },
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (keras.isNotEmpty)
          bagian('Harus diperbaiki sebelum disimpan (${keras.length})', Icons.error_outline, Nada.bahaya, keras, const ValueKey('peringatan-keras')),
        if (keras.isNotEmpty && lunak.isNotEmpty) const SizedBox(height: Jarak.s3),
        if (lunak.isNotEmpty)
          bagian('Perlu diperhatikan (${lunak.length}), tetap bisa disimpan', Icons.warning_amber_rounded, Nada.peringatan, lunak, const ValueKey('peringatan-lunak')),
      ],
    );
  }
}
