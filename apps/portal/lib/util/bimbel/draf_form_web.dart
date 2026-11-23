import 'package:web/web.dart' as web;

// `localStorage` bisa melempar (jendela pribadi, data situs diblokir, kuota penuh) atau kosong. Semua akses dibungkus
// try/catch: bila gagal, formulir tetap jalan tanpa draf.

String? bacaDrafPlatform(String kunci) {
  try {
    return web.window.localStorage.getItem(kunci);
  } catch (_) {
    return null;
  }
}

void tulisDrafPlatform(String kunci, String nilai) {
  try {
    web.window.localStorage.setItem(kunci, nilai);
  } catch (_) {
    // Diabaikan: draf hanya kemudahan.
  }
}

void hapusDrafPlatform(String kunci) {
  try {
    web.window.localStorage.removeItem(kunci);
  } catch (_) {
    // Diabaikan.
  }
}
