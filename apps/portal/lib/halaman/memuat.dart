import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../layanan/bimbel/galat_bimbel.dart';
import '../tema.dart';
import '../widget/merek.dart';

/// Tampil di `/` dan `/memuat` selama akun, profil, dan konteks dibaca. Meneruskan tahap terakhir layar muat HTML
/// (web/muat.js, "Memeriksa akunmu") supaya peralihannya tidak terasa sebagai layar baru.
///
/// Bila profil gagal dibaca, halaman ini menampilkan galatnya dengan "Coba lagi" dan "Keluar" (lihat `StatusProfil.gagal`).
/// Bila pembacaannya belum selesai sesudah [batasLambat], koneksinya disebut: pembacaan itu lanjut sendiri saat tersambung.
class HalamanMemuat extends ConsumerStatefulWidget {
  const HalamanMemuat({super.key});

  static const Duration batasLambat = Duration(seconds: 10);

  @override
  ConsumerState<HalamanMemuat> createState() => _HalamanMemuatState();
}

class _HalamanMemuatState extends ConsumerState<HalamanMemuat> {
  Timer? _penanda;
  bool _lambat = false;

  @override
  void initState() {
    super.initState();
    _penanda = Timer(HalamanMemuat.batasLambat, () => setState(() => _lambat = true));
  }

  @override
  void dispose() {
    _penanda?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pengguna = ref.watch(penggunaProvider);
    final gagal = pengguna.hasError && !pengguna.hasValue && !pengguna.isLoading;
    return Scaffold(
      backgroundColor: Warna.kertas,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [const MerekPortal(ukuran: 56), const SizedBox(height: 32), ...gagal ? _gagal(pengguna.error!) : _memuat(context)],
          ),
        ),
      ),
    );
  }

  List<Widget> _memuat(BuildContext context) => [
    const SizedBox(
      width: 200,
      child: LinearProgressIndicator(
        minHeight: 6,
        borderRadius: BorderRadius.all(Radius.circular(3)),
        backgroundColor: Warna.tintaMuda,
        color: Warna.tinta,
        semanticsLabel: 'Memeriksa akunmu',
      ),
    ),
    const SizedBox(height: 14),
    Text(
      'Memeriksa akunmu...',
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: Warna.tintaTua),
    ),
    if (_lambat) ...[
      const SizedBox(height: Jarak.s3),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: const Text(
          'Belum tersambung ke server. Periksa koneksi internetmu. Halaman ini lanjut sendiri setelah tersambung.',
          textAlign: TextAlign.center,
        ),
      ),
    ],
  ];

  List<Widget> _gagal(Object galat) => [
    ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Text('Profilmu belum terbaca. ${GalatBimbel.dari(galat).pesan}', textAlign: TextAlign.center),
    ),
    const SizedBox(height: Jarak.s4),
    Wrap(
      spacing: Jarak.s2,
      runSpacing: Jarak.s2,
      alignment: WrapAlignment.center,
      children: [
        FilledButton(onPressed: () => ref.invalidate(penggunaProvider), child: const Text('Coba lagi')),
        TextButton(onPressed: () => ref.read(layananAuthProvider).keluarTetapKeTujuan(), child: const Text('Keluar')),
      ],
    ),
  ];
}
