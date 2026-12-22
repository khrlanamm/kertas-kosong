import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show SystemNavigator;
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
///
/// Tiap tanda boleh punya lingkup: `matchedLocation` rute pemiliknya (mis. `/admin/ujian/u1`). Rute bertingkat menjalankan
/// `onExit` setiap rute yang ditinggalkan, dari yang terdalam; dengan lingkup, `onExit` editor tryout tidak ikut bertanya
/// atas suntingan editor soal di rute anaknya (dan sebaliknya), jadi dialog tidak muncul dua kali. Tanda tanpa lingkup
/// berlaku di rute mana pun (perilaku lama).
class PenandaSuntingan {
  /// Pemilik yang punya perubahan, beserta lingkupnya (null = semua rute).
  final Map<Object, String?> _pemilik = {};

  /// Dialog konfirmasi sedang terbuka; permintaan keluar berikutnya ditolak supaya dialog tidak bertumpuk.
  bool _bertanya = false;

  /// Tampilkan [dialog] konfirmasi buang milik tombol kembali editor, selagi tidak ada dialog lain dari sini. Tanpa ini Back
  /// peramban saat dialog tombol kembali terbuka menumpuk dialog kedua di atasnya.
  Future<bool> tanya(Future<bool> Function() dialog) async {
    if (_bertanya) return false;
    _bertanya = true;
    try {
      return await dialog();
    } finally {
      _bertanya = false;
    }
  }

  /// Ada editor dengan perubahan yang belum disimpan.
  bool get ada => _pemilik.isNotEmpty;

  /// Ada perubahan yang belum disimpan milik rute di [lokasi] (`matchedLocation`): tanda tanpa lingkup, atau yang
  /// lingkupnya sama dengan [lokasi].
  bool adaDi(String lokasi) => _pemilik.values.any((l) => l == null || l == lokasi);

  /// [pemilik] (State editor) melaporkan keadaannya saat ini. [lingkup] = `matchedLocation` rute editornya; null bila
  /// tanda berlaku di rute mana pun.
  void atur(Object pemilik, bool berubah, {String? lingkup}) {
    if (berubah) {
      _pemilik[pemilik] = lingkup;
    } else {
      _pemilik.remove(pemilik);
    }
  }

  /// Perubahan [pemilik] sudah disimpan atau dibuang, atau editornya ditutup.
  void lepas(Object pemilik) => _pemilik.remove(pemilik);
}

final suntinganBelumDisimpanProvider = Provider<PenandaSuntingan>((ref) => PenandaSuntingan());

/// Seperti [suntinganBelumDisimpanProvider], untuk subtes tryout yang sedang dikerjakan ([tanyaTinggalkanPengerjaan]).
final pengerjaanBerjalanProvider = Provider<PenandaSuntingan>((ref) => PenandaSuntingan());

/// `GoRoute.onExit` rute editor. Mengembalikan false (navigasi dibatalkan) bila ada perubahan belum disimpan milik rute
/// yang ditinggalkan ([PenandaSuntingan.adaDi]) dan pengguna memilih tetap di halaman.
///
/// Pengalihan gerbang tidak ditahan: bila pengalihan tingkat atas router sendiri menolak alamat editor ini (keluar akun,
/// email belum terverifikasi, profil atau keanggotaan hilang), pengguna memang tidak boleh lagi di sini, jadi keluar tanpa
/// dialog. Tombol kembali editor sudah bertanya sendiri dan melepas tandanya sebelum bernavigasi, jadi tidak ada dialog ganda.
Future<bool> tanyaBuangSuntingan(BuildContext context, GoRouterState state) => _tanya(
  context,
  state,
  suntinganBelumDisimpanProvider,
  judul: 'Buang perubahan?',
  isi: 'Perubahan yang belum disimpan akan hilang.',
  ya: 'Buang',
);

/// `GoRoute.onExit` pengerjaan subtes: Back peramban atau usapan kembali tidak boleh diam-diam mengeluarkan peserta selagi
/// waktunya berjalan. Aturan pengalihannya sama dengan [tanyaBuangSuntingan].
Future<bool> tanyaTinggalkanPengerjaan(BuildContext context, GoRouterState state) => _tanya(
  context,
  state,
  pengerjaanBerjalanProvider,
  judul: 'Tinggalkan pengerjaan?',
  isi: 'Waktu subtes tetap berjalan. Jawaban yang sudah tersimpan tidak hilang, dan kamu bisa melanjutkan selama waktunya masih ada.',
  ya: 'Tinggalkan',
);

Future<bool> _tanya(
  BuildContext context,
  GoRouterState state,
  Provider<PenandaSuntingan> sumber, {
  required String judul,
  required String isi,
  required String ya,
}) async {
  final penanda = ProviderScope.containerOf(context, listen: false).read(sumber);
  if (!penanda.adaDi(state.matchedLocation)) return true;
  final router = GoRouter.maybeOf(context);
  if (router != null) {
    final tujuan = await router.configuration.topRedirect(context, state);
    if (tujuan != null) return true;
    if (!context.mounted) return true;
  }
  final keluar = await penanda.tanya(() => konfirmasi(context, judul: judul, isi: isi, ya: ya, bahaya: true));
  if (!keluar && router != null) _kembalikanAlamat(router);
  return keluar;
}

/// Back peramban sudah memundurkan riwayat dan alamat sebelum `onExit` dipanggil, dan go_router tidak mengembalikannya bila
/// navigasinya dibatalkan. Tanpa ini alamat menunjuk halaman sebelumnya, dan Back berikutnya melompati satu halaman.
void _kembalikanAlamat(GoRouter router) {
  if (!kIsWeb) return;
  final info = router.routeInformationParser.restoreRouteInformation(router.routerDelegate.currentConfiguration);
  if (info == null || info.uri.path == Uri.base.path) return;
  unawaited(SystemNavigator.routeInformationUpdated(uri: info.uri, state: info.state));
}
