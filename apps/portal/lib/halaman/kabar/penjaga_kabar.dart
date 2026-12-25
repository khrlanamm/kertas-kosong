import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/bimbel/providers_bimbel.dart' show uidAktifProvider;
import '../../data/bimbel/providers_kabar.dart';
import '../../data/providers.dart' show penggunaProvider;
import '../../util/bimbel/kabar.dart' show ButirKabar;
import 'formulir_kabar.dart';

/// Halaman tempat popup kabar boleh muncul (beserta anaknya, kecuali formulir pendaftaran). Popup tidak pernah muncul di tryout,
/// absen, layar QR, admin, verifikasi sertifikat, atau halaman masuk.
const List<String> rutePopupKabar = ['/beranda', '/jadwal', '/perpustakaan', '/peringkat', '/konsultasi', '/daftar', '/program', '/kabar', '/sertifikat'];

/// Formulir pendaftaran (`/program/<id>/daftar/<peran>`): popup di tengah mengisi memutus pekerjaan yang panjang. Popupnya tampil
/// begitu formulirnya ditinggalkan, dan layar suksesnya punya tombol pesan penerimaannya sendiri.
final RegExp _polaFormDaftar = RegExp(r'^/program/[^/]+/daftar/[^/]+$');

/// Apakah popup kabar boleh tampil di [jalur].
bool ruteBolehPopup(String jalur) {
  final j = jalur.length > 1 && jalur.endsWith('/') ? jalur.substring(0, jalur.length - 1) : jalur;
  if (_polaFormDaftar.hasMatch(j)) return false;
  for (final awalan in rutePopupKabar) {
    if (j == awalan || j.startsWith('$awalan/')) return true;
  }
  return false;
}

/// Jeda sebelum memeriksa lagi bila dialog lain sedang terbuka.
const Duration jedaUlangPenjagaKabar = Duration(seconds: 2);

/// Penampil popup kabar untuk seluruh portal, dipasang di `MaterialApp.router(builder:)` (seminar tidak memakai AnggotaShell).
///
/// Popup hanya tampil di [rutePopupKabar], untuk akun yang sudah masuk dan berprofil, satu per satu menurut waktu mulai, dan
/// tidak selama dialog lain terbuka. Formulir popup tampil lagi setiap portal dibuka sampai dijawab; **Nanti** menundanya
/// selama sesi ini. Info popup tampil sampai ditekan **Mengerti**. Bila ada beberapa popup, **Lewati semua** menahan yang sedang
/// antre selama sesi ini; popup yang terbit sesudahnya tetap tampil.
class PenjagaKabar extends ConsumerStatefulWidget {
  const PenjagaKabar({super.key, required this.router, required this.child});

  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<PenjagaKabar> createState() => _PenjagaKabarState();
}

class _PenjagaKabarState extends ConsumerState<PenjagaKabar> {
  bool _tampil = false;
  bool _dijadwalkan = false;
  Timer? _ulang;

  @override
  void initState() {
    super.initState();
    widget.router.routerDelegate.addListener(_jadwalkan);
  }

  @override
  void didUpdateWidget(PenjagaKabar lama) {
    super.didUpdateWidget(lama);
    if (!identical(lama.router, widget.router)) {
      lama.router.routerDelegate.removeListener(_jadwalkan);
      widget.router.routerDelegate.addListener(_jadwalkan);
      _jadwalkan();
    }
  }

  @override
  void dispose() {
    _ulang?.cancel();
    widget.router.routerDelegate.removeListener(_jadwalkan);
    super.dispose();
  }

  /// Periksa antrean setelah frame berikutnya (halaman tujuan sudah tergambar).
  void _jadwalkan() {
    if (_dijadwalkan || _tampil || !mounted) return;
    _dijadwalkan = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _dijadwalkan = false;
      if (mounted) unawaited(_periksa());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Rute teratas navigator akar adalah dialog, lembar bawah, atau menu (rute popup).
  bool _adaDialog(NavigatorState navigator) {
    Route<dynamic>? atas;
    navigator.popUntil((r) {
      atas = r;
      return true;
    });
    return atas is PopupRoute;
  }

  Future<void> _periksa() async {
    if (_tampil || !mounted) return;
    if (ref.read(uidAktifProvider) == null || ref.read(penggunaProvider).value == null) return;
    // `state` mengikuti rute yang di-push (absen, QR, tryout); `currentConfiguration.uri` tetap rute dasarnya.
    if (widget.router.routerDelegate.currentConfiguration.isEmpty || !ruteBolehPopup(widget.router.state.uri.path)) return;
    final keadaan = ref.read(keadaanKabarProvider).value;
    if (keadaan == null) return;
    final antrean = keadaan.antreanPopup(ditunda: ref.read(kabarDitundaProvider));
    if (antrean.isEmpty) return;
    final navigator = widget.router.routerDelegate.navigatorKey.currentState;
    if (navigator == null || !navigator.mounted) return;
    if (_adaDialog(navigator)) {
      _ulang?.cancel();
      _ulang = Timer(jedaUlangPenjagaKabar, _jadwalkan);
      return;
    }
    final lewatiSemua = await _tampilkan(navigator.context, antrean);
    if (!mounted) return;
    // Formulir yang ditutup dengan Nanti, formulir yang baru terkirim (jawabannya belum tentu sudah terbaca), dan info yang
    // baru dikonfirmasi tidak ditampilkan lagi selama sesi ini. Lewati semua juga menahan popup lain yang antre saat ini.
    final ditunda = ref.read(kabarDitundaProvider.notifier)..tunda(antrean.first.kabar.kunciBacaan);
    if (lewatiSemua) ditunda.tundaSemua([for (final b in ref.read(keadaanKabarProvider).value?.antreanPopup() ?? antrean) b.kabar.kunciBacaan]);
    _jadwalkan();
  }

  Future<bool> _tampilkan(BuildContext context, List<ButirKabar> antrean) async {
    _tampil = true;
    try {
      return await tampilkanPopupKabar(context, antrean.first, sisa: antrean.length - 1);
    } finally {
      _tampil = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final aktif = ref.watch(uidAktifProvider) != null && ref.watch(penggunaProvider.select((a) => a.value != null));
    if (aktif) {
      // Menjaga kabar tetap dipantau selama akun aktif, dan memeriksa antrean setiap kabar atau bacaan berubah.
      ref.listen(keadaanKabarProvider, (_, _) => _jadwalkan());
      ref.listen(kabarDitundaProvider, (_, _) => _jadwalkan());
      // `WidgetRef.listen` tidak punya `fireImmediately`: periksa antrean sekali setelah frame ini (idempoten).
      _jadwalkan();
    }
    return widget.child;
  }
}
