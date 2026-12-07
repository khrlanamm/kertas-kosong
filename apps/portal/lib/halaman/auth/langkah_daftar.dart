import 'package:material_ui/material_ui.dart';

import '../../rute_bimbel/tujuan_daftar.dart';
import '../../tema.dart';

/// Penunjuk langkah di halaman gerbang bagi orang yang datang lewat tautan pendaftaran: buat akun, lengkapi profil, lalu
/// formulirnya.
class LangkahDaftar extends StatelessWidget {
  const LangkahDaftar({super.key, required this.tujuan, required this.langkah});

  final TujuanDaftar tujuan;

  /// Langkah yang sedang dijalani: 1 buat akun (termasuk verifikasi email), 2 lengkapi profil.
  final int langkah;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final nama = ['Buat akun', 'Lengkapi profil', tujuan.langkahAkhir];
    return Semantics(
      container: true,
      label: '${tujuan.judul}. Langkah $langkah dari ${nama.length}: ${nama[langkah - 1]}.',
      excludeSemantics: true,
      child: Container(
        key: const ValueKey('langkah-daftar'),
        padding: const EdgeInsets.all(Jarak.s4),
        decoration: BoxDecoration(color: Warna.tinta50, border: Border.all(color: Warna.tinta200), borderRadius: Sudut.rSedang),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tujuan.judul, style: tema.titleMedium),
            for (var i = 0; i < nama.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: Jarak.s2),
                child: Row(
                  children: [
                    Icon(
                      i + 1 < langkah ? Icons.check_circle : (i + 1 == langkah ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                      size: 20,
                      color: i + 1 <= langkah ? Warna.tinta700 : Warna.tinta400,
                    ),
                    const SizedBox(width: Jarak.s2),
                    Expanded(
                      child: Text(
                        '${i + 1}. ${nama[i]}',
                        style: tema.bodyMedium?.copyWith(
                          color: i + 1 == langkah ? Warna.tinta900 : Warna.teksRedup,
                          fontWeight: i + 1 == langkah ? FontWeight.w700 : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
