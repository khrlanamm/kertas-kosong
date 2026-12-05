import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../layanan/bimbel/hasil_fungsi.dart';
import '../../layanan/bimbel/repo_sertifikat.dart';
import 'model_sertifikat.dart';
import 'providers_bimbel.dart';

// Provider sertifikat: daftar milik sendiri (pemegang), data verifikasi publik (tanpa login), dan bacaan admin lewat
// `kelolaKabar` (calon dan daftar sertifikat program). Seperti provider bimbel lain: tanpa ulang otomatis saat galat.

Duration? _tanpaUlang(int percobaan, Object galat) => null;

/// Repo sertifikat; diganti di tes.
final repoSertifikatProvider = Provider<RepoSertifikat>((ref) => RepoSertifikat(FirebaseFirestore.instance));

/// Sertifikat milik akun yang sedang masuk, terbaru dulu (paling banyak 50). Pendengar hanya dibuka selama ada akun.
final sertifikatSayaProvider = StreamProvider.autoDispose<List<Sertifikat>>(
  (ref) => alirAkun(ref, () => ref.watch(repoSertifikatProvider).pantauSertifikatSaya(ref.watch(uidAktifProvider)!)),
  retry: _tanpaUlang,
);

/// Data verifikasi publik satu kode (bentuk tersimpan); null bila tidak ada. Tidak bergantung pada akun: halaman
/// verifikasi dibuka siapa pun yang memindai QR, juga tanpa login.
final verifikasiProvider = FutureProvider.autoDispose.family<Verifikasi?, String>(
  (ref, kode) => ref.watch(repoSertifikatProvider).ambilVerifikasi(kode),
  retry: _tanpaUlang,
);

/// Calon penerima sertifikat program (admin), dibaca sekali per pembukaan langkah Sertifikat.
final calonSertifikatProvider = FutureProvider.autoDispose.family<HasilCalonSertifikat, String>(
  (ref, pid) => ref.watch(fungsiBimbelProvider).sertifikatCalon(pid),
  retry: _tanpaUlang,
);

/// Semua sertifikat program beserta tautan berkasnya (admin).
final daftarSertifikatProvider = FutureProvider.autoDispose.family<HasilDaftarSertifikat, String>(
  (ref, pid) => ref.watch(fungsiBimbelProvider).sertifikatDaftar(pid),
  retry: _tanpaUlang,
);
