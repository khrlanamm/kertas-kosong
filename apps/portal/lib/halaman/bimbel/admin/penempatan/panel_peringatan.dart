import 'package:material_ui/material_ui.dart';

import '../../../../tema.dart';
import '../../../../util/bimbel/penempatan.dart';
import '../../../../widget/spanduk.dart';

/// Daftar peringatan penempatan. Peringatan keras (server menolak) dipisah dari yang lunak (hanya saran). [ramah] mengubah
/// pesan mentah menjadi sebutan yang mudah dibaca. Peringatan lunak bisa puluhan butir (dua per kelas dan mapel saat slot
/// masih kosong), jadi awalnya dilipat: hanya judul dan jumlahnya, dengan tombol Tampilkan.
class PanelPeringatanPenempatan extends StatefulWidget {
  const PanelPeringatanPenempatan({super.key, required this.peringatan, required this.ramah});

  final List<PeringatanPenempatan> peringatan;
  final String Function(String pesan) ramah;

  @override
  State<PanelPeringatanPenempatan> createState() => _PanelPeringatanPenempatanState();
}

class _PanelPeringatanPenempatanState extends State<PanelPeringatanPenempatan> {
  bool _lunakTerbuka = false;

  @override
  Widget build(BuildContext context) {
    final peringatan = widget.peringatan;
    final ramah = widget.ramah;
    final keras = [for (final p in peringatan) if (!p.lunak) p];
    final lunak = [for (final p in peringatan) if (p.lunak) p];
    if (peringatan.isEmpty) {
      return const Spanduk(nada: Nada.sukses, ikon: Icons.check_circle_outline, pesan: 'Tidak ada peringatan. Penempatan sudah lengkap.');
    }
    Widget daftarButir(List<PeringatanPenempatan> daftar) => LayoutBuilder(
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
      );
    // Daftar bisa panjang (dua butir per kelas dan mapel): di layar lebar dipecah ke beberapa kolom supaya matriks di
    // bawahnya tidak terdorong jauh.
    Widget bagian(String judul, IconData ikon, Nada nada, List<PeringatanPenempatan> daftar, Key kunci) =>
        Spanduk(key: kunci, nada: nada, ikon: ikon, judul: judul, isi: daftarButir(daftar));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (keras.isNotEmpty)
          bagian('Harus diperbaiki sebelum disimpan (${keras.length})', Icons.error_outline, Nada.bahaya, keras, const ValueKey('peringatan-keras')),
        if (keras.isNotEmpty && lunak.isNotEmpty) const SizedBox(height: Jarak.s3),
        if (lunak.isNotEmpty)
          Spanduk(
            key: const ValueKey('peringatan-lunak'),
            nada: Nada.peringatan,
            ikon: Icons.warning_amber_rounded,
            judul: 'Perlu diperhatikan (${lunak.length}), tetap bisa disimpan',
            isi: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_lunakTerbuka) daftarButir(lunak),
                TextButton.icon(
                  key: const ValueKey('lipat-peringatan-lunak'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: Nada.peringatan.teks, padding: const EdgeInsets.symmetric(horizontal: Jarak.s2)),
                  onPressed: () => setState(() => _lunakTerbuka = !_lunakTerbuka),
                  icon: Icon(_lunakTerbuka ? Icons.expand_less : Icons.expand_more),
                  label: Text(_lunakTerbuka ? 'Sembunyikan' : 'Tampilkan ${lunak.length} peringatan'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
