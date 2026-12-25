import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../tema.dart';
import '../../../../util/profil.dart' show kunciDataStatus;
import '../../../../widget/bimbel/foto_akun.dart';
import '../../../../widget/data_otomatis.dart';
import '../../../../widget/ringkasan_profil.dart';
import '../../../../widget/spanduk.dart';
import 'isian_form.dart';
import 'kolom.dart';

/// Bagian "Data dari profil": data yang ikut tersalin ke pendaftaran (hanya bisa diubah di halaman Profil), dalam dua
/// kotak yang terbuka di awal: "Data profil" (termasuk email akun dan Foto Profil) dan "Data status". Tombol ke Profil dan
/// peringatan profil belum lengkap ada di luar kotak, jadi tetap terlihat saat ditutup. Profil yang belum lengkap menahan
/// pengiriman, dengan tombol "Lengkapi di profil".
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
    final baris = barisProfil(isian.akun?.isiProfil);
    Widget satu(BarisProfil b) => BarisRingkasan(key: ValueKey('akun-${b.kunci}'), label: b.label, nilai: b.nilai);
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
        Column(
          key: const ValueKey('ringkasan-akun'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KotakLipat(
              key: const ValueKey('akun-data-profil'),
              judul: judulDataProfil,
              terbukaAwal: true,
              children: [
                if (email.isNotEmpty) BarisRingkasan(label: 'Email', nilai: email),
                for (final b in baris)
                  if (!kunciDataStatus(b.kunci)) satu(b),
                const SizedBox(height: Jarak.s2),
                Text('Foto profil', style: tema.labelMedium?.copyWith(color: Warna.teksRedup)),
                const SizedBox(height: Jarak.s1),
                const FotoAkunFormulir(),
              ],
            ),
            const SizedBox(height: Jarak.s3),
            KotakLipat(
              key: const ValueKey('akun-data-status'),
              judul: judulDataStatus,
              terbukaAwal: true,
              children: [
                for (final b in baris)
                  if (kunciDataStatus(b.kunci)) satu(b),
              ],
            ),
          ],
        ),
        if (galat != null) ...[
          const SizedBox(height: Jarak.s3),
          SizedBox(key: isian.jangkar('akun'), height: 0),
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
