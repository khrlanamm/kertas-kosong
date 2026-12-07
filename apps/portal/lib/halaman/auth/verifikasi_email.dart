import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../layanan/auth.dart';
import '../../rute_bimbel/tujuan_daftar.dart';
import '../../tema.dart';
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

class _HalamanVerifikasiEmailState extends ConsumerState<HalamanVerifikasiEmail> {
  bool _sibuk = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _periksaDiam());
  }

  /// Orang yang kembali dari tautan di email membuka halaman ini dengan data akun lama di perangkat: periksa sekali tanpa
  /// menunggu tombol.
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
    } on FirebaseAuthException catch (e) {
      if (mounted) tampilkanPesan(context, pesanGalatAuth(e), galat: true);
    } catch (_) {
      if (mounted) tampilkanPesan(context, 'Terjadi kesalahan. Coba lagi.', galat: true);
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
            Text(
              'Kami mengirim tautan verifikasi ke $email. Tekan tautan itu, lalu kembali ke sini. '
              'Jika tidak ada di kotak masuk, periksa folder Spam.',
              textAlign: TextAlign.center,
              style: tema.bodyMedium?.copyWith(color: Warna.teksRedup),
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
              onPressed: _sibuk
                  ? null
                  : () {
                      final auth = ref.read(layananAuthProvider);
                      tujuan == null ? auth.keluar() : auth.keluarTetapKeTujuan();
                    },
              child: const Text('Salah email? Keluar dan daftar lagi', textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}
