import 'package:flutter/foundation.dart';

import 'tahan_tutup_stub.dart' if (dart.library.js_interop) 'tahan_tutup_web.dart';

// Pertanyaan bawaan browser ("Muat ulang situs?") saat tab ditutup, dimuat ulang, atau dipakai membuka situs lain. Router tidak
// tahu soal kejadian itu, jadi isian yang belum disimpan hilang tanpa pertanyaan. Kalimatnya milik browser dan tidak bisa diganti;
// Safari di iPhone tidak pernah menampilkannya.

/// Yang sedang menahan tab. Pertanyaannya hanya dipasang selama masih ada satu, supaya halaman lain tetap bisa dibuka kembali
/// seketika dari simpanan browser.
final Set<Object> _penahan = Set.identity();

/// Memasang atau melepas pertanyaan di browser. Tes menggantinya untuk melihat kapan ia dipanggil.
@visibleForTesting
void Function(bool tahan) aturPertanyaanPeramban = tanyaSebelumTutup;

/// [pemilik] memegang (atau tidak lagi memegang) sesuatu yang hilang bila tab ditutup.
void tahanTutup(Object pemilik, bool tahan) {
  final dulu = _penahan.isNotEmpty;
  tahan ? _penahan.add(pemilik) : _penahan.remove(pemilik);
  if (_penahan.isNotEmpty != dulu) aturPertanyaanPeramban(!dulu);
}

/// Lepaskan semua penahan sebelum portal memuat ulang dirinya sendiri sesudah bertanya, supaya orang tidak ditanya dua kali.
void lepasSemuaTahan() {
  if (_penahan.isEmpty) return;
  _penahan.clear();
  aturPertanyaanPeramban(false);
}
