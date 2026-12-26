import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Spanduk pesan di dalam halaman: info, sukses, peringatan, bahaya, atau sorot. Satu gaya untuk semua pemberitahuan,
/// peringatan, dan catatan. [pesan] tampil sebagai `Text` biasa; [isi] untuk tambahan yang lebih kaya di bawahnya dan
/// [aksi] untuk tombol.
class Spanduk extends StatelessWidget {
  const Spanduk({
    super.key,
    this.pesan,
    this.bacaanPesan,
    this.nada = Nada.info,
    this.ikon,
    this.judul,
    this.isi,
    this.aksi,
    this.umumkan = false,
    this.labelIkon,
  }) : assert(pesan != null || isi != null || judul != null);

  final String? pesan;

  /// Yang dibacakan pembaca layar sebagai ganti [pesan], untuk [umumkan] yang isinya berganti tiap detik: setiap perubahan label
  /// diumumkan lagi.
  final String? bacaanPesan;
  final Nada nada;

  /// Ikon di kiri; bawaannya ikon nada.
  final IconData? ikon;
  final String? judul;
  final Widget? isi;
  final Widget? aksi;

  /// Diumumkan pembaca layar saat muncul (galat yang muncul setelah tombol ditekan).
  final bool umumkan;

  /// Label ikon untuk pembaca layar (mis. "Pemberitahuan"); tanpa label ikonnya disembunyikan.
  final String? labelIkon;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final ikonnya = Icon(ikon ?? nada.ikonBawaan, size: 22, color: nada.ikon, semanticLabel: labelIkon);
    return Semantics(
      container: true,
      liveRegion: umumkan,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: nada.latar,
          borderRadius: Sudut.rSedang,
          border: Border.all(color: nada.garis),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s3, Jarak.s4, Jarak.s3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: labelIkon == null ? ExcludeSemantics(child: ikonnya) : ikonnya,
              ),
              const SizedBox(width: Jarak.s3),
              Expanded(
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: nada.teks),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (judul != null) Text(judul!, style: tema.titleSmall?.copyWith(color: nada.teks)),
                      if (judul != null && pesan != null) const SizedBox(height: 2),
                      if (pesan != null) Text(pesan!, semanticsLabel: bacaanPesan, style: tema.bodyMedium?.copyWith(color: nada.teks)),
                      if (isi != null) ...[if (judul != null || pesan != null) const SizedBox(height: Jarak.s2), isi!],
                      if (aksi != null) ...[const SizedBox(height: Jarak.s2), aksi!],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
