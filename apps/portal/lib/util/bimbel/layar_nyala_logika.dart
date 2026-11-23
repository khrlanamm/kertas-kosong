import 'dart:async';

// Logika wake lock tanpa ketergantungan platform, supaya bisa diuji di VM (`flutter test` tidak mengompilasi berkas `*_web.dart`).
// Di web `layar_nyala_web.dart` hanya menyediakan [MintaKunciLayar] dari `navigator.wakeLock` dan memanggil [PengelolaLayarNyala].

/// Satu kunci layar nyala yang sedang dipegang. Di web ini membungkus `WakeLockSentinel`.
abstract interface class KunciLayar {
  /// Kunci sudah dilepas: oleh peramban (mis. saat tab tersembunyi) atau oleh [lepas].
  bool get dilepas;

  /// Lepas kunci. Boleh melempar; [PengelolaLayarNyala] menelannya.
  Future<void> lepas();
}

/// Meminta kunci baru ke platform. Melempar bila ditolak (peramban lama, izin ditolak, baterai hemat).
typedef MintaKunciLayar = Future<KunciLayar> Function();

/// Mengelola satu kunci layar nyala:
/// - permintaan diserialkan: panggilan [nyalakan] atau [pulihkan] yang datang saat permintaan masih berjalan berbagi
///   permintaan itu, jadi tidak pernah ada dua kunci yang saling menimpa sehingga salah satunya tak pernah dilepas;
/// - kunci yang baru tiba setelah [matikan] dipanggil langsung dilepas, jadi layar tidak tertahan menyala di halaman lain.
/// Semua galat ditelan: layar nyala hanyalah kenyamanan.
class PengelolaLayarNyala {
  PengelolaLayarNyala(this._minta);

  final MintaKunciLayar _minta;
  KunciLayar? _kunci;
  bool _diminta = false;
  Future<bool>? _sedangMinta;

  /// Sedang memegang kunci yang belum dilepas.
  bool get memegangKunci {
    final k = _kunci;
    return k != null && !k.dilepas;
  }

  /// Minta layar tetap menyala. True bila kuncinya didapat. Aman dipanggil berulang.
  Future<bool> nyalakan() {
    _diminta = true;
    return _pastikan();
  }

  /// Minta ulang kunci yang dilepas peramban (dipanggil saat tab terlihat lagi). Tidak berbuat apa-apa bila
  /// [matikan] sudah dipanggil.
  Future<bool> pulihkan() => _diminta ? _pastikan() : Future<bool>.value(false);

  /// Lepas kunci dan berhenti meminta. Permintaan yang masih berjalan melepas kuncinya sendiri begitu selesai.
  Future<void> matikan() async {
    _diminta = false;
    final kunci = _kunci;
    _kunci = null;
    if (kunci != null) await _lepasAman(kunci);
  }

  Future<bool> _pastikan() => _sedangMinta ??= _mintaSekali().whenComplete(() => _sedangMinta = null);

  Future<bool> _mintaSekali() async {
    try {
      final ada = _kunci;
      if (ada != null && !ada.dilepas) return true;
      final baru = await _minta();
      if (!_diminta) {
        await _lepasAman(baru);
        return false;
      }
      _kunci = baru;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _lepasAman(KunciLayar kunci) async {
    try {
      await kunci.lepas();
    } catch (_) {
      // Tidak ada yang perlu dilakukan: kunci akan lepas sendiri.
    }
  }
}
