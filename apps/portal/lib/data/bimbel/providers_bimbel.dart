import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../konfigurasi.dart';
import '../../layanan/bimbel/fungsi_bimbel.dart';
import '../../layanan/bimbel/repo_bimbel.dart';
import '../providers.dart' show authProvider;
import 'model_anggota.dart';
import 'model_kelas.dart';
import 'model_program.dart';

// Provider data fitur bimbel. Semua dapat di-override di tes (`ProviderScope(overrides: [...])`): `fungsiBimbelProvider` dan
// `repoBimbelProvider` dengan fake dari test/bimbel/bantu, `authProvider` dengan akun palsu.
//
// Provider stream tidak mengulang otomatis saat galat (`retry` dimatikan): galat izin atau jaringan diteruskan ke layar,
// yang menampilkan pesan dan tombol "Coba lagi" (`ref.invalidate`). Tanpa ini Riverpod 3 mengulang tanpa henti di belakang layar.
export '../../util/bimbel/jam_server.dart' show JamServer, JamServerNotifier, detakDetikProvider, jamPerangkatProvider, jamServerProvider;

Duration? _tanpaUlang(int percobaan, Object galat) => null;

final fungsiBimbelProvider = Provider<FungsiBimbel>((ref) => FungsiBimbel.firebase(FirebaseFunctions.instanceFor(region: Konfigurasi.region)));

final repoBimbelProvider = Provider<RepoBimbel>((ref) => RepoBimbel(FirebaseFirestore.instance, FirebaseStorage.instance));

/// Keanggotaan akun yang sedang masuk (`keanggotaan/{uid}`); null bila belum masuk atau belum punya keanggotaan.
/// Tetap memuat selama status login belum diketahui, supaya layar tidak berkedip "belum terdaftar".
final keanggotaanSayaProvider = StreamProvider<Keanggotaan?>((ref) async* {
  final user = await ref.watch(authProvider.future);
  if (user == null) {
    yield null;
    return;
  }
  yield* ref.watch(repoBimbelProvider).pantauKeanggotaan(user.uid);
}, retry: _tanpaUlang);

/// Program terbit dan selesai untuk akun login (termasuk seminar; layar menyaring `bimbel`).
final programTerbitBimbelProvider = StreamProvider<List<ProgramBimbel>>((ref) => ref.watch(repoBimbelProvider).pantauProgramTerbit(), retry: _tanpaUlang);

/// Semua program termasuk draf; hanya untuk admin.
final programAdminProvider = StreamProvider<List<ProgramBimbel>>((ref) => ref.watch(repoBimbelProvider).pantauProgramAdmin(), retry: _tanpaUlang);

/// Satu program menurut id; null bila tidak ada.
final programBimbelProvider = StreamProvider.family<ProgramBimbel?, String>((ref, pid) => ref.watch(repoBimbelProvider).pantauProgram(pid), retry: _tanpaUlang);

/// Pendaftar program (hanya admin).
final pendaftarProgramProvider = StreamProvider.family<List<PendaftarProgram>, String>(
  (ref, pid) => ref.watch(repoBimbelProvider).pantauPendaftarProgram(pid),
  retry: _tanpaUlang,
);

final slotProgramProvider = StreamProvider.family<List<Slot>, String>((ref, pid) => ref.watch(repoBimbelProvider).pantauSlot(pid), retry: _tanpaUlang);

final pertemuanProgramProvider = StreamProvider.family<List<Pertemuan>, String>((ref, pid) => ref.watch(repoBimbelProvider).pantauPertemuan(pid), retry: _tanpaUlang);

final meetProgramProvider = StreamProvider.family<List<Meet>, String>((ref, pid) => ref.watch(repoBimbelProvider).pantauMeet(pid), retry: _tanpaUlang);

/// Keanggotaan akun ini beserta program yang dirujuknya.
class KonteksSaya {
  const KonteksSaya({required this.keanggotaan, this.program});

  final Keanggotaan keanggotaan;

  /// Null bila program tidak terbaca (mis. sedang dihapus) atau tidak ada.
  final ProgramBimbel? program;

  String get programId => keanggotaan.programId;
  PeranProgram get peran => keanggotaan.peran;

  /// Kelas peserta; null bila bukan peserta atau belum dibagi.
  String? get kelas => keanggotaan.kelas;

  /// Anggota sudah diterima (bukan menunggu).
  bool get diterima => keanggotaan.diterima;

  /// Tentor atau fasilitator yang sudah diterima.
  bool get stafDiterima => diterima && peran.staf;
}

bool _tolakIzin(Object galat) => galat is FirebaseException && galat.code == 'permission-denied';

/// Konteks akun ini: null bila tidak punya keanggotaan; selain itu keanggotaan dan programnya. Memuat selama salah satunya
/// memuat. Galat membaca keanggotaan atau program diteruskan, kecuali program yang ditolak rules (draf atau sedang dihapus):
/// itu menjadi `KonteksSaya` dengan `program` null supaya dasbor tetap bisa menjelaskan keadaannya.
final konteksSayaProvider = Provider<AsyncValue<KonteksSaya?>>((ref) {
  final anggota = ref.watch(keanggotaanSayaProvider);
  return anggota.when(
    loading: () => const AsyncLoading<KonteksSaya?>(),
    error: (e, st) => AsyncError<KonteksSaya?>(e, st),
    data: (k) {
      if (k == null) return const AsyncData<KonteksSaya?>(null);
      if (k.programId.isEmpty) return AsyncData<KonteksSaya?>(KonteksSaya(keanggotaan: k));
      final program = ref.watch(programBimbelProvider(k.programId));
      return program.when(
        loading: () => const AsyncLoading<KonteksSaya?>(),
        error: (e, st) => _tolakIzin(e) ? AsyncData<KonteksSaya?>(KonteksSaya(keanggotaan: k)) : AsyncError<KonteksSaya?>(e, st),
        data: (p) => AsyncData<KonteksSaya?>(KonteksSaya(keanggotaan: k, program: p)),
      );
    },
  );
});

/// Kelas bimbel peserta; null bila bukan peserta, belum dibagi, atau tidak punya keanggotaan.
final kelasSayaProvider = Provider<String?>((ref) => ref.watch(konteksSayaProvider).value?.kelas);

/// Peran akun di program; null bila tidak punya keanggotaan. Perhatikan `KonteksSaya.diterima`: peran `tentor` yang masih
/// menunggu belum berhak atas layar staf.
final peranSayaProvider = Provider<PeranProgram?>((ref) => ref.watch(konteksSayaProvider).value?.peran);

/// Slot yang memuat uid saya (tentor atau fasilitator yang sudah diterima). Peserta, anggota yang masih menunggu, dan akun
/// tanpa keanggotaan mendapat daftar kosong tanpa membaca slot.
final slotSayaProvider = Provider<AsyncValue<List<Slot>>>((ref) {
  final konteks = ref.watch(konteksSayaProvider);
  return konteks.when(
    loading: () => const AsyncLoading<List<Slot>>(),
    error: (e, st) => AsyncError<List<Slot>>(e, st),
    data: (k) {
      if (k == null || !k.stafDiterima) return const AsyncData<List<Slot>>([]);
      final uid = k.keanggotaan.uid;
      return ref.watch(slotProgramProvider(k.programId)).whenData((semua) => [for (final s in semua) if (s.memuat(uid)) s]);
    },
  );
});
