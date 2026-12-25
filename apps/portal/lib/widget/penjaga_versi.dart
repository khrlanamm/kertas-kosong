import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../layanan/batas_tulis.dart';
import '../tema.dart';
import '../util/bimbel/jam_server.dart' show jamPerangkatProvider;
import '../util/bimbel/suntingan_belum_disimpan.dart';
import '../util/periksa_versi.dart';
import '../util/tahan_tutup.dart';
import '../util/versi_portal.dart';
import 'umum.dart';

/// Halaman yang tidak boleh terganggu: pengerjaan subtes, absen, verifikasi sertifikat, dan layar QR untuk proyektor.
final RegExp _tanpaSpanduk = RegExp(r'^/(ujian/[^/]+/kerjakan/[^/]+|absen|v(/[^/]+)?|pertemuan/[^/]+/[^/]+/qr|admin/program/[^/]+/qr)/?$');

final RegExp _formDaftar = RegExp(r'^/program/[^/]+/daftar/[^/]+/?$');

/// Menawarkan memuat ulang bila versi portal yang terpasang sudah berbeda dari versi tab ini: tab ponsel bisa terbuka berhari-hari
/// melewati beberapa rilis, dan isian versi lama bisa ditolak server. Hanya memberi tahu, tidak pernah memuat ulang sendiri.
/// Dipasang di `MaterialApp.router(builder:)`.
///
/// Versinya diperiksa saat tab aktif lagi (paling sering sekali per [jedaPeriksa]) dan tiap [berkala] selama tab terlihat. Yang
/// dibandingkan sama atau tidak, bukan mana yang lebih baru, supaya rilis yang dibatalkan juga dikenali.
class PenjagaVersi extends ConsumerStatefulWidget {
  const PenjagaVersi({
    super.key,
    required this.router,
    required this.child,
    this.versiKini = versiPortal,
    this.ambil = ambilVersiTerpasang,
    this.muatUlang = muatUlangHalaman,
  });

  final GoRouter router;
  final Widget child;

  /// Versi tab ini; `dev` (build pengembangan) mematikan penjaganya. Bersama [ambil] dan [muatUlang], diganti di tes.
  final String versiKini;
  final Future<String?> Function() ambil;
  final void Function() muatUlang;

  static const Duration jedaPeriksa = Duration(minutes: 15);
  static const Duration berkala = Duration(minutes: 30);

  /// Lama **Nanti** menahan spanduknya di tab ini.
  static const Duration tunda = Duration(hours: 3);

  @override
  ConsumerState<PenjagaVersi> createState() => _PenjagaVersiState();
}

class _PenjagaVersiState extends ConsumerState<PenjagaVersi> with WidgetsBindingObserver {
  late final bool _aktif = widget.versiKini != 'dev';
  Timer? _pewaktu;

  // Jam dinding, bukan pewaktu: pewaktu browser ikut berhenti selama ponsel terkunci.
  DateTime? _terakhirDiperiksa;
  DateTime? _ditundaSampai;

  bool _tertinggal = false;
  ScaffoldFeatureController<MaterialBanner, MaterialBannerClosedReason>? _spanduk;

  DateTime get _kini => ref.read(jamPerangkatProvider)();

  @override
  void initState() {
    super.initState();
    if (!_aktif) return;
    WidgetsBinding.instance.addObserver(this);
    widget.router.routerDelegate.addListener(_jadwalkan);
    _pewaktu = Timer.periodic(PenjagaVersi.berkala, (_) {
      final keadaan = WidgetsBinding.instance.lifecycleState;
      if (keadaan == null || keadaan == AppLifecycleState.resumed || keadaan == AppLifecycleState.inactive) _periksa();
    });
  }

  @override
  void didUpdateWidget(PenjagaVersi lama) {
    super.didUpdateWidget(lama);
    if (!_aktif || identical(lama.router, widget.router)) return;
    lama.router.routerDelegate.removeListener(_jadwalkan);
    widget.router.routerDelegate.addListener(_jadwalkan);
  }

