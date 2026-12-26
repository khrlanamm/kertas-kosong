import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/providers.dart' show authProvider, penggunaProvider;
import '../../../util/saring.dart' show normalCari;

// Provider milik layar bersama (jadwal, perpustakaan, pertemuan, peringkat). Semuanya dapat di-override di tes.
// Provider data per pertemuan memakai `autoDispose` supaya materi dan daftar hadir dimuat malas: hanya pertemuan yang
// sedang dibuka yang membaca repo, dan langganannya dilepas begitu layar ditutup.

Duration? _tanpaUlang(int percobaan, Object galat) => null;

/// Kunci provider per pertemuan.
typedef KunciPertemuan = ({String pid, String pertemuanId});

/// Kunci provider per orang di satu program.
typedef KunciSaya = ({String pid, String uid});

/// Pembuka tautan luar di tab baru. Diganti di tes supaya tidak menyentuh platform.
final pembukaTautanProvider = Provider<Future<bool> Function(String url)>(
  (ref) =>
      (url) => launchUrl(Uri.parse(url), webOnlyWindowName: '_blank'),
);

/// Pengambil URL unduhan berkas materi dari Storage (`getDownloadURL`). Diganti di tes.
final urlUnduhMateriProvider = Provider<Future<String> Function(String path)>((ref) {
  final repo = ref.read(repoBimbelProvider);
  return (path) => repo.storage.ref(path).getDownloadURL();
});

/// Materi satu pertemuan (maks. 100), urut seperti di halaman Kelola materi. Dimuat hanya saat ada yang menonton.
final materiPertemuanProvider = StreamProvider.autoDispose.family<List<Materi>, KunciPertemuan>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauMateri(k.pid, k.pertemuanId).map(urutkanMateri),
  retry: _tanpaUlang,
);

/// Semua absen satu pertemuan (maks. 300).
final absenPertemuanProvider = StreamProvider.autoDispose.family<List<Absen>, KunciPertemuan>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauAbsenPertemuan(k.pid, k.pertemuanId),
  retry: _tanpaUlang,
);

/// Tautan Meet satu pertemuan; null bila belum diisi. Hanya untuk anggota diterima dan admin.
final meetPertemuanProvider = StreamProvider.autoDispose.family<Meet?, KunciPertemuan>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauMeetPertemuan(k.pid, k.pertemuanId),
  retry: _tanpaUlang,
);

/// Absen milik satu orang di program (maks. 100).
final absenSayaProvider = StreamProvider.autoDispose.family<List<Absen>, KunciSaya>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauAbsenSaya(k.pid, k.uid),
  retry: _tanpaUlang,
);

/// Abstrak milik satu orang di program.
final abstrakSayaProvider = StreamProvider.autoDispose.family<List<Abstrak>, KunciSaya>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauAbstrakSaya(k.pid, k.uid),
  retry: _tanpaUlang,
);

/// Nama peserta yang gagal dibaca dicoba lagi sendiri, paling banyak lima kali (2, 4, 8, 16, lalu 32 detik): daftar hadir dan abstrak
/// tetap tampil tanpa nama, jadi tidak ada galat dengan tombol "Coba lagi" untuknya.
Duration? _ulangNama(int percobaan, Object galat) => percobaan < 5 ? Duration(seconds: 2 << percobaan) : null;

/// Semua skor program, diambil sekali: sumber nama tampil, karena `absen` dan `abstrak` tidak menyimpan nama. Yang tidak ada di sini
/// dipantau satu per satu lewat [skorSatuProvider].
final skorSemuaProvider = FutureProvider.autoDispose.family<List<Skor>, String>(
  (ref, pid) => ref.watch(repoBimbelProvider).ambilPeringkat(pid),
  retry: _ulangNama,
);

/// Skor satu orang; null bila tidak ada. Orang di daftar hadir yang tidak punya skor bukan peserta lagi: absen selalu ditulis bersama
/// skornya, dan skornya dihapus begitu pendaftarannya tidak diterima. Dipantau, bukan diambil sekali, supaya orang yang diterima lagi
/// atau baru dibagi ke kelas selagi layarnya terbuka langsung bisa diberi bonus (A-217).
final skorSatuProvider = StreamProvider.autoDispose.family<Skor?, KunciSaya>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauSkorSaya(k.pid, k.uid),
  retry: _ulangNama,
);

