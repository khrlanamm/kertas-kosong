import 'package:material_ui/material_ui.dart';

import '../tema.dart';
import 'umum.dart' show UbinIkon;

/// Kartu satu bagian halaman: kepala (ikon, judul, keterangan, aksi), isi, dan tautan opsional di bawah. Dipakai beranda
/// peserta, data saya, dan editor program supaya semua bagian berbentuk sama.
///
/// [penekanan] menandai kartu terpenting di halaman (mis. pertemuan berikutnya): aksen tinta di tepi kiri, garis kartu lebih
/// tegas, dan latar bergradasi tinta muda. [jarakBawah] memberi jarak setelah kartu bila kartu disusun dalam `Column` tanpa jarak.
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

  /// Jarak dari tepi kartu ke isinya.
  static double jarakIsi(BuildContext context) => MediaQuery.sizeOf(context).width >= 600 ? Jarak.s5 : Jarak.s4;

  @override
  Widget build(BuildContext context) {
    final isi = Padding(
      padding: EdgeInsets.all(jarakIsi(context)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KepalaBagian(judul: judul, ikon: ikon, keterangan: keterangan, aksi: aksi, penekanan: penekanan),
          const SizedBox(height: Jarak.s3),
          child,
          if (tautan != null) ...[const SizedBox(height: Jarak.s2), Align(alignment: Alignment.centerLeft, child: tautan)],
        ],
      ),
    );
    // semanticContainer: false: tiap teks, baris, dan tombol di dalam kartu dibacakan sendiri menurut urutannya. Dengan bawaan Card,
    // semua teksnya menjadi satu kalimat panjang, dan satu-satunya baris yang bisa ditekan membungkus judul serta tautan kartunya.
    final kartu = penekanan
        ? Card(
            semanticContainer: false,
            clipBehavior: Clip.antiAlias,
            shape: const RoundedRectangleBorder(borderRadius: Sudut.rBesar, side: BorderSide(color: Warna.tinta200)),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                border: Border(left: BorderSide(color: Warna.tinta600, width: 4)),
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Warna.tinta50, Colors.white]),
              ),
              child: isi,
            ),
          )
        : Card(semanticContainer: false, child: isi);
    return jarakBawah > 0 ? Padding(padding: EdgeInsets.only(bottom: jarakBawah), child: kartu) : kartu;
  }
}

/// Baris kepala [KartuBagian]: ikon, judul, keterangan, dan aksi. Dipakai sendiri oleh bagian yang isinya dibangun sambil digulir.
class KepalaBagian extends StatelessWidget {
  const KepalaBagian({super.key, required this.judul, this.ikon, this.keterangan, this.aksi, this.penekanan = false});

  final String judul;
  final IconData? ikon;
  final String? keterangan;
  final Widget? aksi;
  final bool penekanan;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (ikon != null) ...[
          UbinIkon(ikon!, penekanan: penekanan),
          const SizedBox(width: Jarak.s3),
        ],
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: ikon != null ? 4 : 0),
            // Aksi di kanan judul bila muat; di layar sempit atau teks besar aksi turun ke bawah judul.
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Jarak.s2,
              runSpacing: Jarak.s2,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Simpul sendiri supaya judul, keterangan, dan kolom isian di dalam kartu tidak dibacakan sebagai satu label.
                    Semantics(header: true, container: true, child: Text(judul, style: tema.titleMedium)),
                    if (keterangan != null) ...[
                      const SizedBox(height: 2),
                      Semantics(container: true, child: Text(keterangan!, style: tema.bodySmall)),
                    ],
                  ],
                ),
                ?aksi,
              ],
            ),
          ),
        ),
      ],
    );
  }
}
