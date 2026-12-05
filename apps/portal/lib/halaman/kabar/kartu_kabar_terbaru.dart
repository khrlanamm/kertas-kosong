import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/bimbel/providers_kabar.dart';
import '../../rute_bimbel/rute_path.dart';
import '../../tema.dart';
import '../../util/bimbel/kabar.dart';
import '../../util/waktu.dart';
import '../../widget/kartu_bagian.dart';
import '../../widget/umum.dart';

/// Kartu **Kabar terbaru** di beranda (peserta, tentor, fasilitator, dan kartu pengarah): paling banyak [maks] kabar terbaru
/// yang terlihat akun ini, dari [keadaanKabarProvider] yang sama dengan lonceng. Penanda **Baru** memakai aturan lonceng
/// ([KeadaanKabar.baru]). Belum ada alamat untuk satu kabar, jadi mengetuk baris atau **Lihat semua kabar** membuka `/kabar`;
/// hanya halaman itu yang menandai kabar sudah dilihat, kartu ini tidak menulis apa pun.
///
/// Tidak tampil sama sekali (tanpa jarak) selama kabar memuat, saat gagal dimuat, atau bila belum ada kabar, supaya beranda
/// tidak berkedip dan galat kabar tidak mengganggu isi beranda lain. [jarakAtas] dan [jarakBawah] hanya dipakai bila tampil.
class KartuKabarTerbaru extends ConsumerWidget {
  const KartuKabarTerbaru({super.key, this.jarakAtas = 0, this.jarakBawah = 0});

  /// Jumlah kabar paling banyak di kartu.
  static const int maks = 3;

  final double jarakAtas;
  final double jarakBawah;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keadaan = ref.watch(keadaanKabarProvider).value;
    if (keadaan == null || keadaan.butir.isEmpty) return const SizedBox.shrink();
    final tampil = keadaan.butir.take(maks).toList();
    void buka() => context.push(Rute.kabar);
    return Padding(
      padding: EdgeInsets.only(top: jarakAtas, bottom: jarakBawah),
      child: KartuBagian(
        judul: 'Kabar terbaru',
        ikon: Icons.campaign_outlined,
        tautan: TextButton.icon(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: buka,
          icon: const Icon(Icons.arrow_forward),
          label: const Text('Lihat semua kabar'),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < tampil.length; i++) ...[
              if (i > 0) const Divider(height: Jarak.s2),
              _BarisKabar(key: ValueKey('kabar-terbaru-${tampil[i].kabar.kunciBacaan}'), butir: tampil[i], baru: keadaan.baru(tampil[i]), buka: buka),
            ],
          ],
        ),
      ),
    );
  }
}

/// Satu kabar di kartu: judul (paling banyak dua baris), penanda Baru, dan tanggal singkat.
class _BarisKabar extends StatelessWidget {
  const _BarisKabar({super.key, required this.butir, required this.baru, required this.buka});

  final ButirKabar butir;
  final bool baru;
  final VoidCallback buka;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final k = butir.kabar;
    final waktu = waktuBaruKabar(k);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: Jarak.s2),
      minTileHeight: 48,
      title: Text(k.judul, maxLines: 2, overflow: TextOverflow.ellipsis, style: tema.titleSmall),
      subtitle: baru || waktu != null
          ? Padding(
              padding: const EdgeInsets.only(top: Jarak.s1),
              child: Wrap(
                spacing: Jarak.s2,
                runSpacing: Jarak.s1,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (baru) const Label('Baru', nada: Nada.sorot),
                  if (waktu != null) Text(formatTanggalSingkat(waktu), style: tema.bodySmall?.copyWith(color: Warna.teksRedup)),
                ],
              ),
            )
          : null,
      trailing: const Icon(Icons.chevron_right),
      onTap: buka,
    );
  }
}
