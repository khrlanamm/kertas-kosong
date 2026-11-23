import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'layar_nyala.dart';
import 'layar_nyala_logika.dart';

/// Wake lock browser lewat `navigator.wakeLock`. Browser melepas kunci sendiri saat tab tersembunyi, jadi kunci diminta
/// ulang saat tab tampil lagi selama [matikan] belum dipanggil. Semua galat (browser lama, izin ditolak, baterai hemat)
/// ditelan: layar nyala hanyalah kenyamanan. Logikanya (serialisasi permintaan, lepas bila sudah dimatikan) ada di
/// [PengelolaLayarNyala] supaya teruji di VM; berkas ini hanya penyambung ke API browser.
LayarNyala buatLayarNyalaPlatform() => _LayarNyalaWeb();

class _KunciWeb implements KunciLayar {
  _KunciWeb(this._sentinel);

  final web.WakeLockSentinel _sentinel;

  @override
  bool get dilepas => _sentinel.released;

  @override
  Future<void> lepas() => _sentinel.release().toDart;
}

Future<KunciLayar> _mintaKunciWeb() async => _KunciWeb(await web.window.navigator.wakeLock.request('screen').toDart);

class _LayarNyalaWeb implements LayarNyala {
  final PengelolaLayarNyala _inti = PengelolaLayarNyala(_mintaKunciWeb);
  bool _memantau = false;
  late final JSFunction _saatTampil = ((web.Event _) {
    if (web.document.visibilityState == 'visible') unawaited(_inti.pulihkan());
  }).toJS;

  @override
  Future<bool> nyalakan() {
    try {
      if (!_memantau) {
        web.document.addEventListener('visibilitychange', _saatTampil);
        _memantau = true;
      }
    } catch (_) {
      // Pemantauan gagal: kunci tetap diminta sekali.
    }
    return _inti.nyalakan();
  }

  @override
  Future<void> matikan() async {
    try {
      if (_memantau) {
        web.document.removeEventListener('visibilitychange', _saatTampil);
        _memantau = false;
      }
    } catch (_) {
      // Tidak ada yang perlu dilakukan: kunci akan lepas sendiri.
    }
    await _inti.matikan();
  }
}
