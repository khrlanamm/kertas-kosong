import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/providers_bimbel.dart' show KonteksSaya;

// KERANGKA: diisi oleh agen peserta
/// Beranda peserta. Kerangka: isinya dibuat pada tahap berikutnya, nama kelas dan konstruktor tetap.
class BerandaPeserta extends StatelessWidget {
  const BerandaPeserta({super.key, required this.konteks});

  final KonteksSaya konteks;

  @override
  Widget build(BuildContext context) => const Center(child: Text('Beranda peserta belum tersedia.'));
}
