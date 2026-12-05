import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../tema.dart';
import '../../../../widget/bimbel/foto_akun.dart';
import '../../../../widget/spanduk.dart';
import 'isian_form.dart';
import 'kolom.dart';

/// Bagian "Data dari akun": semua data akun yang ikut terkirim bersama pendaftaran (dari profil, hanya bisa diubah di
/// halaman Profil), email akun, dan untuk bimbel foto formal di profil. Kolom wajib yang kosong atau tidak sah langsung
/// ditandai, dan tombol "Lengkapi di profil" membawa ke Profil. Selama ada galat di sini pendaftaran tidak bisa dikirim.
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
              if (email.isNotEmpty) _Baris(label: 'Email', nilai: email),
              for (final k in isian.kolomAkun) _Baris(key: ValueKey('akun-${k.name}'), label: k.label, nilai: isian.tampilAkun(k), galat: isian.galatAkun(k)),
              if (!isian.seminar) ...[
                const SizedBox(height: Jarak.s2),
                Text('Foto formal', style: tema.labelMedium?.copyWith(color: Warna.teksRedup)),
                const SizedBox(height: Jarak.s1),
                const FotoAkunFormulir(),
              ],
            ],
          ),
        ),
        if (isian.akunBelumLengkap) ...[
          const SizedBox(height: Jarak.s3),
          Spanduk(
            key: const ValueKey('akun-belum-lengkap'),
            nada: Nada.bahaya,
            judul: 'Lengkapi data akun di profil sebelum mengirim.',
            pesan: 'Data yang ditandai di atas belum diisi atau belum sesuai. Setelah disimpan di Profil, kamu kembali ke formulir ini.',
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

/// Satu baris data akun: label, nilai (atau "Belum diisi"), dan galatnya bila ada.
class _Baris extends StatelessWidget {
  const _Baris({super.key, required this.label, required this.nilai, this.galat});

  final String label;
  final String nilai;
  final String? galat;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final g = galat;
    return Padding(
      padding: const EdgeInsets.only(bottom: Jarak.s2),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: tema.labelMedium?.copyWith(color: Warna.teksRedup)),
            Text(
              nilai.isEmpty ? 'Belum diisi' : nilai,
              style: tema.bodyMedium?.copyWith(color: nilai.isEmpty ? Warna.teksRedup : Warna.tinta900, fontStyle: nilai.isEmpty ? FontStyle.italic : null),
            ),
            if (g != null) Text(g, style: gayaGalat(context)),
          ],
        ),
      ),
    );
  }
}

/// Foto formal di profil di dalam kartu "Data dari akun" (hanya dibaca). Foto yang belum ada tetapi bisa diambil dari
/// pendaftaran sebelumnya tidak menghalangi pengiriman: server memakainya dan menyimpannya di profil. Gagal memuat juga tidak
/// menghalangi (server tetap memeriksa); tombol "Coba lagi" memuat ulang.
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
          Expanded(child: Text('Memuat foto formal...')),
        ],
      );
    }
    if (foto.hasError && !foto.hasValue) {
      return Wrap(
        key: const ValueKey('foto-akun-gagal'),
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Jarak.s2,
        children: [
          Text('Foto formal belum bisa dimuat. ${GalatBimbel.dari(foto.error!).pesan}'),
          TextButton(key: const ValueKey('coba-lagi-foto-akun'), onPressed: () => ref.invalidate(fotoAkunProvider), child: const Text('Coba lagi')),
        ],
      );
    }
    final f = foto.requireValue;
    final bytes = f.bytes;
    if (f.ada) {
      return Align(
        alignment: Alignment.centerLeft,
        child: bytes == null ? const Text('Foto formal sudah ada di profil.') : PratinjauFotoAkun(bytes: bytes),
      );
    }
    if (f.bisaAdopsi) {
      return const Text('Foto formal dari pendaftaran sebelumnya akan dipakai dan disimpan di profil.', key: ValueKey('foto-akun-adopsi'));
    }
    return Text(pesanFotoAkunBelumAda, key: const ValueKey('galat-foto-akun'), style: gayaGalat(context));
  }
}
