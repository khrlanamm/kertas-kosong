import 'package:material_ui/material_ui.dart';

import '../../../widget/bilah_atas.dart';

// KERANGKA: diisi oleh agen fasilitator
/// Layar QR absen. Kerangka: isinya dibuat pada tahap berikutnya, nama kelas dan konstruktor tetap.
class HalamanQrAbsen extends StatelessWidget {
  const HalamanQrAbsen({super.key, required this.programId, required this.pertemuanId});

  final String programId;
  final String pertemuanId;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Layar QR absen'), actions: const [MenuAkun()]),
    body: const Center(child: Text('Layar QR absen belum tersedia.')),
  );
}
