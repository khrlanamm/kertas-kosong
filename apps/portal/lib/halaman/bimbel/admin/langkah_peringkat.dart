import 'package:material_ui/material_ui.dart';

import '../../../widget/umum.dart';

// KERANGKA: diisi oleh agen admin
/// Peringkat. Kerangka: isinya dibuat pada tahap berikutnya, nama kelas dan konstruktor tetap.
class LangkahPeringkat extends StatelessWidget {
  const LangkahPeringkat({super.key, required this.programId});

  final String programId;

  @override
  Widget build(BuildContext context) => ListView(
    children: const [
      Lebar(
        maks: 760,
        child: Kosong(ikon: Icons.schedule, judul: 'Tersedia pada tahap berikutnya', pesan: 'Peringkat belum tersedia.'),
      ),
    ],
  );
}
