import 'package:material_ui/material_ui.dart';

import '../../../../tema.dart';

/// Satu orang di sebuah sel. [cocok] null = belum diketahui (mis. data pendaftar tidak ada).
typedef OrangSel = ({String uid, String nama, bool? cocok});

/// Satu sel matriks penempatan: judul, orang yang ditempatkan, dan tombol untuk memilih atau menghapus.
/// Sel yang berbeda dari data tersimpan ditandai dengan ikon dan teks, bukan warna saja.
class SelPenempatan extends StatelessWidget {
  const SelPenempatan({
    super.key,
    required this.judul,
    required this.orang,
    required this.adaSlot,
    required this.berubah,
    required this.aktif,
    required this.padaPilih,
    required this.padaHapus,
    this.tidakSeragam = false,
    this.kunci = '',
  });

  /// Contoh: "Tentor kelas A" atau "Fasilitator".
  final String judul;
  final List<OrangSel> orang;

  /// Slot untuk sel ini ada. Bila tidak, sel hanya memberi tahu.
  final bool adaSlot;
  final bool berubah;
  final bool aktif;
  final VoidCallback padaPilih;
  final void Function(String uid) padaHapus;

  /// Slot-slot sel fasilitator ini punya fasilitator berbeda.
  final bool tidakSeragam;

  /// Dipakai untuk kunci tombol di tes, mis. `A_pk_tentor`.
  final String kunci;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final label = orang.isEmpty ? 'Pilih' : (orang.length == 1 ? 'Ganti' : 'Tambah');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: berubah ? Warna.raguTeks : Warna.tintaMuda, width: berubah ? 2 : 1),
        color: Colors.white,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(judul, style: tema.labelLarge?.copyWith(fontWeight: FontWeight.w700, color: Warna.tintaTua)),
          const SizedBox(height: 6),
          if (!adaSlot)
            const Text('Slot untuk sel ini belum ada.')
          else ...[
            if (orang.isEmpty) Text('Belum diisi', style: tema.bodyMedium?.copyWith(fontStyle: FontStyle.italic)),
            for (final o in orang)
              Row(
                key: ValueKey('orang-$kunci-${o.uid}'),
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(o.nama, style: const TextStyle(fontWeight: FontWeight.w600)),
                        if (o.cocok != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(o.cocok! ? Icons.thumb_up_alt_outlined : Icons.info_outline, size: 14, color: o.cocok! ? Warna.benar : Warna.raguTeks),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  o.cocok! ? 'Cocok preferensi' : 'Bukan pilihan mapel ini',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: o.cocok! ? Warna.benar : Warna.raguTeks),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  if (aktif)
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
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded, size: 16, color: Warna.raguTeks),
                    const SizedBox(width: 4),
                    Expanded(child: Text('Fasilitator berbeda antar kelas. Memilih di sini menyeragamkannya.', style: tema.bodySmall)),
                  ],
                ),
              ),
            if (berubah)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    const Icon(Icons.edit_note, size: 18, color: Warna.raguTeks),
                    const SizedBox(width: 4),
                    Expanded(child: Text('Belum disimpan', style: tema.bodySmall?.copyWith(color: Warna.raguTeks, fontWeight: FontWeight.w600))),
                  ],
                ),
              ),
            if (aktif) ...[
              const SizedBox(height: 8),
              // excludeSemantics membuang aksi tap milik tombol, jadi aksinya dipasang lagi lewat onTap.
              Semantics(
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
