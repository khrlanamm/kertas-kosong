import 'dart:async';

import 'package:flutter/widgets.dart' show BuildContext, VoidCallback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../util/bimbel/kesiapan_ui.dart';
import '../../../../util/bimbel/tanggal_lewat.dart';

/// Jeda sebelum kesiapan dimuat ulang sendiri. Buat pertemuan dan simpan jadwal mengubah puluhan dokumen yang datang bertahap;
/// server cukup memeriksa sekali, sesudah yang terakhir.
const Duration _jedaMuatUlang = Duration(milliseconds: 700);

/// Kesiapan satu program dari `kelolaProgram.kesiapan`, sudah diterjemahkan untuk tampilan. Memuat ulang otomatis, sesudah
/// [_jedaMuatUlang], saat program berubah (token `diperbarui`) atau jadwal/pertemuan berubah (id, mulai, selesai). Perubahan lain
/// (pendaftar, penempatan) tidak dipantau: layar yang mengubahnya memanggil [penyegarKesiapan].
final kesiapanProgramProvider = FutureProvider.autoDispose.family<TampilanKesiapan, String>((ref, programId) async {
  Timer? tunda;
  ref.onDispose(() => tunda?.cancel());
  // Null = datanya belum tiba, jadi kedatangannya bukan perubahan.
  void nanti(String? lama, String? baru) {
    if (lama == null || lama == baru) return;
    tunda?.cancel();
    tunda = Timer(_jedaMuatUlang, ref.invalidateSelf);
  }

  ref.listen<String?>(programBimbelProvider(programId).select((a) => a.hasValue ? '${a.value?.tokenKonkurensi}' : null), nanti);
  ref.listen<String?>(
    pertemuanProgramProvider(programId).select(
      (a) => a.hasValue ? [for (final p in a.requireValue) '${p.id}:${p.mulai?.millisecondsSinceEpoch}:${p.selesai?.millisecondsSinceEpoch}'].join('|') : null,
    ),
    nanti,
  );
  final hasil = await ref.read(fungsiBimbelProvider).kesiapan(programId);
  return terjemahkanKesiapan(hasil);
});

/// Pemuat ulang kesiapan [programId], dipanggil sesudah aksi yang mengubah pendaftar atau penempatan berhasil, dan bila jawabannya
/// hilang (`GalatBimbel.jawabanHilang`), karena perubahannya mungkin sudah tersimpan. Diambil SEBELUM menunggu server: langkah atau dialognya bisa sudah ditutup saat jawabannya datang, sedangkan panelnya masih tampil.
VoidCallback penyegarKesiapan(BuildContext context, String programId) {
  final wadah = ProviderScope.containerOf(context, listen: false);
  return () => wadah.invalidate(kesiapanProgramProvider(programId));
}

/// [tampilan] ditambah yang diperiksa portal sendiri: jenjang yang belum dipilih, dan tanggal draf yang sudah lewat. Jam hanya
/// dibaca untuk draf.
TampilanKesiapan kesiapanLengkap(WidgetRef ref, ProgramBimbel p, TampilanKesiapan tampilan) => tambahButirJenjang(
  tampilan,
  [for (final r in p.peranTanpaJenjang) r.nilai],
  peringatan: p.status == StatusProgram.draf ? butirTanggalLewat(p, ref.watch(jamServerProvider).sekarang()) : const [],
);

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
