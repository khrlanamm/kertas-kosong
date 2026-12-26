import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_bank.dart';
import '../../../data/bimbel/model_kabar.dart';
import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/model_sertifikat.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/bimbel/providers_kabar.dart' show kabarProgramSayaProvider;
import '../../../data/bimbel/providers_sertifikat.dart' show sertifikatSayaProvider;
import '../../../data/model.dart';
import '../../../data/providers.dart';
import '../../../util/bimbel/peringkat.dart';
import '../../../util/unduh.dart';
import '../banksoal/penyedia_bank.dart' show bankSoalSayaProvider;

// Penyedia data layar "Data saya": satu `DataSaya` yang menggabungkan semua data milik akun yang sedang masuk. Setiap
// bagian membawa keadaan memuat, galat, dan datanya sendiri (AsyncValue), supaya layar bisa menampilkan tiap bagian
// secara terpisah dan unduhan hanya berisi apa yang benar-benar sudah termuat. Provider dasar semuanya di-override di tes.
//
// Semua provider per program di sini `autoDispose`, dan `dataSayaProvider` juga: begitu layar ditutup, listener Firestore
// (isinya data pribadi) dilepas dan daftar skor dibuang. Membuka layar lagi membaca data baru.

/// Kunci data per program milik satu akun.
typedef KunciSaya = ({String pid, String uid});

Duration? _tanpaUlang(int percobaan, Object galat) => null;

/// Pendaftaran milik [KunciSaya.uid] di satu program (semua peran); null bila tidak ada.
final pendaftarProgramSayaProvider = StreamProvider.autoDispose.family<PendaftarProgram?, KunciSaya>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauPendaftarSaya(k.pid, k.uid),
  retry: _tanpaUlang,
);

final skorProgramSayaProvider = StreamProvider.autoDispose.family<Skor?, KunciSaya>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauSkorSaya(k.pid, k.uid),
  retry: _tanpaUlang,
);

final absenProgramSayaProvider = StreamProvider.autoDispose.family<List<Absen>, KunciSaya>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauAbsenSaya(k.pid, k.uid),
  retry: _tanpaUlang,
);

final koreksiProgramSayaProvider = StreamProvider.autoDispose.family<List<Koreksi>, KunciSaya>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauKoreksiSaya(k.pid, k.uid),
  retry: _tanpaUlang,
);

final hadiahProgramSayaProvider = StreamProvider.autoDispose.family<List<Hadiah>, KunciSaya>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauHadiahSaya(k.pid, k.uid),
  retry: _tanpaUlang,
);

final abstrakProgramSayaProvider = StreamProvider.autoDispose.family<List<Abstrak>, KunciSaya>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauAbstrakSaya(k.pid, k.uid),
  retry: _tanpaUlang,
);

/// Jawaban formulir kabar milik [KunciSaya.uid] di satu program. Pemilik boleh membacanya apa pun status pendaftarannya.
final jawabanKabarProgramSayaProvider = StreamProvider.autoDispose.family<List<JawabanKabar>, KunciSaya>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauJawabanSaya(k.pid, k.uid),
  retry: _tanpaUlang,
);

/// Status baca kabar (`bacaanKabar/{uid}`); null bila belum pernah ditulis.
final bacaanKabarSayaProvider = StreamProvider.autoDispose.family<BacaanKabar?, String>(
  (ref, uid) => ref.watch(repoBimbelProvider).pantauBacaanKabar(uid),
  retry: _tanpaUlang,
);

/// Satu jawaban formulir kabar milik saya, dengan kabarnya bila masih terbaca (untuk judul, label pertanyaan, dan label
/// opsi). [kabar] null bila kabar sudah ditarik atau dihapus, atau saya bukan lagi anggota diterima program itu.
class JawabanKabarSaya {
  const JawabanKabarSaya({required this.programId, required this.jawaban, this.kabar});

  final String programId;
  final JawabanKabar jawaban;
  final Kabar? kabar;
}

/// Daftar skor program (dibaca sekali per pembukaan layar) untuk menghitung peringkat sendiri. Disegarkan dengan
/// [muatUlangPeringkat] (tombol "Perbarui peringkat").
final peringkatProgramProvider = FutureProvider.autoDispose.family<List<Skor>, String>(
  (ref, pid) => ref.watch(repoBimbelProvider).ambilPeringkat(pid),
  retry: _tanpaUlang,
);