  @override
  void dispose() {
    _pewaktu?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.router.routerDelegate.removeListener(_jadwalkan);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_periksa());
  }

  Future<void> _periksa() async {
    // Masa tunda bisa sudah lewat, walau versinya belum perlu ditanyakan lagi.
    _jadwalkan();
    final kini = _kini;
    final terakhir = _terakhirDiperiksa;
    if (terakhir != null && kini.difference(terakhir).abs() < PenjagaVersi.jedaPeriksa) return;
    _terakhirDiperiksa = kini;
    final terpasang = await widget.ambil();
    if (!mounted) return;
    if (terpasang == null) {
      // Jaringan sering belum tersambung saat ponsel baru dibuka: coba lagi saat tab aktif berikutnya.
      _terakhirDiperiksa = null;
      return;
    }
    _tertinggal = terpasang != widget.versiKini;
    _jadwalkan();
  }

  /// Sesudah frame: pendengar router bisa dipanggil selagi halaman dibangun.
  void _jadwalkan() {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) _perbarui();
      })
      ..ensureVisualUpdate();
  }

  bool get _bolehTampil {
    final tunda = _ditundaSampai;
    if (!_tertinggal || (tunda != null && _kini.isBefore(tunda))) return false;
    return widget.router.routerDelegate.currentConfiguration.isNotEmpty && !_tanpaSpanduk.hasMatch(widget.router.state.uri.path);
  }

  void _perbarui() {
    final tampil = _bolehTampil;
    if (tampil == (_spanduk != null)) return;
    final papan = ScaffoldMessenger.of(context);
    if (!tampil) {
      _spanduk = null;
      papan.removeCurrentMaterialBanner();
      return;
    }
    final spanduk = papan.showMaterialBanner(
      MaterialBanner(
        backgroundColor: Nada.info.latar,
        dividerColor: Nada.info.garis,
        padding: const EdgeInsetsDirectional.only(start: Jarak.s4, top: Jarak.s3, end: Jarak.s4),
        leading: Icon(Nada.info.ikonBawaan, color: Nada.info.ikon),
        content: Text('Versi baru portal tersedia. Simpan dulu isianmu, lalu muat ulang.', style: TextStyle(color: Nada.info.teks)),
        actions: [
          TextButton(onPressed: _nanti, child: const Text('Nanti')),
          TextButton(onPressed: _muatUlang, child: const Text('Muat ulang')),
        ],
      ),
    );
    _spanduk = spanduk;
    // Pembaca layar menutupnya tanpa menekan tombol.
    unawaited(
      spanduk.closed.then((_) {
        if (mounted && identical(_spanduk, spanduk)) _nanti();
      }),
    );
  }

  void _nanti() {
    _ditundaSampai = _kini.add(PenjagaVersi.tunda);
    _perbarui();
  }

  Future<void> _muatUlang() async {
    final penanda = ref.read(suntinganBelumDisimpanProvider);
    final tertunda = tulisanTertunda.value > 0;
    final hilang = tertunda || penanda.ada;
    final navigator = widget.router.routerDelegate.navigatorKey.currentContext;
    if (navigator != null && (hilang || _formDaftar.hasMatch(widget.router.state.uri.path))) {
      final setuju = await penanda.tanya(
        () => konfirmasi(
          navigator,
          judul: 'Muat ulang sekarang?',
          isi: tertunda
              ? 'Ada perubahan yang belum terkirim ke server. Memuat ulang sekarang akan menghapusnya.'
              : hilang
              ? 'Perubahan yang belum disimpan akan hilang.'
              : 'Jawaban yang sudah kamu ketik tetap ada. Berkas yang baru dipilih perlu dipilih lagi.',
          ya: 'Muat ulang',
          bahaya: hilang,
        ),
      );
      if (!setuju) return;
    }
    // Sudah ditanya di sini; tanpa ini browser bertanya sekali lagi.
    lepasSemuaTahan();
    widget.muatUlang();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
