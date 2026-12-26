import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../konfigurasi.dart';
import '../layanan/auth.dart';
import '../layanan/fungsi.dart';
import '../layanan/repo.dart';
import '../util/bimbel/jam_server.dart';
import 'model.dart';
import 'olahan_skor.dart';

final layananAuthProvider = Provider((ref) => LayananAuth(FirebaseAuth.instance));
final repoProvider = Provider((ref) => Repo(FirebaseFirestore.instance, FirebaseStorage.instance));
final fungsiProvider = Provider((ref) => LayananFungsi(FirebaseFunctions.instanceFor(region: Konfigurasi.region)));

final authProvider = StreamProvider<User?>((ref) => ref.watch(layananAuthProvider).perubahan);

/// Data milik akun yang sedang masuk. Saat akun berganti di tab yang sama, provider yang dibangun ulang masih membawa isi akun
/// sebelumnya selama memuat (`isReloading`); isi itu tidak boleh tampil sebagai milik akun yang baru. "Coba lagi" (`isRefreshing`)
/// tetap menampilkan isi lama, karena akunnya sama.
extension AkunIni<T> on AsyncValue<T> {
  AsyncValue<T> get akunIni => isReloading ? AsyncLoading<T>() : this;
}

/// Dinaikkan setelah email terverifikasi, supaya router memeriksa ulang akun.
///
/// `authProvider` sengaja tetap memakai `authStateChanges`. `userChanges` ikut berbunyi saat token
/// diperbarui tiap jam, yang memuat ulang profil dan melempar peserta keluar dari halaman tryout.
class Penghitung extends Notifier<int> {
  @override
  int build() => 0;

  void naik() => state++;
}

final verifikasiEmailProvider = NotifierProvider<Penghitung, int>(Penghitung.new);

/// `true` selama akun ini dihapus dari Data saya. Server menghapus profilnya jauh sebelum menjawab, dan selama itu akun tanpa
/// profil bukan akun baru: gerbang tidak menyuruhnya melengkapi profil lagi (A-197).
class AkunSedangDihapus extends Notifier<bool> {
  @override
  bool build() => false;

  void atur(bool nilai) => state = nilai;
}

final akunSedangDihapusProvider = NotifierProvider<AkunSedangDihapus, bool>(AkunSedangDihapus.new);

/// Profil pengguna yang sedang masuk. `null` jika belum masuk atau profil belum dibuat.
final penggunaProvider = StreamProvider<Pengguna?>((ref) {
  final user = ref.watch(authProvider).value;
  if (user == null) return Stream.value(null);
  return ref.watch(repoProvider).pantauPengguna(user.uid);
});

/// Repo untuk data yang bergantung pada izin akun. Provider yang memakainya dibangun ulang saat akun berganti: pendengar yang
/// ditolak rules sewaktu keluar tidak pulih sendiri, jadi galatnya dulu tetap tampil sesudah masuk lagi di tab yang sama.
Repo _repoAkun(Ref ref) {
  ref.watch(authProvider.select((a) => a.value?.uid));
  return ref.watch(repoProvider);
}

final ujianTerbitProvider = StreamProvider<List<Ujian>>((ref) => _repoAkun(ref).pantauUjianTerbit());
final semuaUjianProvider = StreamProvider<List<Ujian>>((ref) => _repoAkun(ref).pantauSemuaUjian());
final ujianProvider = StreamProvider.family<Ujian?, String>((ref, id) => _repoAkun(ref).pantauUjian(id));
final soalProvider = StreamProvider.family<List<Soal>, String>((ref, ujianId) => _repoAkun(ref).pantauSoal(ujianId));
final stimulusProvider = StreamProvider.family<List<Stimulus>, String>((ref, ujianId) => _repoAkun(ref).pantauStimulus(ujianId));
final sesiUjianProvider = StreamProvider.family<List<Sesi>, String>((ref, ujianId) => _repoAkun(ref).pantauSesiUjian(ujianId));
final olahanSkorProvider = StreamProvider.family<OlahanSkor?, String>((ref, ujianId) => _repoAkun(ref).pantauOlahanSkor(ujianId));
final semuaPenggunaProvider = StreamProvider<List<Pengguna>>((ref) => _repoAkun(ref).pantauSemuaPengguna());

final sesiSayaProvider = StreamProvider<List<Sesi>>((ref) {
  final user = ref.watch(authProvider).value;
  if (user == null) return Stream.value(const []);
  return ref.watch(repoProvider).pantauSesiSaya(user.uid);
});

/// Sesi pengguna di satu tryout, `null` jika belum mulai.
///
/// Diturunkan dari query `sesiSayaProvider`, bukan listener dokumen. Rules menolak pembacaan dokumen
/// yang belum ada, dan listener yang sudah ditolak tidak pulih saat server membuat sesinya.
final sesiProvider = Provider.family<AsyncValue<Sesi?>, String>(
  (ref, ujianId) => ref.watch(sesiSayaProvider).akunIni.whenData((daftar) => daftar.where((s) => s.ujianId == ujianId).firstOrNull),
);

/// Keadaan satu subtes yang sedang dikerjakan pengguna; `null` jika belum masuk atau pengerjaannya dihapus admin.
final keadaanPengerjaanProvider = StreamProvider.autoDispose.family<KeadaanPengerjaan?, ({String ujianId, String subtesId})>((ref, kunci) {
  final user = ref.watch(authProvider).value;
  if (user == null) return Stream.value(null);
  return ref.watch(repoProvider).pantauBatas(kunci.ujianId, user.uid, kunci.subtesId);
});

/// Detak setiap 30 detik untuk memperbarui status "akan dibuka/berlangsung/ditutup". Berbasis jam server (A-37): jam HP yang
/// meleset tidak boleh mematikan tombol Mulai tryout yang sudah dibuka.
final detakProvider = StreamProvider<DateTime>((ref) async* {
  final jam = ref.watch(jamServerProvider);
  yield jam.sekarang();
  yield* Stream.periodic(const Duration(seconds: 30), (_) => jam.sekarang());
});

final programTerbitProvider = StreamProvider<List<Program>>((ref) => _repoAkun(ref).pantauProgramTerbit());
final semuaProgramProvider = StreamProvider<List<Program>>((ref) => _repoAkun(ref).pantauSemuaProgram());
final programProvider = StreamProvider.family<Program?, String>((ref, id) => _repoAkun(ref).pantauProgram(id));
final pendaftarProvider = StreamProvider.family<List<Pendaftar>, String>((ref, id) => _repoAkun(ref).pantauPendaftar(id));
final jadwalProvider = StreamProvider.family<List<Jadwal>, String>((ref, id) => _repoAkun(ref).pantauJadwal(id));

/// Semua pendaftaran milik pengguna yang sedang masuk.
final pendaftaranSayaProvider = StreamProvider<List<Pendaftar>>((ref) {
  final user = ref.watch(authProvider).value;
  if (user == null) return Stream.value(const []);
  return ref.watch(repoProvider).pantauPendaftaranSaya(user.uid);
});
