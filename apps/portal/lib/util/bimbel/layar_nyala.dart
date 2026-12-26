import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'layar_nyala_stub.dart' if (dart.library.js_interop) 'layar_nyala_web.dart' as platform;

/// Menjaga layar tetap menyala (wake lock) selama layar QR absen terbuka, supaya layar proyektor atau ponsel tidak mati di
/// tengah kelas, dan selama subtes tryout dikerjakan. Hanya berjalan di browser yang mendukungnya; di tempat lain semua metode
/// tidak berbuat apa-apa.
/// Semua metode tidak pernah melempar: gagal berarti layar mengikuti pengaturan perangkat seperti biasa.
abstract interface class LayarNyala {
  /// Minta layar tetap menyala. True bila kuncinya didapat. Aman dipanggil berulang.
  Future<bool> nyalakan();

  /// Lepas kunci dan berhenti memantau tab.
  Future<void> matikan();
}

/// [LayarNyala] untuk platform saat ini.
LayarNyala buatLayarNyala() => platform.buatLayarNyalaPlatform();

/// Pengunci layar nyala; diganti dengan palsu di tes.
final layarNyalaProvider = Provider<LayarNyala>((ref) => buatLayarNyala());
