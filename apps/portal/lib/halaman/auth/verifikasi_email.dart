import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../layanan/auth.dart';
import '../../tema.dart';
import '../../widget/umum.dart';
import 'kerangka_gerbang.dart';

/// Gerbang untuk akun email dan kata sandi yang belum memverifikasi emailnya.
class HalamanVerifikasiEmail extends ConsumerStatefulWidget {
  const HalamanVerifikasiEmail({super.key});

  @override
  ConsumerState<HalamanVerifikasiEmail> createState() => _HalamanVerifikasiEmailState();
}

class _HalamanVerifikasiEmailState extends ConsumerState<HalamanVerifikasiEmail> {
  bool _sibuk = false;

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
    await ref.read(layananAuthProvider).kirimVerifikasi();
    if (mounted) tampilkanPesan(context, 'Email verifikasi dikirim ulang.');
  });

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(authProvider).value?.email ?? '-';
    final tema = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Verifikasi email')),
      body: KerangkaGerbang(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
              onPressed: _sibuk ? null : () => ref.read(layananAuthProvider).keluar(),
              child: const Text('Salah email? Keluar dan daftar lagi', textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}
