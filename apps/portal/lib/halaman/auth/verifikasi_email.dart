import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../layanan/auth.dart';
import '../../rute_bimbel/tujuan_daftar.dart';
import '../../tema.dart';
import '../../widget/spanduk.dart';
import '../../widget/umum.dart';
import 'kerangka_gerbang.dart';
import 'langkah_daftar.dart';

/// Gerbang untuk akun email dan kata sandi yang belum memverifikasi emailnya.
class HalamanVerifikasiEmail extends ConsumerStatefulWidget {
  const HalamanVerifikasiEmail({super.key, this.ke});

  /// Tujuan sesudah gerbang; tautan pendaftaran dibawa terus.
  final String? ke;

  @override
  ConsumerState<HalamanVerifikasiEmail> createState() => _HalamanVerifikasiEmailState();
}

class _HalamanVerifikasiEmailState extends ConsumerState<HalamanVerifikasiEmail> with WidgetsBindingObserver {
  bool _sibuk = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
      ..addObserver(this)
      ..addPostFrameCallback((_) => _periksaDiam());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_periksaDiam());
  }

  /// Orang yang membuka tautan di email kembali ke sini dengan data akun lama di perangkat, di halaman baru atau di tab yang tadi
  /// ditinggalkan: periksa sekali tanpa menunggu tombol.
  Future<void> _periksaDiam() async {
    if (!mounted) return;
    try {
      final sudah = await ref.read(layananAuthProvider).muatUlang();
      if (sudah && mounted) ref.read(verifikasiEmailProvider.notifier).naik();
    } catch (_) {
      // Tombol "Saya sudah verifikasi" tetap ada.
    }
  }

  Future<void> _jalankan(Future<void> Function() aksi) async {
    setState(() => _sibuk = true);
    try {
      await aksi();
    } catch (e) {
      if (mounted) tampilkanPesan(context, pesanGalatAuth(e, aksi: AksiAuth.verifikasi), galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _periksa() => _jalankan(() async {
    final sudah = await ref.read(layananAuthProvider).muatUlang();
    if (!mounted) return;
    if (sudah) {
      ref.read(verifikasiEmailProvider.notifier).naik();
    } else {
      tampilkanPesan(context, 'Email belum terverifikasi. Tekan tautan di email, lalu coba lagi.', galat: true);
    }
  });

  Future<void> _kirimUlang() => _jalankan(() async {
    await ref.read(layananAuthProvider).kirimVerifikasi(lanjutUrl: urlLanjut(widget.ke, Uri.base));
    if (mounted) tampilkanPesan(context, 'Email verifikasi dikirim ulang.');
  });

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(authProvider).value?.email ?? '-';
    final tema = Theme.of(context).textTheme;
    final tujuan = tujuanDaftar(widget.ke);
    return Scaffold(
      appBar: AppBar(title: const Text('Verifikasi email')),
      body: KerangkaGerbang(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (tujuan != null) ...[LangkahDaftar(tujuan: tujuan, langkah: 1), const SizedBox(height: Jarak.s5)],
            Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(color: Warna.tinta100, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: const Icon(Icons.mark_email_unread_outlined, size: 32, color: Warna.tinta700),
              ),
            ),
            const SizedBox(height: Jarak.s4),
            Semantics(
              header: true,
              child: Text('Cek email kamu', textAlign: TextAlign.center, style: tema.headlineSmall),
            ),
            const SizedBox(height: Jarak.s2),
            ValueListenableBuilder(
              valueListenable: ref.watch(layananAuthProvider).kirimVerifikasiStatus,
              builder: (context, status, _) {
                final gagal = status == KirimVerifikasi.gagal;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      gagal
                          ? 'Kami perlu memastikan $email milikmu.'
                          : 'Kami mengirim tautan verifikasi ke $email. Tekan tautan itu, lalu kembali ke sini. '
                                'Jika tidak ada di kotak masuk, periksa folder Spam.',
                      textAlign: TextAlign.center,
                      style: tema.bodyMedium?.copyWith(color: Warna.teksRedup),
                    ),
                    if (gagal) ...const [
                      SizedBox(height: Jarak.s4),
                      Spanduk(nada: Nada.bahaya, umumkan: true, pesan: 'Email verifikasi belum terkirim. Tekan "Kirim ulang email".'),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: Jarak.s6),
            FilledButton(
              onPressed: _sibuk ? null : _periksa,
              child: const Text('Saya sudah verifikasi', textAlign: TextAlign.center),
            ),
            const SizedBox(height: Jarak.s3),
            OutlinedButton(
              onPressed: _sibuk ? null : _kirimUlang,
              child: const Text('Kirim ulang email', textAlign: TextAlign.center),
            ),
            const SizedBox(height: Jarak.s2),
            TextButton(
              onPressed: _sibuk ? null : () => ref.read(layananAuthProvider).keluarUntukDaftarLagi(tetapKeTujuan: tujuan != null),
              child: const Text('Salah email? Keluar dan daftar lagi', textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}
