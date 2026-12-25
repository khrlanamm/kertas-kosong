import 'dart:convert';

import 'periksa_versi_stub.dart' if (dart.library.js_interop) 'periksa_versi_web.dart';

export 'periksa_versi_stub.dart' if (dart.library.js_interop) 'periksa_versi_web.dart' show muatUlangHalaman;

// Versi portal yang terpasang di Hosting, untuk `PenjagaVersi`. tool/build-produksi.sh menulis versi.json dengan nilai yang sama
// dengan `versiPortal`.

/// Versi yang terpasang sekarang, atau null bila tidak terbaca (mis. jaringan putus).
Future<String?> ambilVersiTerpasang() async {
  try {
    return bacaVersi(await ambilBerkasVersi());
  } catch (_) {
    return null;
  }
}

/// `versi` di dalam [isi] versi.json. Null untuk isi lain: Hosting menjawab index.html (status 200) bila berkasnya tidak ada.
String? bacaVersi(String? isi) {
  try {
    if (jsonDecode(isi ?? '') case {'versi': final String versi} when versi.isNotEmpty) return versi;
  } on FormatException {
    // Bukan JSON.
  }
  return null;
}
