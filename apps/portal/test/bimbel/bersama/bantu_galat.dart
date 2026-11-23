import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_kelas.dart';

import 'bantu_bersama.dart' show RepoPengintai;

// Pembantu BARU untuk tes galat dan "Coba lagi" (fake_repo_bimbel.dart dan bantu_bersama.dart tidak diubah).
//
// `FakeRepoBimbel` menghidupkan lagi pendengar yang sudah gagal begitu sumbernya diisi, sedangkan pendengar Firestore asli yang
// ditolak atau putus berakhir selamanya dan hanya pendengar BARU yang membaca data. Karena itu tombol "Coba lagi" yang
// meng-invalidate provider turunan (bukan provider sumber) lolos dari tes biasa. Repo ini menghitung langganan per kunci supaya
// tes bisa memastikan "Coba lagi" benar-benar membuka langganan baru ke sumber.

/// Repo pengintai yang menghitung berapa kali tiap sumber dilanggani. Kunci mengikuti `KunciRepo`.
class RepoHitung extends RepoPengintai {
  /// Jumlah langganan per kunci (mis. `meet:{pid}`).
  final Map<String, int> langganan = {};

  int hitung(String kunci) => langganan[kunci] ?? 0;

  Stream<T> _catat<T>(String kunci, Stream<T> aliran) {
    langganan[kunci] = hitung(kunci) + 1;
    return aliran;
  }

  @override
  Stream<List<Meet>> pantauMeet(String pid) => _catat('meet:$pid', super.pantauMeet(pid));

  @override
  Stream<Meet?> pantauMeetPertemuan(String pid, String pertemuanId) => _catat('meetPertemuan:$pid:$pertemuanId', super.pantauMeetPertemuan(pid, pertemuanId));

  @override
  Stream<List<Slot>> pantauSlot(String pid) => _catat('slot:$pid', super.pantauSlot(pid));

  @override
  Stream<Keanggotaan?> pantauKeanggotaan(String uid) => _catat('keanggotaan:$uid', super.pantauKeanggotaan(uid));

  @override
  Stream<PendaftarProgram?> pantauPendaftarSaya(String pid, String uid) => _catat('pendaftarSaya:$pid:$uid', super.pantauPendaftarSaya(pid, uid));
}
