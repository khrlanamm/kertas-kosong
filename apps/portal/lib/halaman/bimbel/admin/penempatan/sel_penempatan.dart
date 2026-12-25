import 'package:material_ui/material_ui.dart';

import '../../../../tema.dart';
import '../../../../util/bimbel/penempatan.dart' show teksPreferensi;

/// Satu orang di sebuah sel. [cocok] null = belum diketahui (mis. data pendaftar tidak ada). [nomor] = nomor pilihan
/// mapel sel ini bagi orang itu (1 = pilihan utama), diisi bila [cocok] true.
typedef OrangSel = ({String uid, String nama, bool? cocok, int? nomor});

/// Isi sel yang belum disimpan dan juga sudah diubah orang lain (A-208), beserta pilihan admin. [padaIsianku] null: isiannya
/// tidak bisa dipertahankan.
typedef BentrokSel = ({String pesan, VoidCallback padaTerbaru, VoidCallback? padaIsianku});

/// Satu sel matriks penempatan: judul, orang yang ditempatkan, dan tombol untuk memilih atau menghapus.
/// Sel yang berbeda dari data tersimpan ditandai dengan ikon dan teks, bukan warna saja. Selama [bentrok] ada, admin memilih
/// isinya dulu; orangnya belum bisa diganti.
class SelPenempatan extends StatelessWidget {
  const SelPenempatan({
    super.key,
    required this.judul,
    required this.orang,
    required this.adaSlot,
    required this.berubah,
    required this.aktif,
    required this.padaHapus,
    this.padaPilih,
    this.bentrok,
    this.tidakSeragam = false,
    this.kunci = '',
  });

  /// Contoh: "Tentor kelas A" atau "Fasilitator".
  final String judul;
  final List<OrangSel> orang;

  /// Slot untuk sel ini ada. Bila tidak, sel hanya memberi tahu.
  final bool adaSlot;
  final bool berubah;
  final BentrokSel? bentrok;
  final bool aktif;

  /// Null: sel hanya bisa dikosongkan, tidak menerima orang baru.
  final VoidCallback? padaPilih;
  final void Function(String uid) padaHapus;

  /// Slot-slot sel fasilitator ini punya fasilitator berbeda.
  final bool tidakSeragam;

  /// Dipakai untuk kunci tombol di tes, mis. `A_pk_tentor`.
  final String kunci;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final label = orang.isEmpty ? 'Pilih' : (orang.length == 1 ? 'Ganti' : 'Tambah');
    final b = bentrok;
    final bisaUbah = aktif && b == null;
    Widget catatan(IconData ikon, String teks) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(ikon, size: 18, color: Warna.raguTeks),
        const SizedBox(width: Jarak.s1),
        Expanded(child: Text(teks, style: tema.bodySmall?.copyWith(color: Warna.raguTeks, fontWeight: FontWeight.w600))),
      ],
    );
    Widget tombolBentrok(String teks, VoidCallback tekan) =>
        OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: aktif ? tekan : null, child: Text(teks));
    return Container(
      padding: const EdgeInsets.all(Jarak.s3),
      decoration: BoxDecoration(
        borderRadius: Sudut.rSedang,
        border: Border.all(color: berubah ? Warna.raguTeks : Warna.garis, width: berubah ? 2 : 1),
        color: berubah ? Nada.peringatan.latar : Warna.tinta50,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(judul, style: tema.eyebrow.copyWith(letterSpacing: 0.4, fontSize: tema.labelMedium?.fontSize)),
          const SizedBox(height: Jarak.s2),
          if (!adaSlot)
            Text('Slot untuk sel ini belum ada.', style: tema.bodyMedium?.copyWith(color: Warna.teksRedup))
          else ...[
            if (orang.isEmpty) Text(padaPilih == null ? 'Kosong' : 'Belum diisi', style: tema.bodyMedium?.copyWith(fontStyle: FontStyle.italic, color: Warna.teksRedup)),
            for (final o in orang)
              Row(
                key: ValueKey('orang-$kunci-${o.uid}'),
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(o.nama, style: tema.titleSmall),
                        if (o.cocok != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(o.cocok! ? Icons.thumb_up_alt_outlined : Icons.info_outline, size: 14, color: (o.cocok! ? Nada.sukses : Nada.peringatan).ikon),
                              const SizedBox(width: Jarak.s1),
                              Flexible(
                                child: Text(
                                  teksPreferensi(o.cocok! ? o.nomor : null),
                                  style: tema.labelMedium?.copyWith(fontWeight: FontWeight.w600, color: (o.cocok! ? Nada.sukses : Nada.peringatan).ikon),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  if (bisaUbah)
                    IconButton(
                      key: ValueKey('hapus-$kunci-${o.uid}'),
                      tooltip: 'Hapus ${o.nama} dari $judul',
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      onPressed: () => padaHapus(o.uid),
                      icon: const Icon(Icons.close),
                    ),
                ],
              ),
            if (tidakSeragam)
              Padding(
                padding: const EdgeInsets.only(top: Jarak.s2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded, size: 16, color: Warna.raguTeks),
                    const SizedBox(width: Jarak.s1),
                    Expanded(child: Text('Fasilitator berbeda antar kelas. Memilih di sini menyeragamkannya.', style: tema.bodySmall)),
                  ],
                ),
              ),
            if (b != null) ...[
              const SizedBox(height: Jarak.s2),
              catatan(Icons.sync_problem, b.pesan),
              const SizedBox(height: Jarak.s2),
              Wrap(
                spacing: Jarak.s2,
                runSpacing: Jarak.s2,
                children: [
                  tombolBentrok('Pakai yang terbaru', b.padaTerbaru),
                  if (b.padaIsianku case final tetap?) tombolBentrok('Tetap pakai isianku', tetap),
                ],
              ),
            ] else if (berubah) ...[
              const SizedBox(height: Jarak.s2),
              catatan(Icons.edit_note, 'Belum disimpan'),
            ],
            if (bisaUbah && padaPilih != null) ...[
              const SizedBox(height: Jarak.s2),
              // excludeSemantics membuang aksi tap milik tombol, jadi aksinya dipasang lagi lewat onTap.
              Semantics(
                container: true,
                button: true,
                label: '$label orang untuk $judul',
                excludeSemantics: true,
                onTap: padaPilih,
                child: OutlinedButton.icon(
                  key: ValueKey('pilih-$kunci'),
                  onPressed: padaPilih,
                  icon: Icon(orang.isEmpty ? Icons.person_add_alt : Icons.swap_horiz),
                  label: Text(label),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
