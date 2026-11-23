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

/// Hapus semua kunci `localStorage` yang berawalan [awalan]. Kunci dikumpulkan dulu baru dihapus: menghapus sambil
/// mengiterasi menggeser nomor urut kunci, sehingga sebagian kunci terlewat.
void hapusDrafBerawalanPlatform(String awalan) {
  try {
    final simpan = web.window.localStorage;
    final kunci = <String>[];
    for (var i = 0; i < simpan.length; i++) {
      final k = simpan.key(i);
      if (k != null && k.startsWith(awalan)) kunci.add(k);
    }
    for (final k in kunci) {
      simpan.removeItem(k);
    }
  } catch (_) {
    // Diabaikan.
  }
}