/// Fungsi pengunduh berkas teks; di-override di tes karena unduhan hanya ada di web.
typedef Pengunduh = Future<void> Function(String namaBerkas, String isi, {String mime});

final pengunduhProvider = Provider<Pengunduh>((ref) => unduhTeks);

/// Semua data milik akun ini yang tampil di "Data saya".
class DataSaya {
  const DataSaya({
    required this.uid,
    required this.pengguna,
    required this.keanggotaan,
    this.program,
    required this.pendaftar,
    required this.skor,
    required this.peringkat,
    required this.absen,
    required this.koreksi,
    this.hadiah = const AsyncData<List<Hadiah>>([]),
    required this.abstrak,
    required this.tryout,
    this.judulUjian = const {},
    required this.pendaftaranLain,
    this.programLain = const {},
    this.slotStaf = const AsyncData<List<Slot>>([]),
    this.soalBank = const AsyncData<List<SoalBank>>([]),
    this.jawabanKabar = const AsyncData<List<JawabanKabarSaya>>([]),
    this.bacaanKabar = const AsyncData<BacaanKabar?>(null),
    this.sertifikat = const AsyncData<List<Sertifikat>>([]),
  });

  final String? uid;
  final AsyncValue<Pengguna?> pengguna;
  final AsyncValue<Keanggotaan?> keanggotaan;

  /// Program keanggotaan; null bila tidak terbaca (mis. draf atau sedang dihapus). Tidak pernah memblokir layar.
  final ProgramBimbel? program;
  final AsyncValue<PendaftarProgram?> pendaftar;
  final AsyncValue<Skor?> skor;
  final AsyncValue<List<Skor>> peringkat;
  final AsyncValue<List<Absen>> absen;
  final AsyncValue<List<Koreksi>> koreksi;

  /// Hadiah kampanye poin yang diterima.
  final AsyncValue<List<Hadiah>> hadiah;
  final AsyncValue<List<Abstrak>> abstrak;
  final AsyncValue<List<Sesi>> tryout;

  /// Judul tryout menurut id, untuk label.
  final Map<String, String> judulUjian;

  /// Pendaftaran di program lain (seminar, atau yang tidak diterima sehingga tidak punya keanggotaan).
  final AsyncValue<List<PendaftarProgram>> pendaftaranLain;
  final Map<String, ProgramBimbel> programLain;

  /// Slot tim pengajar yang memuat nama saya (tentor atau fasilitator yang sudah diterima), tempat nama lengkap saya
  /// tampil bagi semua akun portal. Kosong untuk akun lain.
  final AsyncValue<List<Slot>> slotStaf;

  /// Soal bank yang saya tulis (tentor atau admin, A-173). Kosong untuk akun yang tidak pernah menulis soal.
  final AsyncValue<List<SoalBank>> soalBank;

  /// Jawaban formulir kabar di semua program tempat saya pernah mendaftar, terbaru di atas.
  final AsyncValue<List<JawabanKabarSaya>> jawabanKabar;

  /// Status baca kabar: kapan halaman Kabar terakhir dibuka dan popup yang sudah dikonfirmasi.
  final AsyncValue<BacaanKabar?> bacaanKabar;

  /// Sertifikat milik saya, terbaru dulu (tanpa tautan berkas: tautan hanya diberikan saat sertifikat dibuka).
  final AsyncValue<List<Sertifikat>> sertifikat;

  /// Judul program [pid] bila terbaca, untuk label.
  String? judulProgram(String pid) {
    final p = pid == program?.id ? program : programLain[pid];
    return p == null || p.judul.isEmpty ? null : p.judul;
  }

  Keanggotaan? get anggota => keanggotaan.value;
  bool get punyaKeanggotaan => anggota != null;
  bool get peserta => anggota?.peran == PeranProgram.peserta;

  /// Peserta yang sudah diterima: hanya mereka yang punya poin, absen, koreksi, hadiah, dan abstrak.
  bool get pesertaDiterima => peserta && (anggota?.diterima ?? false);

  /// Tentor atau fasilitator (apa pun statusnya): punya bagian "Nama di tim pengajar".
  bool get staf => anggota?.peran.staf ?? false;

  /// Tentor (apa pun statusnya): punya bagian "Soal bank yang kamu tulis"; soal banknya tetap miliknya walau ia
  /// dikembalikan ke menunggu.
  bool get tentor => anggota?.peran == PeranProgram.tentor;

