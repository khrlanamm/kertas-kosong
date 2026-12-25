import 'package:web/web.dart' as web;

import 'draf_form.dart' show awalanKunciDrafProfil;

// Penyimpanan browser bisa melempar (jendela pribadi, data situs diblokir, kuota penuh) atau kosong. Semua akses dibungkus
// try/catch: bila gagal, formulir tetap jalan tanpa draf.

/// Draf profil hanya hidup di tab ini; draf lain bertahan sesudah tab ditutup.
web.Storage _tempat(String kunci) => kunci.startsWith(awalanKunciDrafProfil) ? web.window.sessionStorage : web.window.localStorage;

String? bacaDrafPlatform(String kunci) {
  try {
    return _tempat(kunci).getItem(kunci);
  } catch (_) {
    return null;
  }
}

void tulisDrafPlatform(String kunci, String nilai) {
  try {
    _tempat(kunci).setItem(kunci, nilai);
  } catch (_) {
    // Diabaikan: draf hanya kemudahan.
  }
}

void hapusDrafPlatform(String kunci) {
  try {
    _tempat(kunci).removeItem(kunci);
  } catch (_) {
    // Diabaikan.
  }
}

/// Hapus semua kunci yang berawalan [awalan]. Kunci dikumpulkan dulu baru dihapus: menghapus sambil
/// mengiterasi menggeser nomor urut kunci, sehingga sebagian kunci terlewat.
void hapusDrafBerawalanPlatform(String awalan) {
  try {
    final simpan = _tempat(awalan);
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
