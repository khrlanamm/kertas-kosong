import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Bilah di atas satu soal: letaknya di antara soal lain, tombol soal sebelumnya dan berikutnya, dan (bila [bukaPanel] tidak
/// null) tombol yang membuka semua nomor. Dipakai halaman tinjau bank soal dan editor soal tryout.
class BilahNomor extends StatelessWidget {
  const BilahNomor({
    super.key,
    required this.letak,
    required this.letakPendek,
    this.keterangan,
    required this.sebelumnya,
    required this.berikutnya,
    this.bukaPanel,
  });

  /// Mis. "Penalaran Umum, nomor 5 dari 60"; [letakPendek] untuk ponsel, mis. "PU 5 dari 60".
  final String letak;
  final String letakPendek;

  /// Baris kecil di bawah letak, mis. filter yang berlaku.
  final String? keterangan;

  /// Null = tidak ada soal ke arah itu, atau halaman sedang menyimpan.
  final VoidCallback? sebelumnya;
  final VoidCallback? berikutnya;
  final VoidCallback? bukaPanel;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Material(
      color: tema.colorScheme.surface,
      shape: const Border(bottom: BorderSide(color: Warna.garis)),
      child: LayoutBuilder(
        builder: (context, c) {
          // Teks besar butuh ruang lebih: batasnya ikut membesar supaya letak soal tidak terhimpit tombol berlabel.
          final lega = c.maxWidth >= 640 * MediaQuery.textScalerOf(context).scale(14) / 14;
          final rata = lega ? TextAlign.start : TextAlign.center;
          final teks = Column(
            crossAxisAlignment: lega ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(lega ? letak : letakPendek, textAlign: rata, style: tema.textTheme.titleSmall),
              if (keterangan != null) Text(keterangan!, textAlign: rata, style: tema.textTheme.bodySmall),
            ],
          );
          final tengah = bukaPanel == null
              ? teks
              : TextButton.icon(
                  key: const ValueKey('buka-panel-nomor'),
                  onPressed: bukaPanel,
                  icon: const Icon(Icons.grid_view, semanticLabel: 'Semua nomor'),
                  label: teks,
                );
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: lega ? Jarak.s4 : Jarak.s1, vertical: Jarak.s1),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  if (!lega) IconButton(tooltip: 'Soal sebelumnya', onPressed: sebelumnya, icon: const Icon(Icons.chevron_left)),
                  Expanded(
                    child: lega ? Align(alignment: Alignment.centerLeft, child: tengah) : Center(child: tengah),
                  ),
                  if (lega) ...[
                    TextButton.icon(onPressed: sebelumnya, icon: const Icon(Icons.chevron_left), label: const Text('Sebelumnya')),
                    TextButton.icon(
                      onPressed: berikutnya,
                      iconAlignment: IconAlignment.end,
                      icon: const Icon(Icons.chevron_right),
                      label: const Text('Berikutnya'),
                    ),
                  ] else
                    IconButton(tooltip: 'Soal berikutnya', onPressed: berikutnya, icon: const Icon(Icons.chevron_right)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
