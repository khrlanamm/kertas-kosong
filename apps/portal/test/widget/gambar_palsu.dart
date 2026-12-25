import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/widget/gambar_jaringan.dart';

/// Pengganti unduhan gambar untuk tes: mencatat alamat yang diminta, dan bisa gagal atau tertahan. Seperti NetworkImage di web, gambar
/// yang gagal tetap dipegang cache gambar Flutter sampai dibuang.
class UnduhanGambarPalsu {
  UnduhanGambarPalsu._(this._gambar);

  /// Pasang di [GambarJaringan] selama satu tes. [gambar] dari `createTestImage`, dibuat di `setUpAll`.
  factory UnduhanGambarPalsu.pasang(ui.Image gambar) {
    final unduhan = UnduhanGambarPalsu._(gambar);
    GambarJaringan.penyedia = (url) => _GambarPalsu(url, unduhan);
    addTearDown(() {
      GambarJaringan.penyedia = GambarJaringan.dariAlamat;
      imageCache
        ..clear()
        ..clearLiveImages();
    });
    return unduhan;
  }

  final ui.Image _gambar;

  /// Setiap unduhan menurut urutan. Gambar yang sudah ada di cache tidak diunduh lagi.
  final List<String> diminta = [];

  /// Koneksinya putus: semua unduhan gagal.
  bool putus = false;

  /// Bila diisi, unduhan menunggu ini dulu.
  Completer<void>? tahan;

  Future<ImageInfo> _unduh(String url) async {
    diminta.add(url);
    await tahan?.future;
    if (putus) throw Exception('koneksi putus');
    return ImageInfo(image: _gambar.clone());
  }
}

class _GambarPalsu extends ImageProvider<_GambarPalsu> {
  const _GambarPalsu(this.url, this.unduhan);

  final String url;
  final UnduhanGambarPalsu unduhan;

  @override
  Future<_GambarPalsu> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_GambarPalsu key, ImageDecoderCallback decode) => OneFrameImageStreamCompleter(unduhan._unduh(url));

  @override
  bool operator ==(Object other) => other is _GambarPalsu && other.url == url;

  @override
  int get hashCode => url.hashCode;
}
