import 'dart:async';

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
  Widget build(BuildContext context) => widget.child;
}
