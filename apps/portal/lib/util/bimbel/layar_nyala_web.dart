import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'layar_nyala.dart';

/// Wake lock browser lewat `navigator.wakeLock`. Browser melepas kunci sendiri saat tab tersembunyi, jadi kunci diminta
/// ulang saat tab tampil lagi selama [matikan] belum dipanggil. Semua galat (browser lama, izin ditolak, baterai hemat)
/// ditelan: layar nyala hanyalah kenyamanan.
LayarNyala buatLayarNyalaPlatform() => _LayarNyalaWeb();

class _LayarNyalaWeb implements LayarNyala {
  web.WakeLockSentinel? _kunci;
  bool _diminta = false;
  bool _memantau = false;
  late final JSFunction _saatTampil = ((web.Event _) {
    if (_diminta && web.document.visibilityState == 'visible') _minta();
  }).toJS;

  Future<bool> _minta() async {
    try {
      final sekarang = _kunci;
      if (sekarang != null && !sekarang.released) return true;
      _kunci = await web.window.navigator.wakeLock.request('screen').toDart;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> nyalakan() async {
    _diminta = true;
    try {
      if (!_memantau) {
        web.document.addEventListener('visibilitychange', _saatTampil);
        _memantau = true;
      }
    } catch (_) {
      // Pemantauan gagal: kunci tetap diminta sekali.
    }
    return _minta();
  }

  @override
  Future<void> matikan() async {
    _diminta = false;
    try {
      if (_memantau) {
        web.document.removeEventListener('visibilitychange', _saatTampil);
        _memantau = false;
      }
      final kunci = _kunci;
      _kunci = null;
      await kunci?.release().toDart;
    } catch (_) {
      // Tidak ada yang perlu dilakukan: kunci akan lepas sendiri.
    }
  }
}
