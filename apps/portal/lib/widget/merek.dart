import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Merek Komunitas Kertas Kosong: tanda kertas transparan dan, bila diminta, nama dua baris. Meniru
/// apps/web/src/components/Brand.astro supaya portal dan situs terasa satu keluarga.
class MerekPortal extends StatelessWidget {
  const MerekPortal({super.key, this.ukuran = 40, this.tampilTeks = true, this.terang = false});

  /// Tinggi tanda kertas dalam piksel logis; ukuran nama ikut menyesuaikan.
  final double ukuran;

  /// Tampilkan nama "Komunitas Kertas Kosong" di samping tanda.
  final bool tampilTeks;

  /// Warna terang untuk latar gelap.
  final bool terang;

  @override
  Widget build(BuildContext context) {
    final tanda = Image.asset(
      'assets/kertas.png',
      height: ukuran,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
    final teks = Theme.of(context).textTheme;
    final isi = !tampilTeks
        ? tanda
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              tanda,
              SizedBox(width: ukuran * 0.25),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'KOMUNITAS',
                      style: teks.labelSmall?.copyWith(
                        fontSize: ukuran >= 48 ? 11 : 10,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2,
                        color: terang ? Warna.tintaMuda : Warna.tinta,
                      ),
                    ),
                    Text(
                      'Kertas Kosong',
                      style: teks.titleMedium?.copyWith(
                        fontSize: (ukuran * 0.45).clamp(16, 24).toDouble(),
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        color: terang ? Colors.white : Warna.tintaTua,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
    return Semantics(
      label: 'Komunitas Kertas Kosong',
      image: true,
      child: ExcludeSemantics(child: isi),
    );
  }
}
