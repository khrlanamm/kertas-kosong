import 'package:material_ui/material_ui.dart';

import '../../../widget/bilah_atas.dart';

// KERANGKA: diisi oleh agen bersama
/// Halaman pertemuan. Kerangka: isinya dibuat pada tahap berikutnya, nama kelas dan konstruktor tetap.
class HalamanPertemuan extends StatelessWidget {
  const HalamanPertemuan({super.key, required this.programId, required this.pertemuanId});

  final String programId;
  final String pertemuanId;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Halaman pertemuan'), actions: const [MenuAkun()]),
    body: const Center(child: Text('Halaman pertemuan belum tersedia.')),
  );
}
