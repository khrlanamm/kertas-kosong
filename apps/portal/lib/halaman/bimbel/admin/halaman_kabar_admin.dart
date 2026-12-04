import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/providers_kabar.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/kepala_halaman.dart';
import 'kabar/pengelola_kabar.dart';

/// Kabar umum (`/admin/kabar`): info untuk semua akun portal yang berprofil, tanpa sasaran dan tanpa formulir. Kabar
/// program diatur di langkah Kabar editor program.
class HalamanKabarAdmin extends ConsumerWidget {
  const HalamanKabarAdmin({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Kabar'), actions: const [MenuAkun()]),
    body: PengelolaKabar(
      programId: null,
      kabar: ref.watch(kabarAdminProvider),
      ulangi: () => ref.invalidate(kabarAdminProvider),
      kepala: const KepalaHalaman(
        judul: 'Kabar umum',
        keterangan: 'Info untuk semua akun portal, misalnya jadwal libur atau pemeliharaan. Kabar untuk satu program dibuat di langkah Kabar editor program.',
        ringkas: true,
      ),
    ),
  );
}
