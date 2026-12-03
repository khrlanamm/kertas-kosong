import 'package:material_ui/material_ui.dart';

import '../tema.dart';
import '../widget/merek.dart';

/// Tampil di `/` dan `/memuat` selama akun, profil, dan konteks dibaca. Meneruskan tahap terakhir layar muat HTML
/// (web/muat.js, "Memeriksa akunmu") supaya peralihannya tidak terasa sebagai layar baru.
class HalamanMemuat extends StatelessWidget {
  const HalamanMemuat({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Warna.kertas,
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MerekPortal(ukuran: 56),
            const SizedBox(height: 32),
            const SizedBox(
              width: 200,
              child: LinearProgressIndicator(
                minHeight: 6,
                borderRadius: BorderRadius.all(Radius.circular(3)),
                backgroundColor: Warna.tintaMuda,
                color: Warna.tinta,
                semanticsLabel: 'Memeriksa akunmu',
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Memeriksa akunmu...',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: Warna.tintaTua),
            ),
          ],
        ),
      ),
    ),
  );
}
