import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Panel kesiapan program di atas editor. `padaLangkah` dipanggil dengan nama langkah editor (`info`, `struktur`,
/// `pendaftaran`, `pendaftar`, `penempatan`, `jadwal`, `poin`) saat admin menekan tombol "perbaiki".
/// Kerangka: isinya ditulis di gelombang antarmuka M2.
class PanelKesiapan extends ConsumerWidget {
  const PanelKesiapan({super.key, required this.programId, required this.padaLangkah});

  final String programId;
  final void Function(String langkah) padaLangkah;

  @override
  Widget build(BuildContext context, WidgetRef ref) => const SizedBox.shrink();
}
