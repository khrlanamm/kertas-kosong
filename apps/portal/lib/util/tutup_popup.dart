import 'dart:async';

import 'package:flutter/foundation.dart' show SynchronousFuture;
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

/// [router] untuk `MaterialApp.router(routerConfig:)` yang memanggil [tanya] sebelum halaman teratas tertutup halaman lain, dan
/// membatalkan perpindahannya bila jawabannya `false`.
///
/// Kembali atau Maju browser bisa membuka halaman di atas halaman yang sekarang: anaknya, atau halaman yang tadi dibuka dengan push.
/// Halaman yang sekarang tetap terbuka di bawahnya, jadi go_router tidak memanggil `onExit`-nya, padahal popup di atasnya ditutup
/// ([tutupPopupSaatPindah]).
RouterConfig<RouteMatchList> jagaPopup(GoRouter router, ExitCallback tanya) => RouterConfig(
  routeInformationProvider: router.routeInformationProvider,
  routeInformationParser: router.routeInformationParser,
  backButtonDispatcher: router.backButtonDispatcher,
  routerDelegate: _DelegasiBertanya(router.routerDelegate, tanya),
);

class _DelegasiBertanya extends RouterDelegate<RouteMatchList> {
  _DelegasiBertanya(this._asli, this._tanya);

  final GoRouterDelegate _asli;
  final ExitCallback _tanya;

  @override
  Future<void> setNewRoutePath(RouteMatchList configuration) {
    final konteks = _asli.navigatorKey.currentContext;
    final boleh = konteks == null || !_menutupi(configuration) ? true : _tanya(konteks, _asli.state);
    if (boleh is Future<bool>) return boleh.then((ya) => ya ? _asli.setNewRoutePath(configuration) : null);
    return boleh ? _asli.setNewRoutePath(configuration) : SynchronousFuture<void>(null);
  }

  /// Halaman yang sekarang teratas tetap terbuka di [tujuan], di bawah halaman lain.
  bool _menutupi(RouteMatchList tujuan) {
    if (_asli.currentConfiguration.isEmpty || tujuan.isEmpty) return false;
    final kini = _asli.currentConfiguration.last;
    // go_router membuat ulang entri halaman hasil push dari riwayat browser, jadi yang dibandingkan kunci dan alamatnya.
    bool sama(RouteMatchBase m) =>
        m == kini || (m is ImperativeRouteMatch && kini is ImperativeRouteMatch && m.pageKey == kini.pageKey && m.matches.uri == kini.matches.uri);
    bool ada(List<RouteMatchBase> daftar) => daftar.any((m) => sama(m) || (m is ShellRouteMatch && ada(m.matches)));
    return ada(tujuan.matches) && !sama(tujuan.last);
  }

  @override
  RouteMatchList get currentConfiguration => _asli.currentConfiguration;

  @override
  Future<bool> popRoute() => _asli.popRoute();

  @override
  void addListener(VoidCallback listener) => _asli.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _asli.removeListener(listener);

  @override
  Widget build(BuildContext context) => _asli.build(context);
}
