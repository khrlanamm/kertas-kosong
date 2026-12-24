import 'package:material_ui/material_ui.dart';

import '../layanan/panggilan_lambat.dart';
import '../tema.dart';

/// Bilah kecil di tengah atas layar selama ada panggilan fungsi yang belum dijawab server ([panggilanLambat]). Tombol yang
/// menunggu hanya berputar, jadi tanpa ini halaman terlihat macet. Dipasang di `MaterialApp.router(builder:)`, di atas navigator,
/// supaya terlihat juga saat dialog terbuka; ketukan diteruskan ke yang ada di bawahnya.
class PenandaLambat extends StatelessWidget {
  const PenandaLambat({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      child,
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: ValueListenableBuilder<int>(
          valueListenable: panggilanLambat,
          builder: (context, jumlah, _) => jumlah == 0 ? const SizedBox.shrink() : const _Bilah(),
        ),
      ),
    ],
  );
}

class _Bilah extends StatelessWidget {
  const _Bilah();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: SafeArea(
      bottom: false,
      minimum: const EdgeInsets.all(Jarak.s2),
      child: Center(
        child: Semantics(
          container: true,
          liveRegion: true,
          // Material sendiri: bilah ini di luar Scaffold.
          child: Material(
            color: Nada.peringatan.latar,
            elevation: 3,
            shape: RoundedRectangleBorder(
              borderRadius: Sudut.rSedang,
              side: BorderSide(color: Nada.peringatan.garis),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s2),
              child: Text(
                'Server belum menjawab. Masih menunggu...',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Nada.peringatan.teks),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
