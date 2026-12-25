import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/bimbel/providers_kabar.dart';
import 'formulir_kabar.dart';

/// Tombol pesan penerimaan (A-183) satu program untuk pendaftar yang sudah diterima: **Tanggapi pesan penerimaan** selama
/// belum dijawab, **Lihat pesan penerimaan** sesudahnya. Tidak tampil bila program itu tidak punya pesan penerimaan aktif
/// untuk peran pemanggil, atau selama kabar masih dimuat atau gagal dimuat (popup dan halaman Kabar tetap ada).
class TombolPesanPenerimaan extends ConsumerWidget {
  const TombolPesanPenerimaan({super.key, required this.programId, this.jarakAtas = 0, this.rata = Alignment.centerLeft});

  final String programId;

  /// Jarak di atas tombol, hanya bila tombolnya tampil.
  final double jarakAtas;
  final Alignment rata;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keadaan = ref.watch(keadaanKabarProvider).value;
    final butir = keadaan?.butir.where((b) => b.kabar.penerimaan && b.kabar.programId == programId && b.kabar.berformulir).firstOrNull;
    if (butir == null) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: jarakAtas),
      child: Align(
        alignment: rata,
        child: OutlinedButton.icon(
          key: ValueKey('pesan-penerimaan-$programId'),
          onPressed: () => bukaFormulirKabar(context, butir),
          icon: Icon(butir.sudahDiisi ? Icons.mark_email_read_outlined : Icons.mark_email_unread_outlined),
          label: Text(butir.sudahDiisi ? 'Lihat pesan penerimaan' : 'Tanggapi pesan penerimaan'),
        ),
      ),
    );
  }
}
