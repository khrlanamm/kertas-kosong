import 'package:material_ui/material_ui.dart';

import '../../../widget/bilah_atas.dart';

// KERANGKA: diisi oleh agen daftar
/// Halaman program. Kerangka: isinya dibuat pada tahap berikutnya, nama kelas dan konstruktor tetap.
class HalamanProgram extends StatelessWidget {
  const HalamanProgram({super.key, required this.programId});

  final String programId;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Halaman program'), actions: const [MenuAkun()]),
    body: const Center(child: Text('Halaman program belum tersedia.')),
  );
}
