import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Kepala halaman: eyebrow opsional (teks kecil berhuruf kapital), judul halaman, keterangan, dan deretan aksi. Satu gaya
/// untuk beranda semua peran dan halaman tanpa bilah atas. Judulnya ditandai sebagai judul untuk pembaca layar.
class KepalaHalaman extends StatelessWidget {
  const KepalaHalaman({
    super.key,
    required this.judul,
    this.keterangan,
    this.eyebrow,
    this.aksi = const [],
    this.jarakBawah = Jarak.s5,
    this.ringkas = false,
  });

  final String judul;
  final String? keterangan;

  /// Teks kecil di atas judul; tulis sudah dalam huruf kapital bila diinginkan.
  final String? eyebrow;
  final List<Widget> aksi;
  final double jarakBawah;

  /// Kepala bagian di dalam halaman yang sudah punya judul (mis. langkah editor di bawah judul program): judul lebih kecil.
  final bool ringkas;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: jarakBawah),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (eyebrow != null) ...[Text(eyebrow!, style: tema.eyebrow), const SizedBox(height: Jarak.s1)],
          Semantics(header: true, child: Text(judul, style: ringkas ? tema.titleLarge : tema.headlineSmall)),
          if (keterangan != null) ...[
            const SizedBox(height: Jarak.s1),
            Text(keterangan!, style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
          ],
          if (aksi.isNotEmpty) ...[
            const SizedBox(height: Jarak.s3),
            Wrap(spacing: Jarak.s2, runSpacing: Jarak.s2, children: aksi),
          ],
        ],
      ),
    );
  }
}
