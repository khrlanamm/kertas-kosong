import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../widget/umum.dart';

/// Catatan editor yang sedang punya perubahan belum disimpan. Editor menulisnya ([atur], [lepas]); `GoRoute.onExit` membacanya
/// ([tanyaBuangSuntingan]) untuk menahan navigasi yang tidak lewat tombol kembali editor: Back peramban, alamat yang diketik,
/// dan `go()` dari menu.
///
/// Sengaja objek biasa, bukan state Riverpod: tidak ada widget yang perlu dibangun ulang olehnya, dan editor harus bisa
/// melepas tandanya di `dispose` (saat pohon widget sedang difinalisasi, provider tidak boleh diubah). Tanda dipegang per
/// pemilik supaya editor lama yang baru di-dispose tidak menghapus tanda editor baru yang sudah terpasang.
class PenandaSuntingan {
  final Set<Object> _pemilik = {};

  /// Dialog konfirmasi sedang terbuka; permintaan keluar berikutnya ditolak supaya dialog tidak bertumpuk.
  bool _bertanya = false;

  /// Ada editor dengan perubahan yang belum disimpan.
  bool get ada => _pemilik.isNotEmpty;

  /// [pemilik] (State editor) melaporkan keadaannya saat ini.
  void atur(Object pemilik, bool berubah) {
    if (berubah) {
      _pemilik.add(pemilik);
    } else {
      _pemilik.remove(pemilik);
    }
  }

  /// Perubahan [pemilik] sudah disimpan atau dibuang, atau editornya ditutup.
  void lepas(Object pemilik) => _pemilik.remove(pemilik);
}

final suntinganBelumDisimpanProvider = Provider<PenandaSuntingan>((ref) => PenandaSuntingan());

/// `GoRoute.onExit` rute editor. Mengembalikan false (navigasi dibatalkan) bila ada perubahan belum disimpan dan pengguna
/// memilih tetap di halaman.
///
/// Pengalihan gerbang tidak ditahan: bila pengalihan tingkat atas router sendiri menolak alamat editor ini (keluar akun,
/// email belum terverifikasi, profil atau keanggotaan hilang), pengguna memang tidak boleh lagi di sini, jadi keluar tanpa
/// dialog. Tombol kembali editor sudah bertanya sendiri dan melepas tandanya sebelum bernavigasi, jadi tidak ada dialog ganda.
Future<bool> tanyaBuangSuntingan(BuildContext context, GoRouterState state) async {
  final penanda = ProviderScope.containerOf(context, listen: false).read(suntinganBelumDisimpanProvider);
  if (!penanda.ada) return true;
  final router = GoRouter.maybeOf(context);
  if (router != null) {
    final tujuan = await router.configuration.topRedirect(context, state);
    if (tujuan != null) return true;
    if (!context.mounted) return true;
  }
  if (penanda._bertanya) return false;
  penanda._bertanya = true;
  try {
    return await konfirmasi(
      context,
      judul: 'Buang perubahan?',
      isi: 'Perubahan yang belum disimpan akan hilang.',
      ya: 'Buang',
      bahaya: true,
    );
  } finally {
    penanda._bertanya = false;
  }
}