  bool get admin => pengguna.value?.admin ?? false;

  /// Kekurangan yang disebut apa adanya di layar dan di berkas unduhan (A-97): poin, hadir, koreksi, hadiah, dan abstrak peserta di
  /// program bimbel lain belum dibaca di sini. Null bila tidak pernah mendaftar sebagai peserta di sana.
  ///
  /// Bersyarat bila tidak ada yang sedang diterima: peserta yang diterima lalu ditolak tetap punya datanya, tetapi pendaftarannya tidak
  /// mencatat bahwa ia pernah diterima.
  String? get catatanProgramLain {
    final status = {
      for (final p in pendaftaranLain.value ?? const <PendaftarProgram>[])
        if (p.jenis == JenisProgram.bimbel && p.peran == PeranProgram.peserta) p.status,
    };
    if (status.isEmpty) return null;
    final isi = status.contains(StatusPendaftar.diterima)
        ? 'Poin, riwayat hadir, koreksi poin, hadiah poin, dan abstrak dari program bimbel lain yang pernah kamu ikuti'
        : 'Bila kamu pernah diterima di program bimbel lain, poin, riwayat hadir, koreksi poin, hadiah poin, dan abstrakmu di sana';
    return '$isi belum tampil di sini dan belum ikut terunduh. Kamu bisa memintanya lewat halaman kontak.';
  }

  /// Posisi di papan peringkat; null bila daftar skor belum ada atau gagal dimuat.
  PosisiSaya? get posisi {
    final daftar = peringkat.value;
    final id = uid;
    if (daftar == null || id == null) return null;
    return posisiSaya([for (final s in daftar) (uid: s.uid, nama: s.nama, poin: s.poin, hadir: s.hadir)], id);
  }

  List<(String, AsyncValue<Object?>)> get _bagian => [
    ('profil', pengguna),
    ('keanggotaan', keanggotaan),
    ('pendaftaran', pendaftar),
    ('poin', skor),
    ('riwayatHadir', absen),
    ('koreksiPoin', koreksi),
    ('hadiahPoin', hadiah),
    ('abstrak', abstrak),
    ('tryout', tryout),
    ('pendaftaranLain', pendaftaranLain),
    ('namaDiTimPengajar', slotStaf),
    ('soalBank', soalBank),
    ('jawabanFormulir', jawabanKabar),
    ('bacaanKabar', bacaanKabar),
    ('sertifikat', sertifikat),
  ];

  /// Masih ada bagian yang memuat. Peringkat tidak dihitung: ia tidak ikut diunduh.
  bool get masihMemuat => _bagian.any((b) => b.$2.isLoading);

  /// Nama bagian yang gagal dimuat.
  List<String> get bagianGagal => [
    for (final b in _bagian)
      if (b.$2.hasError) b.$1,
  ];
}

