import 'package:flutter/foundation.dart';

import 'siap_stub.dart' if (dart.library.js_interop) 'siap_web.dart';

// Penghubung ke layar muat HTML (web/muat.js). Layar itu tetap menutupi Flutter sampai menerima `portal-siap`, jadi
// pengguna tidak melihat layar muat kedua atau teks yang berganti font saat portal terbuka.

bool _sudahSiap = false;

/// Pengirim event ke peramban. Tes menggantinya untuk menghitung kiriman.
@visibleForTesting
void Function(String nama) kirimEventLayarMuat = kirimEventPeramban;

/// Halaman tujuan pertama sudah tampil, jadi layar muat boleh dihapus. Hanya panggilan pertama yang mengirim event.
void beriTahuPortalSiap() {
  if (_sudahSiap) return;
  _sudahSiap = true;
  kirimEventLayarMuat('portal-siap');
}

/// Portal tidak bisa dibuka (misalnya Firebase gagal disiapkan): layar muat menampilkan tombol "Muat ulang".
void beriTahuPortalGagal() => kirimEventLayarMuat('muat-gagal');

/// Mengembalikan keadaan awal supaya tiap tes mulai bersih.
@visibleForTesting
void aturUlangPortalSiap() => _sudahSiap = false;
