import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/providers.dart';
import '../layanan/batas_tulis.dart' show tulisanTertunda;
import '../util/bimbel/draf_form.dart' show awalanKunciDraf, penyimpanDrafProvider;
import '../util/bimbel/suntingan_belum_disimpan.dart';
import 'umum.dart' show konfirmasi;

/// Aksi tombol **Keluar**. Penjaga rute sengaja tidak menahan orang yang akunnya keluar (`tanyaBuangSuntingan`), jadi perubahan
/// yang belum disimpan, di halaman ini atau di halaman di bawahnya, ditanyakan di sini. Begitu juga simpanan yang belum sampai di
/// server: antreannya milik akun ini, jadi sesudah keluar tidak ada lagi yang mengirimnya. Draf formulir pendaftaran dihapus dari
/// browser saat keluar, jadi itu juga ditanyakan. Formulirnya sengaja tidak memasang penanda suntingan: penanda itu juga menahan
/// muat ulang, padahal drafnya selamat.
///
/// [tetapKeTujuan]: akun berikutnya tetap dibawa ke tautan pendaftaran yang tadi dibuka (`LayananAuth.keluarTetapKeTujuan`).
Future<void> keluarAkun(BuildContext context, WidgetRef ref, {bool tetapKeTujuan = false}) async {
  // Dibaca sebelum menunggu: halamannya bisa sudah tertutup saat pertanyaannya dijawab.
  final auth = ref.read(layananAuthProvider);
  final penanda = ref.read(suntinganBelumDisimpanProvider);
  final tertunda = tulisanTertunda.value > 0;
  final adaDraf = _adaDrafPendaftaran(ref);
  if (tertunda || penanda.ada || adaDraf) {
    final keluar = await penanda.tanya(
      () => konfirmasi(
        context,
        judul: !tertunda && penanda.ada ? 'Keluar tanpa menyimpan?' : 'Keluar sekarang?',
        isi: [
          if (tertunda) 'Ada perubahan yang belum terkirim ke server. Keluar sekarang akan menghapusnya.' else if (penanda.ada) 'Perubahan yang belum disimpan akan hilang.',
          if (adaDraf) 'Jawaban pendaftaran yang belum dikirim akan dihapus dari browser ini.',
        ].join(' '),
        ya: 'Keluar',
        bahaya: true,
      ),
    );
    if (!keluar) return;
  }
  await (tetapKeTujuan ? auth.keluarTetapKeTujuan() : auth.keluar());
}

/// Browser ini menyimpan jawaban pendaftaran akun ini yang belum dikirim. Penyimpanan yang tidak terbaca tidak menghalangi Keluar.
bool _adaDrafPendaftaran(WidgetRef ref) {
  try {
    final uid = ref.read(authProvider).value?.uid;
    return uid != null && ref.read(penyimpanDrafProvider).kunciBerawalan('$awalanKunciDraf$uid/').isNotEmpty;
  } catch (_) {
    return false;
  }
}
