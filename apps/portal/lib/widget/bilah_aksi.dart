import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Bilah aksi yang menempel di tepi bawah halaman (atau di atas, lihat [atas]): rata tanpa bayangan dengan garis tipis,
/// seperti bilah bawah lain di portal. [keterangan] tampil di kiri (mis. "Belum disimpan"), [aksi] rata kanan; bila tidak
/// muat satu baris, aksi turun ke baris berikutnya. [sibuk] menampilkan garis kemajuan di atas isi bilah.
class BilahAksi extends StatelessWidget {
  const BilahAksi({super.key, required this.aksi, this.keterangan, this.sibuk = false, this.atas = false});

  final List<Widget> aksi;
  final Widget? keterangan;
  final bool sibuk;

  /// Bilah di tepi atas: garis di bawah, tanpa SafeArea bawah.
  final bool atas;

  @override
  Widget build(BuildContext context) {
    const garis = BorderSide(color: Warna.garis);
    final isi = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sibuk) const Padding(padding: EdgeInsets.only(bottom: Jarak.s2), child: LinearProgressIndicator()),
          Wrap(
            alignment: keterangan == null ? WrapAlignment.end : WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Jarak.s3,
            runSpacing: Jarak.s2,
            children: [
              ?keterangan,
              Wrap(spacing: Jarak.s2, runSpacing: Jarak.s2, alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, children: aksi),
            ],
          ),
        ],
      ),
    );
    return Material(
      color: Theme.of(context).colorScheme.surface,
      shape: Border(top: atas ? BorderSide.none : garis, bottom: atas ? garis : BorderSide.none),
      child: atas ? isi : SafeArea(top: false, child: isi),
    );
  }
}
