import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../konfigurasi.dart';
import '../../layanan/bimbel/fungsi_bimbel.dart';
import '../../layanan/bimbel/repo_bimbel.dart';
import '../providers.dart' show authProvider, tandaiGalatPertama;
import 'model_alumni.dart';
import 'model_anggota.dart';
import 'model_kelas.dart';
import 'model_presensi.dart' show Hadiah, Kampanye;
import 'model_program.dart';

// Provider data fitur bimbel. Semua dapat di-override di tes (`ProviderScope(overrides: [...])`): `fungsiBimbelProvider` dan
// `repoBimbelProvider` dengan fake dari test/bimbel/bantu, `authProvider` dengan akun palsu.
//
// Provider stream tidak mengulang otomatis saat galat (`retry` dimatikan): galat izin atau jaringan diteruskan ke layar,
// yang menampilkan pesan dan tombol "Coba lagi" (`ref.invalidate` pada provider sumber ini, bukan provider turunan). Tanpa
// ini Riverpod 3 mengulang tanpa henti di belakang layar.
//
// Provider data per-akun bergantung pada [uidAktifProvider]. Rules menolak semua pembacaan tanpa login, dan pendengar Firestore
// yang ditolak berakhir selamanya (tidak pulih sendiri saat login lagi). Karena itu provider dibangun ulang saat akun berganti
// (keluar, masuk lagi, atau akun lain) dan tidak membuka pendengar sama sekali selama belum ada akun, jadi galat izin akun
// sebelumnya tidak menempel dan data akun sebelumnya tidak terbawa. Provider yang terikat layar dan menahan data besar atau
// satu set pendengar per program memakai `autoDispose`: pendengarnya dilepas begitu layarnya ditutup.
export '../../util/bimbel/jam_server.dart' show JamServer, JamServerNotifier, detakDetikProvider, jamPerangkatProvider, jamServerProvider;

Duration? _tanpaUlang(int percobaan, Object galat) => null;

final fungsiBimbelProvider = Provider<FungsiBimbel>((ref) => FungsiBimbel.firebase(FirebaseFunctions.instanceFor(region: Konfigurasi.region)));

final repoBimbelProvider = Provider<RepoBimbel>((ref) => RepoBimbel(FirebaseFirestore.instance, FirebaseStorage.instance));

/// Pembaca pendaftar ditolak (lihat [PembacaPendaftarDitolak]). Diganti di tes.
final pembacaPendaftarDitolakProvider = Provider<PembacaPendaftarDitolak>((ref) => PembacaPendaftarDitolak(FirebaseFirestore.instance));

/// Uid akun yang sedang masuk; null selama status login belum diketahui atau bila belum masuk. `authProvider` memakai
/// `authStateChanges` (bukan `userChanges`), jadi nilainya hanya berganti saat masuk atau keluar, tidak saat token diperbarui.
final uidAktifProvider = Provider<String?>((ref) => ref.watch(authProvider.select((a) => a.value?.uid)));

/// Aliran data per-akun: dibuka lewat [buka] hanya bila sudah ada akun; selebihnya aliran kosong (provider tetap memuat dan
/// tidak ada pendengar yang ditolak rules). Memantau [uidAktifProvider], jadi provider pemanggilnya dibangun ulang saat akun berganti.
/// Isi dan galat bacaan pertamanya ditandai untuk `akunIni`.
Stream<T> alirAkun<T>(Ref ref, Stream<T> Function() buka) {
  final uid = ref.watch(uidAktifProvider);
  return uid == null ? Stream<T>.empty() : tandaiGalatPertama(buka(), uid: uid);
}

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
final programTerbitBimbelProvider = StreamProvider<List<ProgramBimbel>>(
  (ref) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauProgramTerbit()),
  retry: _tanpaUlang,
);

/// Semua program termasuk draf, terbaru dulu ([urutProgram]); hanya untuk admin. Dilepas saat layar admin ditutup supaya daftar
/// draf tidak tersisa untuk akun berikutnya di tab yang sama.
final programAdminProvider = StreamProvider.autoDispose<List<ProgramBimbel>>(
  (ref) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauProgramAdmin().map(urutProgram)),
  retry: _tanpaUlang,
);

/// Satu program menurut id; null bila tidak ada.
final programBimbelProvider = StreamProvider.autoDispose.family<ProgramBimbel?, String>(
  (ref, pid) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauProgram(pid)),
  retry: _tanpaUlang,
);

/// Pendaftar AKTIF program (menunggu dan diterima; hanya admin), paling banyak 3000. Pendaftar ditolak ada di
/// [pendaftarDitolakProgramProvider].
final pendaftarProgramProvider = StreamProvider.autoDispose.family<List<PendaftarProgram>, String>(
  (ref, pid) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauPendaftarProgram(pid)),
  retry: _tanpaUlang,
);

/// Pendaftar DITOLAK program (hanya admin), paling banyak 300. Dimuat hanya selama ada yang menonton: saringan "Tidak
/// diterima" atau panel detail yang mencari pendaftar yang baru ditolak.
final pendaftarDitolakProgramProvider = StreamProvider.autoDispose.family<List<PendaftarProgram>, String>(
  (ref, pid) => alirAkun(ref, () => ref.watch(pembacaPendaftarDitolakProvider).pantau(pid)),
  retry: _tanpaUlang,
);

/// Direktori Konsultasi Jurusan (global). Hanya terbaca admin dan anggota diterima program yang mencentang `konsultasi`;
/// akun lain menerima galat izin dari rules.
final alumniProvider = StreamProvider.autoDispose<List<Alumni>>(
  (ref) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauAlumni()),
  retry: _tanpaUlang,
);

final slotProgramProvider = StreamProvider.autoDispose.family<List<Slot>, String>(
  (ref, pid) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauSlot(pid)),
  retry: _tanpaUlang,
);

final pertemuanProgramProvider = StreamProvider.autoDispose.family<List<Pertemuan>, String>(
  (ref, pid) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauPertemuan(pid)),
  retry: _tanpaUlang,
);

final meetProgramProvider = StreamProvider.autoDispose.family<List<Meet>, String>(
  (ref, pid) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauMeet(pid)),
  retry: _tanpaUlang,
);

/// Kampanye poin program (hanya admin), paling banyak 100.
final kampanyeProgramProvider = StreamProvider.autoDispose.family<List<Kampanye>, String>(
  (ref, pid) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauKampanye(pid)),
  retry: _tanpaUlang,
);

/// Penerima satu kampanye (hanya admin), paling banyak 300.
final hadiahKampanyeProvider = StreamProvider.autoDispose.family<List<Hadiah>, ({String programId, String idKampanye})>(
  (ref, k) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauHadiahKampanye(k.programId, k.idKampanye)),
  retry: _tanpaUlang,
);

/// Hadiah kampanye milik akun sendiri di satu program (riwayat poin dan Data saya), paling banyak 300.
final hadiahSayaProvider = StreamProvider.autoDispose.family<List<Hadiah>, ({String programId, String uid})>(
  (ref, k) => alirAkun(ref, () => ref.watch(repoBimbelProvider).pantauHadiahSaya(k.programId, k.uid)),
  retry: _tanpaUlang,
);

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
