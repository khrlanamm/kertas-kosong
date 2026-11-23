import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Langkah "Jadwal" editor program (grid fase x mapel x kelas). Kerangka: isinya ditulis di gelombang antarmuka M2.
class LangkahJadwal extends ConsumerWidget {
  const LangkahJadwal({super.key, required this.programId});

  final String programId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => const Center(child: Text('Jadwal belum tersedia.'));
}
