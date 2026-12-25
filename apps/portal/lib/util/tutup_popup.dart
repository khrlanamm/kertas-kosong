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
  // Alamat halaman teratas. `currentConfiguration.uri` hanya menyebut halaman dasar, jadi halaman yang dibuka dengan push atau
  // replace (mis. pindah soal di bank soal) tidak terlihat di sana.
  String jalur() => delegasi.currentConfiguration.isEmpty ? '' : router.state.uri.path;
  var lama = jalur();
  void periksa() {
    final baru = jalur();
    if (baru == lama) return;
    lama = baru;
    tutupPopup(delegasi.navigatorKey.currentState);
  }

  delegasi.addListener(periksa);
  return () => delegasi.removeListener(periksa);
}

/// Tutup semua yang terbuka tanpa alamat di atas halaman, yaitu dialog, lembar bawah, dan menu: halaman go_router selalu
/// ber-settings Page.
void tutupPopup(NavigatorState? navigator) => navigator?.popUntil((r) => r.isFirst || r.settings is Page);
