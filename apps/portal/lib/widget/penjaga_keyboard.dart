import 'dart:async';

import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/semantics.dart' show SemanticsBinding;
import 'package:material_ui/material_ui.dart';

/// Tampilkan lagi kolom teks yang sedang difokus sesudah keyboard layar selesai muncul.
///
/// Di Safari iOS, Flutter web hanya menerima satu perubahan ukuran saat keyboard muncul (aplikasi asli menerimanya tiap
/// bingkai). `EditableText` memeriksa posisi kolomnya tepat sesudah perubahan itu. Dialog baru mengecil sesudahnya lewat
/// animasi jarak (`Dialog.insetAnimationDuration`), jadi kolom yang tadinya terlihat berakhir di bawah keyboard dan pengguna
/// mengetik tanpa melihat isiannya (temuan audit Safari iOS 2026-12-05, dialog "Program baru"). Penjaga ini memeriksa sekali
/// lagi setelah [jeda], memakai `scrollPadding` kolom itu, jadi tombol yang sengaja diberi ruang di bawah kolom ikut terlihat.
///
/// Penjaga ini juga melepas fokus yang jatuh ke isian mati. Tombol Simpan di bilah atas mati lebih dulu daripada kolom di
/// bawahnya, jadi fokusnya kembali ke kolom yang di bingkai yang sama ikut mati. Di web dengan pembaca layar, kolom itu tidak
/// bisa disunting lagi sesudah simpanannya selesai.
///
/// Selama mode pembaca layar menyala, fokus juga dilepas dari kolom yang tergulir keluar layar. Di web, kotak isian kolom itu ada di
/// pohon aksesibilitas, dan simpul yang keluar layar dibuang. Bila kolomnya masih terfokus saat kembali terlihat, kotak barunya
/// kosong, Flutter menerima isian kosong itu, dan yang sudah diketik hilang tanpa pesan (temuan audit 2026-12-24).
class PenjagaKeyboard extends StatefulWidget {
  const PenjagaKeyboard({super.key, required this.child, this.jeda = const Duration(milliseconds: 300)});

  final Widget child;

  /// Waktu tunggu sesudah keyboard muncul: lebih lama dari animasi jarak dialog (100 ms).
  final Duration jeda;

  @override
  State<PenjagaKeyboard> createState() => _PenjagaKeyboardState();
}

class _PenjagaKeyboardState extends State<PenjagaKeyboard> with WidgetsBindingObserver {
  Timer? _tunda;
  double _insetTerakhir = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_lepasFokusMati);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _insetTerakhir = View.of(context).viewInsets.bottom;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    FocusManager.instance.removeListener(_lepasFokusMati);
    _tunda?.cancel();
    super.dispose();
  }

  void _lepasFokusMati() {
    final fokus = FocusManager.instance.primaryFocus;
    if (fokus != null && !fokus.canRequestFocus) fokus.unfocus();
  }

  /// Dipanggil sebelum bingkai berikutnya disusun, jadi fokusnya lepas lebih dulu daripada simpulnya dibuang. Hanya gulir yang
  /// menjauh: kolom yang difokus di luar layar lalu digulir ke tengah (`tunjukkanDiLayar`) tetap terfokus.
  bool _lepasFokusTergulir(ScrollUpdateNotification n) {
    final geser = n.scrollDelta ?? 0;
    final asal = n.context;
    if (geser == 0 || asal == null || !SemanticsBinding.instance.semanticsEnabled) return false;
    final fokus = FocusManager.instance.primaryFocus;
    final ctx = fokus?.context;
    if (ctx == null || !ctx.mounted || ctx.findAncestorWidgetOfExactType<EditableText>() == null) return false;
    final kolom = ctx.findRenderObject();
    if (kolom is! RenderBox || !kolom.attached || !kolom.hasSize) return false;
    final sumber = Scrollable.maybeOf(asal);
    // Kolom bisa berada di dalam beberapa area gulir: cari bingkai milik yang sedang bergulir. Gulir teks di dalam kolomnya sendiri
    // tidak ada di rantai ini.
    var bingkai = RenderAbstractViewport.maybeOf(kolom);
    for (var gulir = Scrollable.maybeOf(ctx); gulir != null && bingkai != null; gulir = Scrollable.maybeOf(gulir.context)) {
      if (identical(gulir, sumber)) {
        final posisi = gulir.position;
        final panjang = posisi.axis == Axis.vertical ? kolom.size.height : kolom.size.width;
        final keluar = geser > 0
            ? posisi.pixels >= bingkai.getOffsetToReveal(kolom, 0).offset + panjang
            : posisi.pixels <= bingkai.getOffsetToReveal(kolom, 1).offset - panjang;
        if (keluar) fokus!.unfocus();
        return false;
      }
      bingkai = RenderAbstractViewport.maybeOf(bingkai.parent);
    }
    return false;
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final inset = View.of(context).viewInsets.bottom;
    final naik = inset > _insetTerakhir;
    _insetTerakhir = inset;
    if (!naik) return;
    _tunda?.cancel();
    _tunda = Timer(widget.jeda, _tampilkanFokus);
  }

  void _tampilkanFokus() {
    if (!mounted) return;
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null || !ctx.mounted) return;
    final kolom = ctx.findAncestorWidgetOfExactType<EditableText>();
    if (kolom == null) return;
    final kotak = ctx.findRenderObject();
    if (kotak is! RenderBox || !kotak.attached || !kotak.hasSize) return;
    kotak.showOnScreen(rect: kolom.scrollPadding.inflateRect(Offset.zero & kotak.size), duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollUpdateNotification>(onNotification: _lepasFokusTergulir, child: widget.child);
}
