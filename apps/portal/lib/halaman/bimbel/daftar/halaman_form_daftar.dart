import 'package:material_ui/material_ui.dart';

import '../../../widget/bilah_atas.dart';

// KERANGKA: diisi oleh agen daftar
/// Formulir pendaftaran. Kerangka: isinya dibuat pada tahap berikutnya, nama kelas dan konstruktor tetap.
class HalamanFormDaftar extends StatelessWidget {
  const HalamanFormDaftar({super.key, required this.programId, required this.peran});

  final String programId;
  final String peran;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Formulir pendaftaran'), actions: const [MenuAkun()]),
    body: const Center(child: Text('Formulir pendaftaran belum tersedia.')),
  );
}
