import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/bimbel/providers_bimbel.dart' show jamServerProvider;
import '../data/providers.dart' show penggunaProvider;
import '../util/profil.dart';
import '../util/tutup_popup.dart';
import 'rute_path.dart';
import 'tentukan_redirect.dart' show keDariAlamat;
import 'tujuan_daftar.dart';

/// Buka [rute] (jalur tanpa query) di atas halaman yang tampil, untuk tombol di bilah atas. Tidak berbuat apa-apa bila halaman itu
/// sendiri yang sedang tampil: halaman kedua yang sama menutupi isian yang belum disimpan dan membuat Kembali harus ditekan dua
/// kali.
///
/// Selama gerbang Lengkapi profil menahan akun ini (A-161), [rute] dibuka dengan `go`: gerbang mengembalikan orangnya ke formulir
/// yang sama beserta isiannya, dan membuka [rute] sesudah profilnya lengkap. `push` menumpuk formulir kedua yang kosong di atasnya.
/// Formulir yang sedang membawa orangnya ke suatu pendaftaran tetap menuju ke sana.
void bukaDiAtas(GoRouter router, WidgetRef ref, String rute) {
  if (router.state.uri.path == rute) return;
  final p = ref.read(penggunaProvider).value;
  final ditahan = !(p?.admin ?? false) && periksaProfil(p?.isiProfil, ref.read(jamServerProvider).sekarang()).isNotEmpty;
  if (!ditahan) {
    router.push(rute);
    return;
  }
  // `uri` konfigurasi menyebut halaman dasar, di bawah halaman yang dibuka dengan push.
  final dasar = router.routerDelegate.currentConfiguration.uri;
  final mendaftar = dasar.path == Rute.lengkapiProfil && tujuanDaftar(keDariAlamat(dasar)) != null;
  router.go(mendaftar ? dasar.toString() : rute);
}

/// Menunggu sampai halaman [context] teratas: langsung, atau begitu halaman yang dibuka di atasnya ([bukaDiAtas]) ditutup. Popup di atas
/// halaman ini ikut ditutup. False bila halaman ini sudah dibuang.
///
/// Panggil sebelum meninggalkan halaman sesudah menunggu server. `pop` dan `go` mengenai yang teratas, dan jawaban simpanan yang
/// tertunda bisa datang selagi orangnya sudah membuka Profil atau Kabar.
Future<bool> tungguTeratas(BuildContext context) async {
  final router = GoRouter.of(context);
  final delegasi = router.routerDelegate;
  final kunci = GoRouterState.of(context).pageKey;
  bool teratas() => router.state.pageKey == kunci;
  if (!teratas()) {
    final tunggu = Completer<void>();
    // Sesudah frame: halaman yang ikut ditinggalkan baru dibuang di frame berikutnya.
    void periksa() => WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!tunggu.isCompleted && (!context.mounted || teratas())) tunggu.complete();
      })
      ..ensureVisualUpdate();
    delegasi.addListener(periksa);
    await tunggu.future;
    delegasi.removeListener(periksa);
  }
  if (!context.mounted) return false;
  tutupPopup(Navigator.of(context));
  tutupPopup(delegasi.navigatorKey.currentState);
  return true;
}
