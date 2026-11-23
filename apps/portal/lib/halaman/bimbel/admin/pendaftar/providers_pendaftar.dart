import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../layanan/bimbel/repo_bimbel.dart' show CatatanInternal;
import '../../../../util/unduh.dart';

// Provider milik langkah Pendaftar. Dapat di-override di tes.

Duration? _tanpaUlang(int percobaan, Object galat) => null;

/// Kunci catatan internal satu pendaftar.
typedef KunciCatatan = ({String programId, String uid});

/// Catatan internal satu pendaftar (hanya admin); null bila belum ada. Dilepas saat panel detail ditutup.
final catatanInternalPendaftarProvider = StreamProvider.autoDispose.family<CatatanInternal?, KunciCatatan>(
  (ref, kunci) => ref.watch(repoBimbelProvider).pantauCatatanInternal(kunci.programId, kunci.uid),
  retry: _tanpaUlang,
);

/// Fungsi unduh berkas teks. Di tes diganti supaya isi unduhan bisa diperiksa tanpa peramban.
typedef UnduhTeks = Future<void> Function(String namaBerkas, String isi, {String mime});

final unduhTeksProvider = Provider<UnduhTeks>((ref) => unduhTeks);
