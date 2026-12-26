import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'data/providers.dart';
import 'halaman/kabar/penjaga_kabar.dart';
import 'konfigurasi.dart';
import 'layanan/bimbel/lapor_foto.dart';
import 'rute.dart';
import 'rute_bimbel/rute_path.dart';
import 'rute_bimbel/tentukan_redirect.dart' show keDariAlamat;
import 'rute_bimbel/tujuan_daftar.dart' show tujuanAbsen;
import 'tema.dart';
import 'util/bimbel/jam_server.dart' show jamServerProvider;
import 'util/siap.dart';
import 'widget/konten.dart';
import 'widget/penanda_lambat.dart';
import 'widget/penjaga_akun.dart';
import 'widget/penjaga_keyboard.dart';
import 'widget/penjaga_tulis.dart';
import 'widget/penjaga_versi.dart';

class PortalApp extends ConsumerStatefulWidget {
  const PortalApp({super.key});

  @override
  ConsumerState<PortalApp> createState() => _PortalAppState();
}

/// Memantau router sampai halaman tujuan pertama (bukan `/` atau `/memuat`) tampil, lalu memberi tahu layar muat HTML
/// supaya memudar. Layar muat menutupi `HalamanMemuat` selama akun dibaca, jadi pengguna hanya melihat satu layar muat.
class _PortalAppState extends ConsumerState<PortalApp> {
  GoRouter? _router;
  bool _sudahSiap = false;
  Timer? _siapkanKonten;

  static final RegExp _alamatTanpaKonten = RegExp(r'^/(absen|v(/[^/]*)?)/?$');

  /// Halaman absen dan verifikasi dokumen tidak memuat Markdown, dan sering dibuka banyak orang sekaligus di jaringan yang padat. Yang
  /// memindai QR absen sebelum masuk membuka halaman gerbangnya dulu, dengan absen sebagai tujuannya.
  static bool _tanpaKonten(Uri alamat) => _alamatTanpaKonten.hasMatch(alamat.path) || tujuanAbsen(keDariAlamat(alamat));

  /// Pasang pendengar ke router yang sedang dipakai; pendengar di router lama dilepas dulu.
  void _pantau(GoRouter router) {
    if (_sudahSiap || identical(router, _router)) return;
    _lepas();
    _router = router;
    router.routerDelegate.addListener(_periksaLokasi);
    _periksaLokasi();
  }

  void _lepas() {
    _router?.routerDelegate.removeListener(_periksaLokasi);
    _router = null;
  }

  void _periksaLokasi() {
    final router = _router;
    if (_sudahSiap || router == null) return;
    final konfigurasi = router.routerDelegate.currentConfiguration;
    // Kosong tanpa galat berarti lokasi awal belum diurai.
    if (konfigurasi.isEmpty && konfigurasi.error == null) return;
    final jalur = konfigurasi.uri.path;
    if (jalur.isEmpty || jalur == Rute.akar || jalur == Rute.memuat) return;
    _sudahSiap = true;
    _lepas();
    unawaited(_kirimSiap());
  }

  Future<void> _kirimSiap() async {
    // Tunggu frame yang menggambar halaman tujuan. Font portal dibundel sebagai aset dan sudah termuat sebelum frame
    // pertama, jadi tidak ada font yang perlu ditunggu lagi.
    await WidgetsBinding.instance.endOfFrame;
    beriTahuPortalSiap();
    // Diam-diam, sesudah halaman pertama selesai memuat isinya sendiri. Bila gagal, halaman yang memerlukannya mencoba lagi.
    // `GoRouter.state` melempar bila alamatnya tidak dikenal, jadi alamatnya dibaca dari konfigurasinya.
    if (!mounted || _tanpaKonten(ref.read(ruteProvider).routerDelegate.currentConfiguration.uri)) return;
    _siapkanKonten = Timer(const Duration(seconds: 2), () => Konten.siapkan().ignore());
  }

  @override
  void dispose() {
    _siapkanKonten?.cancel();
    _lepas();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(ruteProvider);
    _pantau(router);
    // Profil gagal dibaca: router menahan di /memuat, yang menampilkan galat dan "Coba lagi". Layar muat HTML harus menyingkir.
    ref.listen(penggunaProvider, (_, p) {
      if (_sudahSiap || !p.hasError || p.hasValue || p.isLoading) return;
      _sudahSiap = true;
      _lepas();
      unawaited(_kirimSiap());
    });
    ref.listen(authProvider.select((a) => a.value?.uid), (_, uid) {
      if (uid == null) return;
      // Laporan unggah foto yang dulu gagal terkirim karena koneksi putus dikirim begitu akunnya terbaca lagi.
      unawaited(ref.read(pelaporFotoProvider).kirimTertunda());
      // Tanpa akun, server menolak menyebut jamnya dan jadwal berikutnya bisa 10 menit lagi.
      if (ref.exists(jamServerProvider)) unawaited(ref.read(jamServerProvider.notifier).selaraskanUlang());
    });
    return MaterialApp.router(
      // Judul sebelum halaman pertama tampil; selanjutnya `ikutiJudulTab` (rute.dart) menyebut halamannya.
      title: Konfigurasi.namaPortal,
      debugShowCheckedModeBanner: false,
      theme: buatTema(),
      routerConfig: ref.watch(konfigurasiRuteProvider),
      // Penjaga untuk semua halaman, dipasang di atas navigator (kegunaannya di kelas masing-masing). Popup kabar juga di sini supaya
      // berlaku untuk seminar, yang tidak memakai AnggotaShell.
      builder: (context, child) => PenjagaKeyboard(
        child: PenjagaAkun(
          child: PenjagaTulis(
            child: PenjagaVersi(
              router: router,
              child: PenandaLambat(
                child: PenjagaKabar(router: router, child: child ?? const SizedBox.shrink()),
              ),
            ),
          ),
        ),
      ),
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}

/// Ditampilkan jika aplikasi dijalankan tanpa konfigurasi Firebase.
class AplikasiTanpaKonfigurasi extends StatefulWidget {
  const AplikasiTanpaKonfigurasi({super.key});

  @override
  State<AplikasiTanpaKonfigurasi> createState() => _AplikasiTanpaKonfigurasiState();
}

class _AplikasiTanpaKonfigurasiState extends State<AplikasiTanpaKonfigurasi> {
  @override
  void initState() {
    super.initState();
    // Pesannya sendiri sudah halaman akhir, jadi layar muat HTML langsung dihapus.
    WidgetsBinding.instance.addPostFrameCallback((_) => beriTahuPortalSiap());
  }

  @override
  Widget build(BuildContext context) => const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Konfigurasi Firebase belum diisi.\n\n'
            'Jalankan dengan --dart-define-from-file=env/emulator.json (pengembangan) '
            'atau env/produksi.json (produksi).',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    ),
  );
}
