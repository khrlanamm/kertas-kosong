import 'package:material_ui/material_ui.dart';

import '../tema.dart';
import 'latar.dart';

/// Kartu satu bagian halaman: kepala (ikon, judul, keterangan, aksi), isi, dan tautan opsional di bawah. Dipakai beranda
/// peserta, data saya, dan editor program supaya semua bagian berbentuk sama.
///
/// [penekanan] menandai kartu terpenting di halaman (mis. pertemuan berikutnya): aksen tinta di tepi kiri dan latar bergaris
/// buku. [jarakBawah] memberi jarak setelah kartu bila kartu disusun dalam `Column` tanpa jarak.
class KartuBagian extends StatelessWidget {
  const KartuBagian({
    super.key,
    required this.judul,
    required this.child,
    this.ikon,
    this.keterangan,
    this.tautan,
    this.aksi,
    this.jarakBawah = 0,
    this.penekanan = false,
  });

  final String judul;
  final Widget child;
  final IconData? ikon;
  final String? keterangan;

  /// Tombol tautan di bawah isi (mis. "Lihat peringkat").
  final Widget? tautan;

  /// Widget di kanan judul (mis. label status atau tombol kecil).
  final Widget? aksi;
  final double jarakBawah;
  final bool penekanan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final lebar = MediaQuery.sizeOf(context).width >= 600;
    final kepala = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (ikon != null) ...[
          ExcludeSemantics(
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: penekanan ? Warna.tinta600 : Warna.tinta100, borderRadius: Sudut.rKecil),
              alignment: Alignment.center,
              child: Icon(ikon, size: 18, color: penekanan ? Colors.white : Warna.tinta700),
            ),
          ),
          const SizedBox(width: Jarak.s3),
        ],
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: ikon != null ? 4 : 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(judul, style: tema.titleMedium)),
                if (keterangan != null) ...[const SizedBox(height: 2), Text(keterangan!, style: tema.bodySmall)],
              ],
            ),
          ),
        ),
        if (aksi != null) ...[const SizedBox(width: Jarak.s2), aksi!],
      ],
    );
    final isi = Padding(
      padding: EdgeInsets.all(lebar ? Jarak.s5 : Jarak.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          kepala,
          const SizedBox(height: Jarak.s3),
          child,
          if (tautan != null) ...[const SizedBox(height: Jarak.s2), Align(alignment: Alignment.centerLeft, child: tautan)],
        ],
      ),
    );
    final kartu = penekanan
        ? Card(
            clipBehavior: Clip.antiAlias,
            shape: const RoundedRectangleBorder(borderRadius: Sudut.rBesar, side: BorderSide(color: Warna.tinta200)),
            child: DecoratedBox(
              decoration: const BoxDecoration(border: Border(left: BorderSide(color: Warna.tinta600, width: 4))),
              child: LatarGarisBuku(warna: Warna.tinta200.withValues(alpha: 0.4), child: isi),
            ),
          )
        : Card(child: isi);
    return jarakBawah > 0 ? Padding(padding: EdgeInsets.only(bottom: jarakBawah), child: kartu) : kartu;
  }
}
