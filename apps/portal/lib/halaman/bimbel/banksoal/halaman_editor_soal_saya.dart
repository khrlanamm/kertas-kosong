import 'package:material_ui/material_ui.dart';

import '../../../widget/bilah_atas.dart';

// KERANGKA: diisi oleh agen banksoal
/// Editor soal. Kerangka: isinya dibuat pada tahap berikutnya, nama kelas dan konstruktor tetap.
class HalamanEditorSoalSaya extends StatelessWidget {
  const HalamanEditorSoalSaya({super.key, required this.soalId});

  final String soalId;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Editor soal'), actions: const [MenuAkun()]),
    body: const Center(child: Text('Editor soal belum tersedia.')),
  );
}