/// Peserta bernama tampil `nama` dengan nama yang bisa dibedakan, per uid: "Alya Rah." dan "Alya Ram." bila keduanya "Alya R." di kelas
/// yang sama (kontrak 8.6). Hanya dijawab untuk fasilitator dan admin selama programnya aktif.
final namaPembedaProvider = FutureProvider.autoDispose.family<Map<String, String>, ({String pid, String nama})>(
  (ref, k) async => {for (final p in await ref.watch(fungsiBimbelProvider).cariPeserta(k.pid, k.nama)) p.uid: p.nama},
  retry: _ulangNama,
);

/// Nama tampil per uid, uid yang sudah pasti tidak punya skor, dan uid yang punya skor tetapi belum dibagi ke kelas. Yang masih dimuat
/// atau gagal dibaca tidak ada di ketiganya.
typedef NamaPeserta = ({Map<String, String> nama, Set<String> tanpaSkor, Set<String> tanpaKelas});

/// Nama tampil orang-orang di [uid] menurut [semua] (isi [skorSemuaProvider]). Yang belum ada di sana, misalnya karena baru pertama
/// kali hadir, dan yang di sana belum punya kelas dipantau skornya sendiri, jadi satu pendatang tidak membaca ulang seluruh daftar.
/// Hanya dipanggil di dalam `build`.
///
/// Dengan [bedakan], orang di [uid] yang nama tampil dan kelasnya sama dengan peserta lain (juga yang tidak ada di [uid]) memakai nama
/// dari [namaPembedaProvider], supaya hadir, bonus, dan abstraknya tidak tertukar (A-215). Selama belum terbaca, nama tampil biasa.
NamaPeserta pantauNama(WidgetRef ref, String pid, AsyncValue<List<Skor>> semua, Iterable<String> uid, {bool bedakan = false}) {
  final skor = {for (final s in semua.value ?? const <Skor>[]) s.uid: s};
  final tanpaSkor = <String>{};
  if (semua.hasValue) {
    for (final u in uid) {
      if (skor[u]?.kelas != null) continue;
      final satu = ref.watch(skorSatuProvider((pid: pid, uid: u)));
      if (!satu.hasValue) continue;
      if (satu.value case final s?) {
        skor[u] = s;
      } else {
        tanpaSkor.add(u);
      }
    }
  }
  final nama = {for (final s in skor.values) s.uid: s.nama};
  if (bedakan) {
    final dicari = uid.toSet();
    final senama = <(String?, String), List<Skor>>{};
    for (final s in skor.values) {
      (senama[(s.kelas, normalCari(s.nama))] ??= []).add(s);
    }
    final kembar = {
      for (final MapEntry(key: (_, kueri), value: orang) in senama.entries)
        if (orang.length > 1 && kueri.length >= Kontrak.batasCariPesertaKueriMin && orang.any((s) => dicari.contains(s.uid))) orang.first.nama,
    };
    for (final n in kembar) {
      nama.addAll(ref.watch(namaPembedaProvider((pid: pid, nama: n))).value ?? const {});
    }
  }
  return (
    nama: nama,
    tanpaSkor: tanpaSkor,
    tanpaKelas: {for (final u in uid) if (!tanpaSkor.contains(u) && skor.containsKey(u) && skor[u]!.kelas == null) u},
  );
}

DateTime _bulatkanMenit(DateTime t) => DateTime.fromMillisecondsSinceEpoch(t.millisecondsSinceEpoch ~/ 60000 * 60000);

/// Jam server dibulatkan ke menit. Hanya berganti sekali semenit, jadi layar yang bergantung padanya tidak dibangun ulang
/// tiap detik. Cukup halus untuk status pertemuan, Meet (15 menit sebelum), jendela pendaftaran, program berakhir, dan
/// jendela abstrak (hari). Layar yang memutuskan sesuatu menurut waktu memakai provider ini (bukan `sekarang()` sekali baca
/// di `build`, yang tidak pernah diperbarui), dan hanya hitung mundur per detik yang memakai `detakDetikProvider`.
final sekarangMenitProvider = Provider<DateTime>((ref) {
  final detak = ref.watch(detakDetikProvider.select((a) => a.value == null ? null : _bulatkanMenit(a.value!)));
  return detak ?? _bulatkanMenit(ref.read(jamServerProvider).sekarang());
});

/// Siapa yang melihat program: akunnya, perannya (bila anggota program ini), dan apakah admin.
class TampilProgram {
  const TampilProgram({required this.program, required this.uid, required this.admin, this.anggota, this.meetGagalDimuat = false});

