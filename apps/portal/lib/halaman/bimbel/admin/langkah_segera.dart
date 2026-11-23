import 'package:material_ui/material_ui.dart';

import '../../../widget/umum.dart';

/// Pengganti langkah editor yang baru dibuat pada tahap berikutnya (pendaftar, penempatan, pemantauan, peringkat).
class LangkahSegera extends StatelessWidget {
  const LangkahSegera({super.key, required this.nama});

  final String nama;

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      Lebar(
        maks: 760,
        child: Kosong(ikon: Icons.schedule, judul: 'Tersedia pada tahap berikutnya', pesan: 'Langkah $nama sedang disiapkan dan akan muncul di sini.'),
      ),
    ],
  );
}