/// Menggabungkan semua provider data milik akun ini menjadi satu [DataSaya].
final dataSayaProvider = Provider.autoDispose<DataSaya>((ref) {
  final pengguna = ref.watch(penggunaProvider);
  final anggotaAsync = ref.watch(keanggotaanSayaProvider);
  final k = anggotaAsync.value;
  final uid = k?.uid ?? ref.watch(authProvider).value?.uid;
  final pid = k != null && k.programId.isNotEmpty ? k.programId : null;
  final kunci = pid == null || uid == null ? null : (pid: pid, uid: uid);
  final diterimaPeserta = k != null && k.diterima && k.peran == PeranProgram.peserta;
  final stafDiterima = k != null && k.diterima && k.peran.staf;

  AsyncValue<T> ambil<T>(bool aktif, AsyncValue<T> Function(KunciSaya) baca, T kosong) => aktif && kunci != null ? baca(kunci) : AsyncData<T>(kosong);

  final program = pid == null ? null : ref.watch(programBimbelProvider(pid)).value;

  // Pendaftaran di program lain: id program dari kueri lama (semua dokumen pendaftar milik uid), data lengkap dari model baru.
  final semua = ref.watch(pendaftaranSayaProvider);
  final programLain = <String, ProgramBimbel>{};
  final AsyncValue<List<PendaftarProgram>> lain = semua.when(
    skipLoadingOnRefresh: !semua.hasError,
    loading: () => const AsyncLoading<List<PendaftarProgram>>(),
    error: (e, st) => AsyncError<List<PendaftarProgram>>(e, st),
    data: (daftar) {
      if (uid == null) return const AsyncData<List<PendaftarProgram>>([]);
      final idLain = ({
        for (final p in daftar)
          if (p.programId.isNotEmpty && p.programId != pid) p.programId,
      }).toList()..sort();
      final hasil = <PendaftarProgram>[];
      Object? galat;
      StackTrace? jejak;
      var memuat = false;
      for (final id in idLain) {
        final pr = ref.watch(programBimbelProvider(id)).value;
        if (pr != null) programLain[id] = pr;
        final v = ref.watch(pendaftarProgramSayaProvider((pid: id, uid: uid)));
        // Belum ada isinya: dimuat pertama kali, atau dimuat ulang sesudah gagal ("Coba lagi").
        if (v.isLoading && !v.hasValue) {
          memuat = true;
        } else if (v.hasError) {
          galat ??= v.error;
          jejak ??= v.stackTrace;
        } else if (v.value != null) {
          hasil.add(v.value!);
        }
      }
      if (galat != null) return AsyncError<List<PendaftarProgram>>(galat, jejak ?? StackTrace.empty);
      if (memuat) return const AsyncLoading<List<PendaftarProgram>>();
      return AsyncData<List<PendaftarProgram>>(hasil);
    },
  );

  // Jawaban formulir kabar: semua program tempat saya pernah mendaftar (rules mengizinkan pemilik membaca jawabannya
  // sendiri apa pun statusnya). Kabarnya hanya dibaca di program tempat saya diterima, karena hanya itu yang boleh dibaca.
  final AsyncValue<List<JawabanKabarSaya>> jawabanKabar = semua.when(
    skipLoadingOnRefresh: !semua.hasError,
    loading: () => const AsyncLoading<List<JawabanKabarSaya>>(),
    error: (e, st) => AsyncError<List<JawabanKabarSaya>>(e, st),
    data: (daftar) {
      if (uid == null) return const AsyncData<List<JawabanKabarSaya>>([]);
      final idProgram = ({
        ?pid,
        for (final p in daftar)
          if (p.programId.isNotEmpty) p.programId,
      }).toList()..sort();
      final diterima = {
        if (k != null && k.diterima) ?pid,
        for (final p in daftar)
          if (p.status == StatusPendaftar.diterima && p.programId.isNotEmpty) p.programId,
      };
      final hasil = <JawabanKabarSaya>[];
      Object? galat;
      StackTrace? jejak;
      var memuat = false;
      for (final id in idProgram) {
        final v = ref.watch(jawabanKabarProgramSayaProvider((pid: id, uid: uid)));
        if (v.isLoading && !v.hasValue) {
          memuat = true;
          continue;
        }
        if (v.hasError) {
          galat ??= v.error;
          jejak ??= v.stackTrace;
          continue;
        }
        final jawaban = v.value ?? const <JawabanKabar>[];
        if (jawaban.isEmpty) continue;
        // Kabar yang masih dimuat belum dianggap tidak terbaca: judul dan label opsi menunggu. Kabar yang gagal dimuat menjadi
        // null dan jawabannya tampil sebagai kode.
        final kv = diterima.contains(id) ? ref.watch(kabarProgramSayaProvider(id)) : null;
        if (kv != null && kv.isLoading && !kv.hasValue) {
          memuat = true;
          continue;
        }
        final kabar = kv?.value;
        for (final j in jawaban) {
          final kb = kabar?.where((x) => x.id == j.kabarId);
          hasil.add(JawabanKabarSaya(programId: id, jawaban: j, kabar: kb == null || kb.isEmpty ? null : kb.first));
        }
      }
      if (galat != null) return AsyncError<List<JawabanKabarSaya>>(galat, jejak ?? StackTrace.empty);
      if (memuat) return const AsyncLoading<List<JawabanKabarSaya>>();
      final nol = DateTime.fromMillisecondsSinceEpoch(0);
      hasil.sort((a, b) => (b.jawaban.diperbarui ?? b.jawaban.dikirim ?? nol).compareTo(a.jawaban.diperbarui ?? a.jawaban.dikirim ?? nol));
      return AsyncData<List<JawabanKabarSaya>>(hasil);
    },
  );

  return DataSaya(
    uid: uid,
    pengguna: pengguna,
    keanggotaan: anggotaAsync,
    program: program,
    pendaftar: ambil<PendaftarProgram?>(true, (c) => ref.watch(pendaftarProgramSayaProvider(c)), null),
    skor: ambil<Skor?>(diterimaPeserta, (c) => ref.watch(skorProgramSayaProvider(c)), null),
    peringkat: diterimaPeserta && pid != null ? ref.watch(peringkatProgramProvider(pid)) : const AsyncData<List<Skor>>([]),
    absen: ambil<List<Absen>>(diterimaPeserta, (c) => ref.watch(absenProgramSayaProvider(c)), const []),
    koreksi: ambil<List<Koreksi>>(diterimaPeserta, (c) => ref.watch(koreksiProgramSayaProvider(c)), const []),
    hadiah: ambil<List<Hadiah>>(diterimaPeserta, (c) => ref.watch(hadiahProgramSayaProvider(c)), const []),
    abstrak: ambil<List<Abstrak>>(diterimaPeserta, (c) => ref.watch(abstrakProgramSayaProvider(c)), const []),
    tryout: ref.watch(sesiSayaProvider).akunIni,
    judulUjian: {
      for (final u in ref.watch(ujianTerbitProvider).value ?? const <Ujian>[]) u.id: u.judul,
    },
    pendaftaranLain: lain,
    programLain: programLain,
    slotStaf: stafDiterima ? ref.watch(slotSayaProvider) : const AsyncData<List<Slot>>([]),
    soalBank: ref.watch(bankSoalSayaProvider).akunIni,
    jawabanKabar: jawabanKabar,
    bacaanKabar: uid == null ? const AsyncData<BacaanKabar?>(null) : ref.watch(bacaanKabarSayaProvider(uid)),
    sertifikat: uid == null ? const AsyncData<List<Sertifikat>>([]) : ref.watch(sertifikatSayaProvider),
  );
});

