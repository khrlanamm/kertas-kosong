import 'dart:async';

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

/// Diisi [tandaiGalatPertama]: uid pembaca galat yang datang sebelum ada isi, dan uid pemilik tiap isi.
final Expando<String> _pembacaGalatPertama = Expando<String>();
final Expando<String> _pemilikIsi = Expando<String>();

/// Expando menolak String, angka, bool, dan record.
bool _bisaDitandai(Object? o) => o != null && o is! String && o is! num && o is! bool && o is! Record;

/// Data milik akun yang sedang masuk. Saat akun berganti di tab yang sama, provider yang dibangun ulang masih membawa isi akun
/// sebelumnya, selama memuat (`isReloading`) dan sesudah bacaan pertamanya gagal; isi itu tidak boleh tampil sebagai milik akun yang
/// baru. Isi milik akun yang sama tetap dibawa, misalnya saat pendengarnya putus di tengah tryout atau "Coba lagi" gagal juga.
///
/// Riverpod tidak memberi tahu isi di sebuah galat berasal dari bacaan yang mana, jadi sumber provider seperti ini harus lewat
/// `alirAkun` atau [tandaiGalatPertama].
extension AkunIni<T> on AsyncValue<T> {
  AsyncValue<T> get akunIni {
    if (isReloading) return AsyncLoading<T>();
    final galat = error;
    final pembaca = _bisaDitandai(galat) ? _pembacaGalatPertama[galat!] : null;
    if (galat == null || pembaca == null) return this;
    final isi = value;
    final miliknya = _bisaDitandai(isi) && _pemilikIsi[isi as Object] == pembaca;
    return miliknya ? this : AsyncError<T>(galat, stackTrace ?? StackTrace.empty);
  }
}

/// [sumber] yang dibaca akun [uid]: tiap isinya ditandai miliknya, dan galatnya ditandai selama belum ada isi, untuk
/// [AkunIni.akunIni].
Stream<T> tandaiGalatPertama<T>(Stream<T> sumber, {required String uid}) {
  var berisi = false;
  return sumber
      .map((isi) {
        berisi = true;
        if (_bisaDitandai(isi)) _pemilikIsi[isi as Object] = uid;
        return isi;
      })
      .handleError((Object galat, StackTrace jejak) {
        if (!berisi && _bisaDitandai(galat)) _pembacaGalatPertama[galat] = uid;
        Error.throwWithStackTrace(galat, jejak);
      });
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

/// Pertahankan pendengar provider `autoDispose` selama [lama] sesudah layar terakhirnya ditutup, supaya bolak-balik antar tab atau
/// menu tidak membaca ulang semuanya. Hanya untuk provider yang dipantau (`watch`): yang cuma dibaca tidak pernah dilepas.
void tahanSebentar(Ref ref, [Duration lama = const Duration(minutes: 1)]) {
  final simpanan = ref.keepAlive();
  Timer? habis;
  ref
    ..onCancel(() => habis = Timer(lama, simpanan.close))
    ..onResume(() => habis?.cancel())
    ..onDispose(() => habis?.cancel());
}

final ujianTerbitProvider = StreamProvider<List<Ujian>>((ref) => _repoAkun(ref).pantauUjianTerbit());

// Data tryout dan daftar akun dilepas sesudah layarnya ditutup: peserta mengubah sesinya di tiap subtes, dan setiap perubahan
// ditagih ke tab admin yang masih mendengarkan.
final semuaUjianProvider = StreamProvider.autoDispose<List<Ujian>>((ref) => _repoAkun(ref).pantauSemuaUjian());
final ujianProvider = StreamProvider.autoDispose.family<Ujian?, String>((ref, id) => _repoAkun(ref).pantauUjian(id));
final soalProvider = StreamProvider.autoDispose.family<List<Soal>, String>((ref, ujianId) {
  tahanSebentar(ref);
  return _repoAkun(ref).pantauSoal(ujianId);
});
final stimulusProvider = StreamProvider.autoDispose.family<List<Stimulus>, String>((ref, ujianId) {
  tahanSebentar(ref);
  return _repoAkun(ref).pantauStimulus(ujianId);
});
final sesiUjianProvider = StreamProvider.autoDispose.family<List<Sesi>, String>((ref, ujianId) {
  tahanSebentar(ref);
  return _repoAkun(ref).pantauSesiUjian(ujianId);
});
final olahanSkorProvider = StreamProvider.autoDispose.family<OlahanSkor?, String>((ref, ujianId) {
  tahanSebentar(ref);
  return _repoAkun(ref).pantauOlahanSkor(ujianId);
});
final semuaPenggunaProvider = StreamProvider.autoDispose<List<Pengguna>>((ref) {
  tahanSebentar(ref, const Duration(minutes: 5));
  return _repoAkun(ref).pantauSemuaPengguna();
});

final sesiSayaProvider = StreamProvider<List<Sesi>>((ref) {
  final user = ref.watch(authProvider).value;
  if (user == null) return Stream.value(const []);
  return tandaiGalatPertama(ref.watch(repoProvider).pantauSesiSaya(user.uid), uid: user.uid);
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
///
/// Riverpod menjeda alirannya selama tidak ada halaman tryout yang terlihat, lalu memakai lagi nilai terakhirnya. Karena itu jam
/// yang sekarang dikirim begitu halamannya dibuka atau terlihat lagi, bukan 30 detik kemudian.
final detakProvider = StreamProvider<DateTime>((ref) {
  final jam = ref.watch(jamServerProvider);
  Timer? timer;
  late final StreamController<DateTime> pengendali;
  void henti() => timer?.cancel();
  void mulai() {
    henti();
    pengendali.add(jam.sekarang());
    timer = Timer.periodic(const Duration(seconds: 30), (_) => pengendali.add(jam.sekarang()));
  }

  pengendali = StreamController<DateTime>(onListen: mulai, onResume: mulai, onPause: henti, onCancel: henti);
  return pengendali.stream;
});

final semuaProgramProvider = StreamProvider.autoDispose<List<Program>>((ref) => _repoAkun(ref).pantauSemuaProgram());

/// Semua pendaftaran milik pengguna yang sedang masuk.
final pendaftaranSayaProvider = StreamProvider<List<Pendaftar>>((ref) {
  final user = ref.watch(authProvider).value;
  if (user == null) return Stream.value(const []);
  return ref.watch(repoProvider).pantauPendaftaranSaya(user.uid);
});
