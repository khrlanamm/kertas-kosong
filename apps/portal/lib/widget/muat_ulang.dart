import 'package:material_ui/material_ui.dart';

import '../layanan/batas_tulis.dart';
import '../util/bimbel/suntingan_belum_disimpan.dart' show PenandaSuntingan;
import '../util/periksa_versi.dart' show muatUlangHalaman;
import '../util/tahan_tutup.dart';
import 'umum.dart';

final RegExp _formDaftar = RegExp(r'^/program/[^/]+/daftar/[^/]+/?$');

/// Memuat ulang portal sesudah orangnya menekan **Muat ulang**. Bila ada isian yang belum disimpan atau belum terkirim, atau ia sedang
/// di formulir pendaftaran, ditanyakan dulu di atas [context]. [lokasi] adalah jalur halaman yang terbuka.
Future<void> muatUlangPortal(
  BuildContext? context,
  PenandaSuntingan penanda, {
  required String? lokasi,
  void Function() muatUlang = muatUlangHalaman,
}) async {
  final tertunda = tulisanTertunda.value > 0;
  final hilang = tertunda || penanda.ada;
  if (context != null && (hilang || _formDaftar.hasMatch(lokasi ?? ''))) {
    final setuju = await penanda.tanya(
      () => konfirmasi(
        context,
        judul: 'Muat ulang sekarang?',
        isi: tertunda
            ? 'Ada perubahan yang belum terkirim ke server. Memuat ulang sekarang akan menghapusnya.'
            : hilang
            ? 'Perubahan yang belum disimpan akan hilang.'
            : 'Jawaban yang sudah kamu ketik tetap ada. Berkas yang baru dipilih perlu dipilih lagi.',
        ya: 'Muat ulang',
        bahaya: hilang,
      ),
    );
    if (!setuju) return;
  }
  // Sudah ditanya di sini; tanpa ini browser bertanya sekali lagi.
  lepasSemuaTahan();
  muatUlang();
}
