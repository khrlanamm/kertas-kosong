import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Kotak bernomor satu soal, dipakai kisi nomor bank soal, tryout, dan pembahasan. Warna selalu ditemani [ikon] dan
/// [keterangan] (dibaca pembaca layar), jadi arti tidak dibawa warna saja.
class KotakNomor extends StatelessWidget {
  const KotakNomor({
    super.key,
    required this.nomor,
    required this.keterangan,
    this.nada,
    this.ikon,
    this.titik = false,
    this.aktif = false,
    this.redup = false,
    this.dicentang,
    this.onTap,
  });

  final int nomor;

  /// Keadaan soal dalam kata, mis. "Draf, belum dipakai".
  final String keterangan;

  /// Warna latar, garis, dan angka; null = putih dengan garis tegas.
  final Nada? nada;
  final IconData? ikon;

  /// Titik kecil di samping ikon (bank soal: sudah dipakai di tryout).
  final bool titik;

  /// Soal yang sedang dibuka: garis tepi tebal.
  final bool aktif;

  /// Tidak cocok dengan filter: tetap bisa diketuk, tetapi tanpa warna.
  final bool redup;

  /// Mode pilih: true tercentang, false belum, null bukan mode pilih.
  final bool? dicentang;
  final VoidCallback? onTap;

  /// Sisi kotak pada skala teks 1.
  static const double sisi = 44;

  /// Sisi kotak untuk skala teks layar ini. Dibatasi supaya kisi 60 nomor tetap terbaca di ponsel dengan teks besar.
  static double sisiUntuk(BuildContext context) => sisi * (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 1.5);

  @override
  Widget build(BuildContext context) {
    final ukuran = sisiUntuk(context);
    final centang = dicentang ?? false;
    final n = redup ? null : nada;
    final latar = centang ? Warna.tinta600 : (redup ? Warna.kertas : n?.latar ?? Colors.white);
    final warnaAngka = centang ? Colors.white : (redup ? Warna.teksRedup : n?.teks ?? Warna.tintaTua);
    final warnaIkon = centang ? Colors.white : (redup ? Warna.tinta300 : n?.ikon ?? Warna.tinta600);
    final garis = aktif
        ? const BorderSide(color: Warna.tinta900, width: 3)
        : BorderSide(color: centang ? Warna.tinta600 : (redup ? Warna.garis : n?.garis ?? Warna.tinta200));
    final gambar = dicentang == null ? ikon : (centang ? Icons.check : ikon);
    return Semantics(
      container: true,
      button: onTap != null,
      selected: aktif || centang,
      label: 'Soal $nomor, $keterangan${redup ? ', tidak cocok dengan filter' : ''}',
      child: Material(
        color: latar,
        shape: RoundedRectangleBorder(borderRadius: Sudut.rKecil, side: garis),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ExcludeSemantics(
            child: SizedBox.square(
              dimension: ukuran,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$nomor',
                        style: Theme.of(context).textTheme.labelLarge
                            ?.copyWith(fontWeight: aktif ? FontWeight.w800 : FontWeight.w700, height: 1.2, color: warnaAngka),
                      ),
                      if (gambar != null || titik)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (gambar != null) Icon(gambar, size: 12, color: warnaIkon),
                            if (titik)
                              Padding(
                                padding: EdgeInsets.only(left: gambar == null ? 0 : 3),
                                child: TitikPakai(warna: centang ? Colors.white : (redup ? Warna.tinta300 : Warna.tinta900)),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Titik penanda "sudah dipakai di tryout".
class TitikPakai extends StatelessWidget {
  const TitikPakai({super.key, this.warna = Warna.tinta900});

  final Color warna;

  @override
  Widget build(BuildContext context) => Container(
    width: 7,
    height: 7,
    decoration: BoxDecoration(color: warna, shape: BoxShape.circle),
  );
}

/// Kisi kotak nomor: turun baris sesuai lebar.
class KisiNomor extends StatelessWidget {
  const KisiNomor({super.key, required this.anak});

  final List<Widget> anak;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 6, runSpacing: 6, children: anak);
}

/// Satu keterangan arti ikon atau titik di kotak nomor.
class KeteranganNomor extends StatelessWidget {
  const KeteranganNomor({super.key, required this.teks, required this.tanda});

  final String teks;
  final Widget tanda;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ExcludeSemantics(child: tanda),
      const SizedBox(width: 6),
      Flexible(child: Text(teks, style: Theme.of(context).textTheme.bodySmall)),
    ],
  );
}
