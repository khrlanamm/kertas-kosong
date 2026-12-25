import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/bimbel/model_anggota.dart' show PendaftarProgram;
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../data/model.dart' show Pengguna;
import '../../../../layanan/bimbel/repo_bimbel.dart' show CatatanInternal;
import '../../../../util/unduh.dart';
import 'saring.dart' show IdentitasPeserta, identitasPeserta, sekolahAtauKampus;

// Provider milik langkah Pendaftar. Dapat di-override di tes.

Duration? _tanpaUlang(int percobaan, Object galat) => null;

/// Kunci satu pendaftar.
typedef KunciPendaftar = ({String programId, String uid});

/// Satu pendaftar dari dokumennya sendiri; null bila tidak ada. Untuk orang yang tidak termuat karena daftarnya terpotong batas.
final satuPendaftarProvider = StreamProvider.autoDispose.family<PendaftarProgram?, KunciPendaftar>(
  (ref, kunci) => ref.watch(repoBimbelProvider).pantauPendaftarSaya(kunci.programId, kunci.uid),
  retry: _tanpaUlang,
);

/// Catatan internal satu pendaftar (hanya admin); null bila belum ada. Dilepas saat panel detail ditutup.
final catatanInternalPendaftarProvider = StreamProvider.autoDispose.family<CatatanInternal?, KunciPendaftar>(
  (ref, kunci) => ref.watch(repoBimbelProvider).pantauCatatanInternal(kunci.programId, kunci.uid),
  retry: _tanpaUlang,
);

/// Profil terbaru akun satu pendaftar (A-181); null bila akunnya sudah tidak ada. Dilepas saat panel detail ditutup.
final profilTerbaruPendaftarProvider = StreamProvider.autoDispose.family<Pengguna?, String>(
  (ref, uid) => ref.watch(repoBimbelProvider).pantauProfilTerbaru(uid),
  retry: _tanpaUlang,
);

/// Sekolah atau kampus pendaftar program menurut uid, tanpa yang kosong: pembeda dua orang bernama sama di langkah Sertifikat. Kosong
/// selama daftarnya belum termuat atau gagal dimuat, dan yang tampil namanya saja.
final sekolahPendaftarProvider = Provider.autoDispose.family<Map<String, String>, String>(
  (ref, programId) => {
    for (final d in ref.watch(pendaftarProgramProvider(programId)).value ?? const <PendaftarProgram>[])
      if (sekolahAtauKampus(d) case final s when s.isNotEmpty) d.uid: s,
  },
);

/// Pengenal peserta diterima menurut uid untuk langkah Peringkat ([identitasPeserta]). Kosong selama daftarnya belum termuat atau
/// gagal dimuat, dan yang tampil nama di papannya saja.
final identitasPesertaProvider = Provider.autoDispose.family<Map<String, IdentitasPeserta>, String>(
  (ref, programId) => identitasPeserta(ref.watch(pendaftarProgramProvider(programId)).value ?? const <PendaftarProgram>[]),
);

/// Fungsi unduh berkas teks. Di tes diganti supaya isi unduhan bisa diperiksa tanpa peramban.
typedef UnduhTeks = Future<void> Function(String namaBerkas, String isi, {String mime});

final unduhTeksProvider = Provider<UnduhTeks>((ref) => unduhTeks);
