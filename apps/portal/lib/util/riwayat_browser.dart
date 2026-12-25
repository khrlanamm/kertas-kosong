import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Jaga supaya perpindahan yang tidak mengganti halaman tidak menambah entri riwayat browser. Mengembalikan pelepas pendengar.
/// Pasang sebelum [router] dipakai: halaman semula harus terbaca sebelum router menggantinya.
///
/// go_router menulis entri baru sesudah setiap `go()`, juga bila halamannya tetap: menu halaman yang sedang terbuka ditekan lagi,
/// atau "Buang perubahan?" dijawab Batal. Entri kembar itu membuat Kembali tidak berbuat apa-apa.
VoidCallback jagaRiwayat(GoRouter router) {
  final penyedia = router.routeInformationProvider;
  final delegasi = router.routerDelegate;

  void periksa() {
    // Kembali dan Maju browser kebalikannya: browser sudah pindah, jadi alamat halaman yang tetap terbuka memang harus ditambahkan.
    if (penyedia.value.state is! RouteInformationState) return;
    final semula = delegasi.currentConfiguration;
    // Alamat dikirim ke browser sesudah frame berikutnya. Halaman yang berganti tanpa bertanya sudah berganti saat itu.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (identical(delegasi.currentConfiguration, semula)) gantiEntriRiwayat(router);
    });
  }

  penyedia.addListener(periksa);
  return () => penyedia.removeListener(periksa);
}

/// Alamat yang sesudah ini dikirim [router] ke browser mengganti entri riwayat yang sedang terbuka, bukan menambah entri.
void gantiEntriRiwayat(GoRouter router) {
  // Null sebelum halaman pertama ada; entri pertama memang selalu diganti go_router.
  final konteks = router.routerDelegate.navigatorKey.currentContext;
  if (konteks != null) Router.neglect(konteks, () {});
}

/// Kembali atau Maju sudah memindahkan browser ke entri lain, sedangkan halaman yang tampil masih yang lama.
bool browserSudahPindah(GoRouter router) {
  final entri = router.routeInformationProvider.value;
  if (entri.state is RouteInformationState) return false;
  return entri.uri != router.routeInformationParser.restoreRouteInformation(router.routerDelegate.currentConfiguration)?.uri;
}
