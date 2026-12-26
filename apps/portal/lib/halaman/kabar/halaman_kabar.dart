import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/bimbel/model_kabar.dart';
import '../../data/bimbel/providers_bimbel.dart';
import '../../data/bimbel/providers_kabar.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../rute_bimbel/rute_path.dart';
import '../../tema.dart';
import '../../util/bimbel/kabar.dart';
import '../../util/waktu.dart';
import '../../widget/bilah_atas.dart';
import '../../widget/kepala_halaman.dart';
import '../../widget/konten.dart';
import '../../widget/umum.dart';
import 'formulir_kabar.dart';

/// Halaman `/kabar`: riwayat kabar umum dan kabar program tempat akun ini diterima, terbaru dulu, termasuk popup yang sudah
/// ditutup. Formulir bisa diisi atau diubah dari sini selama masih dibuka. Membuka halaman ini menandai semua kabar sudah
/// dilihat (lonceng kembali nol), termasuk yang datang selagi halaman terbuka; penanda "Baru" tetap tampil selama itu.
class HalamanKabar extends ConsumerStatefulWidget {
  const HalamanKabar({super.key});

  @override
  ConsumerState<HalamanKabar> createState() => _HalamanKabarState();
}

class _HalamanKabarState extends ConsumerState<HalamanKabar> {
  /// Terbitan ([Kabar.kunciTerbit]) yang pernah baru selama halaman terbuka, sebelum ditandai dilihat.
  final Set<String> _baru = {};

  /// Terbitan yang sudah ikut ditandai, dan '' untuk dokumen bacaan yang belum ada. Tiap kunci memicu paling banyak satu tulisan:
  /// tanpa itu tulisan yang gagal diulang di setiap pembangunan.
  final Set<String> _ditandai = {};

  void _tandai(KeadaanKabar keadaan) {
    _baru.addAll([
      for (final b in keadaan.butir)
        if (keadaan.baru(b)) b.kabar.kunciTerbit,
    ]);
    if (!keadaan.perluDitandai) return;
    final kunci = {
      if (keadaan.bacaan == null) '',
      for (final b in keadaan.butir)
        if (kabarBaru(b, keadaan.bacaan, keadaan.sekarang, penerimaanTetap: false)) b.kabar.kunciTerbit,
    };
    if (_ditandai.containsAll(kunci)) return;
    _ditandai.addAll(kunci);
    final uid = ref.read(uidAktifProvider);
    if (uid == null) return;
    final repo = ref.read(repoBimbelProvider);
    // Ditulis setelah frame supaya tidak mengubah provider di tengah pembangunan.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(tandaiKabarDilihat(repo, uid, keadaan.bacaan).catchError((Object _) {}));
    });
  }

  void _ulangi() {
    ref.invalidate(pendaftaranKabarSayaProvider);
    ref.invalidate(kabarUmumProvider);
    ref.invalidate(bacaanKabarProvider);
  }

  @override
  Widget build(BuildContext context) {
    final keadaan = ref.watch(keadaanKabarProvider);
    final isi = switch (keadaan) {
      AsyncValue(:final value?) => _daftar(context, value),
      AsyncValue(:final error?) => PesanGalat(GalatBimbel.dari(error).pesan, ulangi: _ulangi),
      _ => const Memuat(pesan: 'Memuat kabar'),
    };
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go(Rute.akar)),
        title: const Text('Kabar'),
        actions: const [MenuAkun()],
      ),
      body: isi,
    );
  }

  Widget _daftar(BuildContext context, KeadaanKabar keadaan) {
    _tandai(keadaan);
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Lebar(
          maks: 760,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const KepalaHalaman(judul: 'Kabar', keterangan: 'Pengumuman dan formulir dari panitia, terbaru di atas.'),
              if (keadaan.butir.isEmpty)
                const Kosong(ikon: Icons.notifications_none, judul: 'Belum ada kabar', pesan: 'Pengumuman dan formulir dari panitia akan tampil di sini.')
              else
                for (final b in keadaan.butir)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Jarak.s4),
                    child: KartuKabar(
                      key: ValueKey('kabar-${b.kabar.kunciBacaan}'),
                      butir: b,
                      baru: _baru.contains(b.kabar.kunciTerbit),
                      sekarang: keadaan.sekarang,
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Satu kabar di halaman Kabar: asal (program atau umum), penanda baru, judul, waktu, isi Markdown, dan tombol formulir.
class KartuKabar extends StatelessWidget {
  const KartuKabar({super.key, required this.butir, required this.baru, required this.sekarang});

  final ButirKabar butir;
  final bool baru;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context) {
    final k = butir.kabar;
    final tema = Theme.of(context).textTheme;
    final waktu = waktuBaruKabar(k);
    final sampai = k.sampai;
    final formulir = k.jenis == JenisKabar.formulir;
    final terbuka = formulir && formulirTerbuka(k, sekarang);
    // Pesan penerimaan tanpa pertanyaan (A-183): cukup satu tombol konfirmasi, jadi tidak disebut formulir.
    final konfirmasi = formulir && (k.formulir?.konfirmasiSaja ?? false);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s2,
              children: [
                LabelProgramKabar(programId: k.programId),
                if (konfirmasi)
                  const Label('Konfirmasi', ikon: Icons.task_alt)
                else if (formulir)
                  const Label('Formulir', ikon: Icons.assignment_outlined),
                if (baru) const Label('Baru', nada: Nada.sorot),
              ],
            ),
            const SizedBox(height: Jarak.s3),
            Text(k.judul, style: tema.titleMedium),
            if (waktu != null) Text(formatTanggalSingkat(waktu), style: tema.bodySmall?.copyWith(color: Warna.teksRedup)),
            if (k.isi.trim().isNotEmpty) ...[const SizedBox(height: Jarak.s3), Konten(k.isi)],
            if (formulir) ...[
              const SizedBox(height: Jarak.s3),
              if (sampai != null)
                Text(
                  terbuka ? 'Dibuka sampai ${formatTanggalJam(sampai)}.' : 'Ditutup ${formatTanggalJam(sampai)}.',
                  style: tema.bodySmall?.copyWith(color: Warna.teksRedup),
                ),
              const SizedBox(height: Jarak.s2),
              Wrap(
                spacing: Jarak.s3,
                runSpacing: Jarak.s2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (butir.sudahDiisi)
                    Label(
                      konfirmasi
                          ? 'Sudah dikonfirmasi'
                          : butir.tanpaJawaban
                          ? 'Sudah ditanggapi'
                          : 'Sudah diisi',
                      nada: Nada.sukses,
                      ikon: Icons.check_circle_outline,
                    ),
                  if (terbuka && konfirmasi && !butir.sudahDiisi)
                    FilledButton.icon(
                      onPressed: () => unawaited(bukaFormulirKabar(context, butir)),
                      icon: const Icon(Icons.task_alt),
                      label: const Text('Buka konfirmasi'),
                    )
                  else if (terbuka && konfirmasi)
                    const SizedBox.shrink()
                  else if (terbuka && butir.sudahDiisi && !butir.tanpaJawaban)
                    OutlinedButton.icon(
                      onPressed: () => unawaited(bukaFormulirKabar(context, butir)),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Ubah jawaban'),
                    )
                  else if (terbuka)
                    FilledButton.icon(
                      onPressed: () => unawaited(bukaFormulirKabar(context, butir)),
                      icon: const Icon(Icons.edit_note),
                      label: const Text('Isi formulir'),
                    )
                  else if (!butir.sudahDiisi)
                    Text(konfirmasi ? 'Konfirmasi ini sudah ditutup.' : 'Formulir ini sudah ditutup.', style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
