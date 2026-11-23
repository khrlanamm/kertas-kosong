import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/providers_bimbel.dart' show KonteksSaya;

// KERANGKA: diisi oleh agen tentor
/// Beranda tentor. Kerangka: isinya dibuat pada tahap berikutnya, nama kelas dan konstruktor tetap.
class BerandaTentor extends StatelessWidget {
  const BerandaTentor({super.key, required this.konteks});

  final KonteksSaya konteks;

  @override
  Widget build(BuildContext context) => const Center(child: Text('Beranda tentor belum tersedia.'));
}
