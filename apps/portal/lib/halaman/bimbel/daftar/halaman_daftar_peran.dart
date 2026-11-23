import 'package:material_ui/material_ui.dart';

import '../../../widget/bilah_atas.dart';

// KERANGKA: diisi oleh agen daftar
/// Halaman daftar peran. Kerangka: isinya dibuat pada tahap berikutnya, nama kelas dan konstruktor tetap.
class HalamanDaftarPeran extends StatelessWidget {
  const HalamanDaftarPeran({super.key, required this.peran});

  final String peran;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Halaman daftar peran'), actions: const [MenuAkun()]),
    body: const Center(child: Text('Halaman daftar peran belum tersedia.')),
  );
}
