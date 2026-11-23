import 'package:material_ui/material_ui.dart';

import '../../../widget/bilah_atas.dart';

// KERANGKA: diisi oleh agen privasi
/// Data saya. Kerangka: isinya dibuat pada tahap berikutnya, nama kelas dan konstruktor tetap.
class HalamanDataSaya extends StatelessWidget {
  const HalamanDataSaya({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Data saya'), actions: const [MenuAkun()]),
    body: const Center(child: Text('Data saya belum tersedia.')),
  );
}
