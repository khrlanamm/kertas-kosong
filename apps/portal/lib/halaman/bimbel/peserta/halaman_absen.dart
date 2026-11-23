import 'package:material_ui/material_ui.dart';

import '../../../widget/bilah_atas.dart';

// KERANGKA: diisi oleh agen peserta
/// Halaman absen. Kerangka: isinya dibuat pada tahap berikutnya, nama kelas dan konstruktor tetap.
class HalamanAbsen extends StatelessWidget {
  const HalamanAbsen({super.key, this.programId, this.pertemuanId, this.token});

  final String? programId;
  final String? pertemuanId;
  final String? token;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Halaman absen'), actions: const [MenuAkun()]),
    body: const Center(child: Text('Halaman absen belum tersedia.')),
  );
}
