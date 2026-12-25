import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/providers.dart';
import '../layanan/batas_tulis.dart' show tulisanTertunda;
import '../util/bimbel/suntingan_belum_disimpan.dart';
import 'umum.dart' show konfirmasi;

/// Aksi tombol **Keluar**. Penjaga rute sengaja tidak menahan orang yang akunnya keluar (`tanyaBuangSuntingan`), jadi perubahan
/// yang belum disimpan, di halaman ini atau di halaman di bawahnya, ditanyakan di sini. Begitu juga simpanan yang belum sampai di
/// server: antreannya milik akun ini, jadi sesudah keluar tidak ada lagi yang mengirimnya.
///
/// [tetapKeTujuan]: akun berikutnya tetap dibawa ke tautan pendaftaran yang tadi dibuka (`LayananAuth.keluarTetapKeTujuan`).
Future<void> keluarAkun(BuildContext context, WidgetRef ref, {bool tetapKeTujuan = false}) async {
  // Dibaca sebelum menunggu: halamannya bisa sudah tertutup saat pertanyaannya dijawab.
  final auth = ref.read(layananAuthProvider);
  final penanda = ref.read(suntinganBelumDisimpanProvider);
  final tertunda = tulisanTertunda.value > 0;
  if (tertunda || penanda.ada) {
    final keluar = await penanda.tanya(
      () => konfirmasi(
        context,
        judul: tertunda ? 'Keluar sekarang?' : 'Keluar tanpa menyimpan?',
        isi: tertunda ? 'Ada perubahan yang belum terkirim ke server. Keluar sekarang akan menghapusnya.' : 'Perubahan yang belum disimpan akan hilang.',
        ya: 'Keluar',
        bahaya: true,
      ),
    );
    if (!keluar) return;
  }
  await (tetapKeTujuan ? auth.keluarTetapKeTujuan() : auth.keluar());
}
