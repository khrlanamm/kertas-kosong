import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../model.dart' show Pendaftar, StatusPendaftar;
import '../providers.dart' show AkunIni;
import 'model_program.dart';
import 'providers_bimbel.dart';
import 'providers_kabar.dart' show pendaftaranKabarSayaProvider;

// Konsultasi Jurusan peserta seminar (A-179). Peserta seminar tidak punya `keanggotaan`, jadi aksesnya dihitung dari
// pendaftaran sendiri (collection group `pendaftar`) dan program terbit: pendaftaran `diterima` di seminar yang mencentang
// `konsultasi`. Sebelum membaca direktori, portal menulis penunjuk `konsultasiSeminar/{uid}` ke seminar itu, karena rules
// `alumni` hanya bisa memeriksa pendaftaran di program yang ditunjuk.

/// Seminar yang membuka Konsultasi Jurusan untuk pemilik [milik]: seminar di [semua] (program terbit atau selesai) yang
/// mencentang `konsultasi` dan pendaftarannya `diterima`. Yang dibuat paling akhir bila lebih dari satu; null bila tidak ada.
ProgramBimbel? seminarKonsultasi(List<ProgramBimbel> semua, List<Pendaftar> milik) => _seminarTerbaru(semua, milik, StatusPendaftar.diterima);

/// Seperti [seminarKonsultasi], untuk pendaftaran yang belum diputuskan: Konsultasi Jurusan terbuka begitu diterima di seminar ini.
/// Hanya seminar terbit, karena pendaftaran di seminar yang sudah selesai tidak ditinjau lagi.
ProgramBimbel? seminarKonsultasiMenunggu(List<ProgramBimbel> semua, List<Pendaftar> milik) =>
    _seminarTerbaru([for (final p in semua) if (p.terbit) p], milik, StatusPendaftar.menunggu);

ProgramBimbel? _seminarTerbaru(List<ProgramBimbel> semua, List<Pendaftar> milik, StatusPendaftar status) {
  final didaftar = {for (final d in milik) if (d.status == status) d.programId};
  ProgramBimbel? hasil;
  final nol = DateTime.fromMillisecondsSinceEpoch(0);
  for (final p in semua) {
    if (p.bimbel || !p.konsultasiTerbuka || !didaftar.contains(p.id)) continue;
    if (hasil == null || (p.dibuat ?? nol).isAfter(hasil.dibuat ?? nol)) hasil = p;
  }
  return hasil;
}

/// Seminar yang membuka Konsultasi Jurusan untuk akun ini ([seminarKonsultasi]). Memuat selama program atau pendaftaran
/// sendiri belum datang; galat salah satunya diteruskan.
final seminarKonsultasiSayaProvider = Provider<AsyncValue<ProgramBimbel?>>((ref) {
  final semua = ref.watch(programTerbitBimbelProvider);
  final milik = ref.watch(pendaftaranKabarSayaProvider).akunIni;
  if (semua.hasError) return AsyncError<ProgramBimbel?>(semua.error!, semua.stackTrace ?? StackTrace.empty);
  if (milik.hasError) return AsyncError<ProgramBimbel?>(milik.error!, milik.stackTrace ?? StackTrace.empty);
  if (!semua.hasValue || !milik.hasValue) return const AsyncLoading<ProgramBimbel?>();
  return AsyncData<ProgramBimbel?>(seminarKonsultasi(semua.value!, milik.value!));
});

/// Tulis penunjuk `konsultasiSeminar/{uid}` ke seminar [programId]; selesai = direktori boleh dibaca. Diulang lewat
/// `ref.invalidate` bila gagal.
final tunjukKonsultasiSeminarProvider = FutureProvider.autoDispose.family<void, String>((ref, programId) async {
  final uid = ref.watch(uidAktifProvider);
  if (uid == null) return;
  await ref.read(repoBimbelProvider).tunjukKonsultasiSeminar(uid, programId);
});
