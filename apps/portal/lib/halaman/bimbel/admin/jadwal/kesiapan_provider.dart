import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../util/bimbel/kesiapan_ui.dart';

/// Kesiapan satu program dari `kelolaProgram.kesiapan`, sudah diterjemahkan untuk tampilan. Memuat ulang otomatis
/// saat program berubah (token `diperbarui`) atau jadwal/pertemuan berubah (id, mulai, selesai); bisa dimuat ulang
/// dengan `ref.invalidate(kesiapanProgramProvider(programId))`.
final kesiapanProgramProvider = FutureProvider.autoDispose.family<TampilanKesiapan, String>((ref, programId) async {
  ref.watch(programBimbelProvider(programId).select((a) => a.value?.tokenKonkurensi));
  ref.watch(
    pertemuanProgramProvider(programId).select(
      (a) => [
        for (final p in a.value ?? const [])
          '${p.id}:${p.mulai?.millisecondsSinceEpoch}:${p.selesai?.millisecondsSinceEpoch}',
      ].join('|'),
    ),
  );
  final hasil = await ref.read(fungsiBimbelProvider).kesiapan(programId);
  return terjemahkanKesiapan(hasil);
});

/// Pilihan admin membuka atau melipat panel kesiapan satu program: null = belum memilih (panel terbuka sendiri hanya bila ada
/// penghalang). Sengaja tidak autoDispose: pilihan diingat selama sesi, juga saat editor ditutup lalu dibuka lagi.
class KesiapanTerbuka extends Notifier<bool?> {
  KesiapanTerbuka(this.programId);

  final String programId;

  @override
  bool? build() => null;

  void atur(bool terbuka) => state = terbuka;
}

final kesiapanTerbukaProvider = NotifierProvider.family<KesiapanTerbuka, bool?, String>(KesiapanTerbuka.new);
