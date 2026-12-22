import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Tutup dialog, lembar bawah, dan menu yang terbuka saat [router] berpindah halaman.
///
/// Dialog dibuka di navigator akar, sedangkan halaman di dalam kerangka (menu bawah) diganti di navigator bersarang. Tanpa ini,
/// menekan Back peramban saat dialog terbuka mengganti halaman di belakangnya dan dialognya tetap mengambang di halaman yang
/// salah. Perubahan query saja (mis. `?tab=`) bukan pindah halaman.
///
/// Mengembalikan pelepas pendengar.
VoidCallback tutupPopupSaatPindah(GoRouter router) {
  final delegasi = router.routerDelegate;
  String jalur() => delegasi.currentConfiguration.uri.path;
  var lama = jalur();
  void periksa() {
    final baru = jalur();
    if (baru == lama) return;
    lama = baru;
    // Dialog, dan halaman penuh yang dibuka tanpa alamat (Kelola materi): halaman go_router selalu ber-settings Page.
    delegasi.navigatorKey.currentState?.popUntil((r) => r.isFirst || r.settings is Page);
  }

  delegasi.addListener(periksa);
  return () => delegasi.removeListener(periksa);
}