/// Baca ulang daftar skor program [pid] untuk menghitung peringkat (dipakai tombol "Perbarui peringkat").
void muatUlangPeringkat(WidgetRef ref, String pid) => ref.invalidate(peringkatProgramProvider(pid));

/// Muat ulang semua bagian (dipakai tombol "Coba lagi"). Profil hanya dibaca ulang bila ia sendiri yang gagal: gerbang ikut
/// menunggu pembacaannya.
void muatUlangDataSaya(WidgetRef ref, DataSaya d) {
  if (d.pengguna.hasError) ref.invalidate(penggunaProvider);
  ref.invalidate(keanggotaanSayaProvider);
  ref.invalidate(sesiSayaProvider);
  ref.invalidate(pendaftaranSayaProvider);
  final id = d.uid;
  final pid = d.anggota?.programId;
  if (id != null && pid != null && pid.isNotEmpty) {
    final c = (pid: pid, uid: id);
    ref.invalidate(skorProgramSayaProvider(c));
    ref.invalidate(absenProgramSayaProvider(c));
    ref.invalidate(koreksiProgramSayaProvider(c));
    ref.invalidate(hadiahProgramSayaProvider(c));
    ref.invalidate(abstrakProgramSayaProvider(c));
    muatUlangPeringkat(ref, pid);
    ref.invalidate(slotProgramProvider(pid));
  }
  if (id != null) {
    // Admin menulis soal tanpa keanggotaan program, jadi tidak bergantung pada [pid].
    ref.invalidate(bankSoalSayaProvider);
    // Semua program sekaligus: bila pendaftaran di program lain gagal dimuat, daftar programnya tidak ada di [d].
    ref.invalidate(pendaftarProgramSayaProvider);
    ref.invalidate(jawabanKabarProgramSayaProvider);
    ref.invalidate(kabarProgramSayaProvider);
    ref.invalidate(bacaanKabarSayaProvider(id));
    ref.invalidate(sertifikatSayaProvider);
  }
}

/// Segarkan daftar pendaftaran sesudah satu pendaftaran dihapus: daftar id program dan dokumen pendaftar di program itu.
void muatUlangPendaftaran(WidgetRef ref, {required String uid, required String programId}) {
  ref.invalidate(pendaftaranSayaProvider);
  ref.invalidate(pendaftarProgramSayaProvider((pid: programId, uid: uid)));
}
