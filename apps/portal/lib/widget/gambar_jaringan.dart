import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../tema.dart';

/// Gambar dari Storage atau situs sendiri, dengan keadaan memuat dan gagal yang terlihat. Alamatnya sudah diperiksa pemanggil
/// (`KebijakanKonten.gambarTepercaya`).
///
/// Di web, gambar yang gagal dimuat tetap dipegang cache gambar Flutter: dipasang lagi pun ia langsung gagal, walau koneksinya sudah
/// kembali. Karena itu yang gagal dibuang dari cache, lalu dicoba lagi, sendiri ([jedaUlang]) atau lewat tombolnya.
class GambarJaringan extends StatefulWidget {
  const GambarJaringan(this.url, {super.key, this.lebar, this.tinggi, this.fit = BoxFit.contain, this.sisiDekode, this.alt, this.cadangan});

  final String url;
  final double? lebar;
  final double? tinggi;
  final BoxFit fit;

  /// Sisi terpendek gambar di memori dalam piksel layar, untuk gambar yang menutup kotak persegi jauh lebih kecil daripada berkasnya.
  /// Null: sebesar berkasnya.
  final int? sisiDekode;

  /// Nama gambar bagi pembaca layar.
  final String? alt;

  /// Untuk gambar yang hanya hiasan (foto orang): yang tampil selama gambarnya belum ada, tanpa keterangan, tanpa tombol, dan tanpa
  /// ulangan sendiri.
  final Widget? cadangan;

  /// Jeda sebelum mencoba lagi sendiri sesudah kegagalan ke-1, ke-2, dan seterusnya. Yang terakhir berlaku untuk selebihnya.
  static const List<Duration> jedaUlang = [Duration(seconds: 2), Duration(seconds: 5), Duration(seconds: 15), Duration(seconds: 30)];

  /// Pembuat gambar dari alamatnya; diganti di tes.
  @visibleForTesting
  static ImageProvider Function(String url) penyedia = dariAlamat;

  /// Gambar dari Firebase Storage dimuat lewat elemen <img> bila CORS bucket belum diatur.
  static ImageProvider dariAlamat(String url) => NetworkImage(url, webHtmlElementStrategy: WebHtmlElementStrategy.fallback);

  /// Muat lebih dulu ke cache yang sama, supaya gambarnya langsung ada saat ditampilkan nanti. Yang gagal dibuang dari cache dan
  /// dilewati.
  static Future<void> siapkan(BuildContext context, String url) {
    final gambar = penyedia(url);
    return precacheImage(gambar, context, onError: (_, _) => unawaited(gambar.evict()));
  }

  @override
  State<GambarJaringan> createState() => _GambarJaringanState();
}

class _GambarJaringanState extends State<GambarJaringan> {
  /// Banyaknya percobaan yang sudah gagal.
  int _gagal = 0;

  @override
  void didUpdateWidget(GambarJaringan lama) {
    super.didUpdateWidget(lama);
    if (lama.url != widget.url) _gagal = 0;
  }

  @override
  Widget build(BuildContext context) {
    final cadangan = widget.cadangan;
    final asli = GambarJaringan.penyedia(widget.url);
    final sisi = widget.sisiDekode;
    final ImageProvider gambar = sisi == null ? asli : _GambarSebesarKotak(asli, sisi);
    return Image(
      // Kunci baru untuk tiap percobaan: Image yang sudah gagal tidak meminta gambarnya lagi.
      key: ValueKey((widget.url, _gagal)),
      image: gambar,
      width: widget.lebar,
      height: widget.tinggi,
      fit: widget.fit,
      semanticLabel: widget.alt,
      frameBuilder: (context, anak, bingkai, langsung) => langsung || bingkai != null ? anak : cadangan ?? const _Memuat(),
      errorBuilder: (context, galat, jejak) => _Gagal(
        gambar: gambar,
        jeda: cadangan != null ? null : GambarJaringan.jedaUlang[_gagal.clamp(0, GambarJaringan.jedaUlang.length - 1)],
        ulangi: () => setState(() => _gagal++),
        child: cadangan,
      ),
    );
  }
}

/// Gambar yang didekode sampai sisi terpendeknya sebesar sisi kotaknya, tanpa dibesarkan. [ResizeImage] biasa membatasi satu sisi yang
/// sama untuk semua gambar, jadi foto mendatar menjadi lebih pendek daripada kotaknya dan tampak buram di [BoxFit.cover].
class _GambarSebesarKotak extends ResizeImage {
  const _GambarSebesarKotak(super.imageProvider, int sisi) : super(width: sisi, height: sisi);

  @override
  ImageStreamCompleter loadImage(ResizeImageKey key, ImageDecoderCallback decode) => super.loadImage(
    key,
    (buffer, {getTargetSize}) => decode(
      buffer,
      getTargetSize: (lebar, tinggi) => lebar < tinggi ? ui.TargetImageSize(width: math.min(width!, lebar)) : ui.TargetImageSize(height: math.min(height!, tinggi)),
    ),
  );
}

/// Kotak keterangan selama gambarnya belum ada: pembaca tahu di sini ada gambar.
class _Kotak extends StatelessWidget {
  const _Kotak({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 120),
    child: DecoratedBox(
      decoration: BoxDecoration(color: Warna.kertas, borderRadius: Sudut.rKecil, border: Border.all(color: Warna.tintaMuda)),
      child: Center(
        heightFactor: 1,
        child: Padding(
          padding: const EdgeInsets.all(Jarak.s3),
          child: Column(mainAxisSize: MainAxisSize.min, spacing: Jarak.s2, children: children),
        ),
      ),
    ),
  );
}

class _Memuat extends StatelessWidget {
  const _Memuat();

  @override
  Widget build(BuildContext context) => const _Kotak(
    children: [
      SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
      Text('Memuat gambar...', textAlign: TextAlign.center),
    ],
  );
}

/// Satu kegagalan. Dipasang baru untuk tiap percobaan, jadi pembuangan dari cache dan ulangannya dijalankan sekali per kegagalan.
class _Gagal extends StatefulWidget {
  const _Gagal({required this.gambar, required this.jeda, required this.ulangi, this.child});

  final ImageProvider gambar;

  /// Null: tidak diulang sendiri.
  final Duration? jeda;
  final VoidCallback ulangi;
  final Widget? child;

  @override
  State<_Gagal> createState() => _GagalState();
}

class _GagalState extends State<_Gagal> {
  Timer? _ulang;

  @override
  void initState() {
    super.initState();
    unawaited(widget.gambar.evict());
    if (widget.jeda case final jeda?) _ulang = Timer(jeda, widget.ulangi);
  }

  @override
  void dispose() {
    _ulang?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.child ??
      _Kotak(
        children: [
          const Text('Gambar belum termuat.', textAlign: TextAlign.center),
          OutlinedButton(onPressed: widget.ulangi, child: const Text('Coba lagi')),
        ],
      );
}
