import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/bimbel/model_presensi.dart';
import '../../../../data/bimbel/providers_bimbel.dart';

/// Program dan kelas (null = Semua) yang dibaca papan peringkat.
typedef KunciPeringkat = ({String programId, String? kelas});

/// Skor program dibaca SEKALI (maksimal 300 baris, poin menurun). Segarkan dengan `ref.invalidate`.
final peringkatAdminProvider = FutureProvider.autoDispose.family<List<Skor>, KunciPeringkat>(
  (ref, kunci) => ref.watch(repoBimbelProvider).ambilPeringkat(kunci.programId, kelas: kunci.kelas),
  retry: (_, _) => null,
);
