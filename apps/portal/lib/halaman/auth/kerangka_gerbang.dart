import 'package:material_ui/material_ui.dart';

import '../../tema.dart';
import '../../widget/merek.dart';

/// Kerangka halaman gerbang sebelum portal terbuka (verifikasi email, lengkapi profil): tanda merek di atas lalu satu kartu
/// di tengah layar. Isinya bisa digulir bila lebih tinggi dari layar.
class KerangkaGerbang extends StatelessWidget {
  const KerangkaGerbang({super.key, required this.child, this.maks = 480});

  final Widget child;
  final double maks;

  @override
  Widget build(BuildContext context) {
    final lebar = MediaQuery.sizeOf(context).width >= 600;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: Jarak.tepi(context), vertical: Jarak.s8),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maks),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: MerekPortal(ukuran: 40)),
              const SizedBox(height: Jarak.s6),
              Card(
                child: Padding(padding: EdgeInsets.all(lebar ? Jarak.s8 : Jarak.s5), child: child),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
