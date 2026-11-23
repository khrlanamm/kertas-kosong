import 'package:material_ui/material_ui.dart';

import '../../../widget/umum.dart';

// KERANGKA: diisi oleh agen admin
/// Penempatan. Kerangka: isinya dibuat pada tahap berikutnya, nama kelas dan konstruktor tetap.
class LangkahPenempatan extends StatelessWidget {
  const LangkahPenempatan({super.key, required this.programId});

  final String programId;

  @override
  Widget build(BuildContext context) => ListView(
    children: const [
      Lebar(
        maks: 760,
        child: Kosong(ikon: Icons.schedule, judul: 'Tersedia pada tahap berikutnya', pesan: 'Penempatan belum tersedia.'),
      ),
    ],
  );
}