  final ProgramBimbel program;
  final String uid;
  final bool admin;

  /// Keanggotaan akun ini HANYA bila menunjuk program yang sama; selain itu null.
  final Keanggotaan? anggota;

  /// Daftar Meet program ini gagal dimuat. Dipasang layar jadwal pada salinan yang dioper ke barisnya: tombol Meet
  /// disembunyikan (layar menampilkan satu galat dengan "Coba lagi"), supaya tautan yang hanya gagal dimuat tidak tampil
  /// sebagai "Tautan Meet belum diisi" di tiap baris.
  final bool meetGagalDimuat;

  /// Salinan dengan [meetGagalDimuat] true.
  TampilProgram denganMeetGagalDimuat() => TampilProgram(program: program, uid: uid, admin: admin, anggota: anggota, meetGagalDimuat: true);

  String get programId => program.id;
  bool get diterima => anggota?.diterima ?? false;
  PeranProgram? get peran => diterima ? anggota!.peran : null;
  bool get peserta => peran == PeranProgram.peserta;
  bool get tentor => peran == PeranProgram.tentor;
  bool get fasilitator => peran == PeranProgram.fasilitator;
  bool get staf => peran?.staf ?? false;

  /// Kelas peserta diterima; null bila bukan peserta atau belum dibagi.
  String? get kelas => peserta ? anggota!.kelas : null;

  /// Tautan Meet hanya untuk anggota diterima dan admin selama program berjalan (A-222; rules `meet` menolak anggota sesudah
  /// program selesai), dan hanya selama daftar Meet berhasil dimuat. Layar memeriksa ini sebelum membaca Meet.
  bool bolehMeetPada(DateTime sekarang) => (diterima || admin) && program.aktif(sekarang) && !meetGagalDimuat;
}

bool _tolakIzin(Object galat) => galat is FirebaseException && galat.code == 'permission-denied';

/// Tampilan satu program untuk akun ini. Null bila program tidak ada atau tidak terbaca (draf atau sedang dihapus bagi non-admin).
/// Galat membaca program atau keanggotaan diteruskan sebagai galat; layar menampilkan "Coba lagi".
final tampilProgramProvider = Provider.autoDispose.family<AsyncValue<TampilProgram?>, String>((ref, pid) {
  final program = ref.watch(programBimbelProvider(pid));
  final anggota = ref.watch(keanggotaanSayaProvider);
  final pengguna = ref.watch(penggunaProvider);
  final auth = ref.watch(authProvider);

  if (program.isLoading && !program.hasValue && !program.hasError) return const AsyncLoading<TampilProgram?>();
  if (anggota.isLoading && !anggota.hasValue && !anggota.hasError) return const AsyncLoading<TampilProgram?>();
  if (pengguna.isLoading && !pengguna.hasValue && !pengguna.hasError) return const AsyncLoading<TampilProgram?>();
  if (auth.isLoading && !auth.hasValue && !auth.hasError) return const AsyncLoading<TampilProgram?>();

  if (program.hasError) {
    final e = program.error!;
    if (_tolakIzin(e)) return const AsyncData<TampilProgram?>(null);
    return AsyncError<TampilProgram?>(e, program.stackTrace ?? StackTrace.empty);
  }
  final p = program.value;
  if (p == null) return const AsyncData<TampilProgram?>(null);
  // Galat membaca keanggotaan tidak boleh menyamar sebagai "bukan anggota": peran menentukan Meet, abstrak, dan tombol QR,
  // jadi yang hilang tanpa kabar akan tampak seperti kelas tanpa Meet. Layar menampilkan galat dan tombol "Coba lagi".
  if (anggota.hasError) return AsyncError<TampilProgram?>(anggota.error!, anggota.stackTrace ?? StackTrace.empty);
  final k = anggota.value;
  final uid = auth.value?.uid ?? pengguna.value?.uid ?? '';
  return AsyncData(
    TampilProgram(program: p, uid: uid, admin: pengguna.value?.admin ?? false, anggota: k != null && k.programId == pid ? k : null),
  );
});

/// Program yang dipilih admin bila akunnya tidak punya keanggotaan (null = program asli terbit yang terbaru).
class PilihanProgramAdmin extends Notifier<String?> {
  @override
  String? build() => null;

  void pilih(String? id) => state = id;
}

final pilihanProgramAdminProvider = NotifierProvider<PilihanProgramAdmin, String?>(PilihanProgramAdmin.new);
