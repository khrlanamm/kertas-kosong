import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_kabar.dart';
import 'kabar/pengelola_kabar.dart';
import 'widget_program.dart' show KepalaLangkah, programBacaSaja;

/// Langkah "Kabar" editor program (bimbel dan seminar): pengumuman dan formulir untuk anggota diterima, dengan sasaran
/// peran (dan kelas untuk bimbel), popup, dan hasil formulir.
class LangkahKabar extends ConsumerWidget {
  const LangkahKabar({super.key, required this.program});

  final ProgramBimbel program;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PengelolaKabar(
    programId: program.id,
    program: program,
    bacaSaja: programBacaSaja(program),
    kabar: ref.watch(kabarProgramAdminProvider(program.id)),
    ulangi: () => ref.invalidate(kabarProgramAdminProvider(program.id)),
    kepala: const KepalaLangkah(
      judul: 'Kabar dan formulir',
      keterangan:
          'Pengumuman untuk anggota diterima program ini. Kabar tampil di lonceng dan halaman Kabar, bisa muncul sebagai '
          'popup, dan bisa berisi formulir. Kabar baru tersimpan sebagai draf sampai diterbitkan.',
    ),
  );
}
