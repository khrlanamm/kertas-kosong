import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/bimbel/providers_kabar.dart';
import '../data/providers.dart' show penggunaProvider;
import '../rute_bimbel/rute_path.dart';

/// Lonceng kabar di bilah atas: membuka halaman Kabar dan menampilkan jumlah kabar baru. Hanya tampil untuk akun berprofil
/// setelah kabarnya termuat; selama memuat atau gagal tidak ada apa pun, jadi bilah atas tidak berkedip.
class LoncengKabar extends ConsumerWidget {
  const LoncengKabar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final adaProfil = ref.watch(penggunaProvider.select((a) => a.value != null));
    if (!adaProfil) return const SizedBox.shrink();
    final keadaan = ref.watch(keadaanKabarProvider).value;
    if (keadaan == null) return const SizedBox.shrink();
    final n = keadaan.belumDibaca;
    return IconButton(
      key: const ValueKey('lonceng-kabar'),
      tooltip: n == 0 ? 'Kabar' : 'Kabar, $n baru',
      onPressed: () {
        final router = GoRouter.maybeOf(context);
        if (router == null || router.routerDelegate.currentConfiguration.uri.path == Rute.kabar) return;
        router.push(Rute.kabar);
      },
      icon: Badge(
        isLabelVisible: n > 0,
        label: Text(n > 99 ? '99+' : '$n'),
        child: Icon(n > 0 ? Icons.notifications_active_outlined : Icons.notifications_none),
      ),
    );
  }
}
