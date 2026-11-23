import 'package:material_ui/material_ui.dart';

import '../../../widget/bilah_atas.dart';

// KERANGKA: diisi oleh agen daftar
/// Halaman daftar program. Kerangka: isinya dibuat pada tahap berikutnya, nama kelas dan konstruktor tetap.
class HalamanDaftar extends StatelessWidget {
  const HalamanDaftar({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Halaman daftar program'), actions: const [MenuAkun()]),
    body: const Center(child: Text('Halaman daftar program belum tersedia.')),
  );
}
