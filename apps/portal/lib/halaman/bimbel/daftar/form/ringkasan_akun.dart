import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../tema.dart';
import '../../../../widget/bimbel/foto_akun.dart';
import '../../../../widget/ringkasan_profil.dart';
import '../../../../widget/spanduk.dart';
import 'isian_form.dart';
import 'kolom.dart';

/// Bagian "Data dari profil": data yang ikut tersalin ke pendaftaran (hanya bisa diubah di halaman Profil), email akun,
/// dan Foto Profil. Profil yang belum lengkap menahan pengiriman, dengan tombol "Lengkapi di profil".
class BagianDataAkun extends StatelessWidget {
  const BagianDataAkun({super.key, required this.isian, required this.email, required this.keProfil, required this.nonaktif});

  final IsianForm isian;
  final String email;

  /// Buka halaman Profil dengan tujuan kembali ke formulir ini.
  final VoidCallback keProfil;
  final bool nonaktif;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final galat = isian.cekProfil();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JudulBagian(
          BagianForm.akun.judul,
          keterangan: 'Data ini diambil dari profilmu dan ikut terkirim bersama pendaftaran. Untuk mengubahnya, buka Profil.',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const ValueKey('tombol-ubah-profil'),
            onPressed: nonaktif ? null : keProfil,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Ubah di profil'),
          ),
        ),
        const SizedBox(height: Jarak.s4),
        Container(
          key: const ValueKey('ringkasan-akun'),
          padding: const EdgeInsets.all(Jarak.s4),
          decoration: BoxDecoration(color: Warna.tinta50, border: Border.all(color: Warna.garis), borderRadius: Sudut.rSedang),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (email.isNotEmpty) BarisRingkasan(label: 'Email', nilai: email),
              for (final b in barisProfil(isian.akun?.isiProfil)) BarisRingkasan(key: ValueKey('akun-${b.kunci}'), label: b.label, nilai: b.nilai),
              const SizedBox(height: Jarak.s2),
              Text('Foto Profil', style: tema.labelMedium?.copyWith(color: Warna.teksRedup)),
              const SizedBox(height: Jarak.s1),
              const FotoAkunFormulir(),
            ],
          ),
        ),
        if (galat != null) ...[
          const SizedBox(height: Jarak.s3),
          Spanduk(
            key: const ValueKey('akun-belum-lengkap'),
            nada: Nada.bahaya,
            judul: galat,
            pesan: 'Setelah disimpan di Profil, kamu kembali ke formulir ini.',
            aksi: FilledButton.icon(
              key: const ValueKey('tombol-lengkapi-profil'),
              onPressed: nonaktif ? null : keProfil,
              icon: const Icon(Icons.person_outline),
              label: const Text('Lengkapi di profil'),
            ),
          ),
        ],
      ],
    );
  }
}

/// Foto Profil di dalam kartu "Data dari profil" (hanya dibaca). Gagal memuat tidak menghalangi pengiriman: server tetap
/// memeriksa; tombol "Coba lagi" memuat ulang.
class FotoAkunFormulir extends ConsumerWidget {
  const FotoAkunFormulir({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final foto = ref.watch(fotoAkunProvider);
    if (foto.isLoading && !foto.hasValue) {
      return const Row(
        children: [
          SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          SizedBox(width: Jarak.s2),
          Expanded(child: Text('Memuat foto profil...')),
        ],
      );
    }
    if (foto.hasError && !foto.hasValue) {
      return Wrap(
        key: const ValueKey('foto-akun-gagal'),
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Jarak.s2,
        children: [
          Text('Foto profil belum bisa dimuat. ${GalatBimbel.dari(foto.error!).pesan}'),
          TextButton(key: const ValueKey('coba-lagi-foto-akun'), onPressed: () => ref.invalidate(fotoAkunProvider), child: const Text('Coba lagi')),
        ],
      );
    }
    final f = foto.requireValue;
    final bytes = f.bytes;
    if (f.ada) {
      return Align(
        alignment: Alignment.centerLeft,
        child: bytes == null ? const Text('Foto profil sudah ada.') : PratinjauFotoAkun(bytes: bytes),
      );
    }
    return Text(pesanFotoProfilBelumAda, key: const ValueKey('galat-foto-akun'), style: gayaGalat(context));
  }
}
