import 'dart:math' as math;

import 'package:go_router/go_router.dart';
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

  /// Perbandingan lebar dan tinggi berkas `assets/kertas.png` (544 x 270). Lebar tanda ditetapkan supaya merek tidak bergeser
  /// saat gambar selesai dimuat.
  static const double _rasioTanda = 544 / 270;

  static TextStyle? _gayaAtas(TextTheme teks, double ukuran, bool terang) => teks.labelSmall?.copyWith(
    fontSize: ukuran >= 48 ? 11 : 10,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: 2,
    color: terang ? Warna.tintaMuda : Warna.tinta,
  );

  static TextStyle? _gayaNama(TextTheme teks, double ukuran, bool terang) => teks.titleMedium?.copyWith(
    fontSize: (ukuran * 0.45).clamp(16, 24).toDouble(),
    height: 1.15,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.2,
    color: terang ? Colors.white : Warna.tintaTua,
  );

  /// Lebar merek tanpa dipotong pada [context] (tema dan skala teksnya), untuk memutuskan sebelum membangun apakah nama
  /// muat di samping isi lain.
  static double lebarAlami(BuildContext context, {double ukuran = 40, bool tampilTeks = true}) {
    final lebarTanda = ukuran * _rasioTanda;
    if (!tampilTeks) return lebarTanda;
    final teks = Theme.of(context).textTheme;
    final dasar = DefaultTextStyle.of(context).style;
    final skala = MediaQuery.textScalerOf(context);
    double ukur(String isi, TextStyle? gaya) {
      final p = TextPainter(
        text: TextSpan(text: isi, style: dasar.merge(gaya)),
        textDirection: TextDirection.ltr,
        textScaler: skala,
        maxLines: 1,
      )..layout();
      final lebar = p.width;
      p.dispose();
      return lebar;
    }

    final lebarNama = math.max(ukur('KOMUNITAS', _gayaAtas(teks, ukuran, false)), ukur('Kertas Kosong', _gayaNama(teks, ukuran, false)));
    // Satu piksel cadangan untuk pembulatan glyph.
    return lebarTanda + ukuran * 0.25 + lebarNama + 1;
  }

  @override
  Widget build(BuildContext context) {
    final tanda = Image.asset(
      'assets/kertas.png',
      height: ukuran,
      width: ukuran * _rasioTanda,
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
                    Text('KOMUNITAS', style: _gayaAtas(teks, ukuran, terang)),
                    Text('Kertas Kosong', style: _gayaNama(teks, ukuran, terang)),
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

/// Merek yang bisa diketuk, seperti logo di kiri atas situs: membuka rute [tujuan] di portal, atau menjalankan [padaKetuk]
/// (misalnya membuka situs di tab baru). Sasaran sentuh minimal 48 dp, sudut membulat saat disorot, dan dibacakan sebagai
/// satu tautan.
class MerekTautan extends StatelessWidget {
  const MerekTautan({
    super.key,
    this.tujuan,
    this.padaKetuk,
    this.ukuran = 32,
    this.ringkas = false,
    this.keterangan = 'Ke beranda',
    this.labelSemantik = 'Komunitas Kertas Kosong, ke beranda',
  }) : assert(tujuan != null || padaKetuk != null, 'MerekTautan butuh tujuan atau padaKetuk');

  /// Rute portal yang dibuka dengan `context.go`.
  final String? tujuan;

  /// Aksi pengganti [tujuan].
  final VoidCallback? padaKetuk;

  /// Tinggi tanda kertas.
  final double ukuran;

  /// Hanya tanda kertas, tanpa nama (layar sempit atau teks diperbesar).
  final bool ringkas;

  /// Teks tooltip.
  final String keterangan;

  /// Label tautan untuk pembaca layar.
  final String labelSemantik;

  /// Bantalan mendatar di dalam area ketuk.
  static const double _bantalan = Jarak.s2;

  /// Lebar merek ini termasuk bantalan, tanpa dipotong (lihat [MerekPortal.lebarAlami]).
  static double lebarAlami(BuildContext context, {double ukuran = 32, bool ringkas = false}) =>
      math.max(48, MerekPortal.lebarAlami(context, ukuran: ukuran, tampilTeks: !ringkas) + 2 * _bantalan);

  @override
  Widget build(BuildContext context) {
    void ketuk() {
      final aksi = padaKetuk;
      if (aksi != null) {
        aksi();
      } else {
        context.go(tujuan!);
      }
    }

    return Semantics(
      container: true,
      link: true,
      label: labelSemantik,
      child: InkWell(
        onTap: ketuk,
        borderRadius: Sudut.rKecil,
        // Tooltip di dalam: isinya sudah termasuk label, jadi tidak dibacakan dua kali.
        child: ExcludeSemantics(
          child: Tooltip(
            message: keterangan,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: _bantalan, vertical: Jarak.s1),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: MerekPortal(ukuran: ukuran, tampilTeks: !ringkas),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
