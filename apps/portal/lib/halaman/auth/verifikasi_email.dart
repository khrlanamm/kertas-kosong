import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../layanan/auth.dart';
import '../../widget/umum.dart';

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
    return Scaffold(
      appBar: AppBar(title: const Text('Verifikasi email')),
      body: SingleChildScrollView(
        child: Lebar(
          maks: 560,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Cek email kamu', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                'Kami mengirim tautan verifikasi ke $email. Tekan tautan itu, lalu kembali ke sini. '
                'Jika tidak ada di kotak masuk, periksa folder Spam.',
              ),
              const SizedBox(height: 20),
              FilledButton(onPressed: _sibuk ? null : _periksa, child: const Text('Saya sudah verifikasi')),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: _sibuk ? null : _kirimUlang, child: const Text('Kirim ulang email')),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _sibuk ? null : () => ref.read(layananAuthProvider).keluar(),
                child: const Text('Salah email? Keluar dan daftar lagi'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
