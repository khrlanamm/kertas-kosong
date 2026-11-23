import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_kelas.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/tautan.dart';
import '../../../util/waktu.dart';
import '../../konten.dart';
import '../../umum.dart';
import 'komponen_umum.dart';
import 'provider_bersama.dart';

/// Ukuran berkas yang mudah dibaca: "512 B", "48 KB", "1,5 MB".
String formatUkuranBerkas(int byte) {
  if (byte < 1024) return '$byte B';
  if (byte < 1024 * 1024) return '${formatAngka(byte / 1024)} KB';
  return '${formatAngka(byte / (1024 * 1024), desimal: 1)} MB';
}

/// Jalur berkas materi yang sah untuk pertemuan ini: `materi/{pid}/{pertemuanId}/{berkas}` tanpa `..`.
bool jalurMateriSah(String path, String pid, String pertemuanId) {
  final awalan = 'materi/$pid/$pertemuanId/';
  return path.startsWith(awalan) && path.length > awalan.length && !path.contains('..');
}

/// Daftar materi satu pertemuan, dimuat malas begitu widget ini dipasang (dan dilepas saat dibuang). Menampilkan judul dengan
/// jumlah, lalu tiap materi menurut jenisnya: tautan (host + peringatan sebelum dibuka), berkas (unduh lewat `getDownloadURL`),
/// dan catatan (dirender [Konten]).
class DaftarMateri extends ConsumerWidget {
  const DaftarMateri({super.key, required this.pid, required this.pertemuanId, this.tampilkanJudul = true});

  final String pid;
  final String pertemuanId;
  final bool tampilkanJudul;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kunci = (pid: pid, pertemuanId: pertemuanId);
    final materi = ref.watch(materiPertemuanProvider(kunci));
    return materi.when(
      loading: () => const Padding(padding: EdgeInsets.all(16), child: Memuat(pesan: 'Memuat materi')),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(materiPertemuanProvider(kunci))),
      data: (daftar) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (tampilkanJudul) ...[JudulBagian(daftar.isEmpty ? 'Materi' : 'Materi (${daftar.length})', ikon: Icons.attach_file), const SizedBox(height: 8)],
          if (daftar.isEmpty)
            const Text('Belum ada materi untuk pertemuan ini.', style: TextStyle(color: Colors.black87))
          else
            for (var i = 0; i < daftar.length; i++) ...[
              if (i > 0) const Divider(height: 24),
              ItemMateri(materi: daftar[i], pid: pid),
            ],
        ],
      ),
    );
  }
}

/// Satu materi. Berkas: tombol mengambil URL unduhan dan membukanya di tab baru; tombol dinonaktifkan selama proses.
class ItemMateri extends ConsumerStatefulWidget {
  const ItemMateri({super.key, required this.materi, required this.pid});

  final Materi materi;
  final String pid;

  @override
  ConsumerState<ItemMateri> createState() => _ItemMateriState();
}

class _ItemMateriState extends ConsumerState<ItemMateri> {
  bool _sibuk = false;

  Future<void> _unduh() async {
    final m = widget.materi;
    if (!jalurMateriSah(m.path, widget.pid, m.pertemuanId)) {
      tampilkanPesan(context, 'Berkas ini tidak bisa dibuka karena alamatnya tidak sah.', galat: true);
      return;
    }
    setState(() => _sibuk = true);
    try {
      final url = await ref.read(urlUnduhMateriProvider)(m.path);
      await ref.read(pembukaTautanProvider)(url);
    } catch (e) {
      if (mounted) tampilkanPesan(context, 'Berkas tidak bisa dibuka. ${GalatBimbel.dari(e).pesan}', galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.materi;
    final judul = m.judul.trim().isEmpty ? 'Materi tanpa judul' : m.judul.trim();
    final gaya = Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700);
    switch (m.jenis) {
      case JenisMateri.tautan:
        final host = hostDari(m.url);
        return _Baris(
          ikon: Icons.link,
          judul: judul,
          gaya: gaya,
          keterangan: host == null ? 'Tautan tidak valid' : 'Situs: $host',
          aksi: host == null
              ? null
              : OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(sasaranSentuh, sasaranSentuh)),
                  onPressed: () => bukaTautanLuar(context, ref, m.url),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Buka tautan'),
                ),
        );
      case JenisMateri.berkas:
        final rincian = [if (m.nama.isNotEmpty) m.nama, if (m.ukuran > 0) formatUkuranBerkas(m.ukuran)].join(' · ');
        return _Baris(
          ikon: Icons.description_outlined,
          judul: judul,
          gaya: gaya,
          keterangan: rincian.isEmpty ? 'Berkas' : rincian,
          aksi: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(sasaranSentuh, sasaranSentuh)),
            onPressed: _sibuk ? null : _unduh,
            icon: _sibuk ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.download_outlined),
            label: Text(_sibuk ? 'Menyiapkan' : 'Buka berkas'),
          ),
        );
      case JenisMateri.catatan:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ExcludeSemantics(child: Icon(Icons.sticky_note_2_outlined, color: Warna.tinta)),
                const SizedBox(width: 8),
                Expanded(child: Text(judul, style: gaya)),
              ],
            ),
            const SizedBox(height: 8),
            Konten(m.teks),
          ],
        );
    }
  }
}

class _Baris extends StatelessWidget {
  const _Baris({required this.ikon, required this.judul, required this.gaya, required this.keterangan, required this.aksi});

  final IconData ikon;
  final String judul;
  final TextStyle? gaya;
  final String keterangan;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Icon(ikon, color: Warna.tinta)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(judul, style: gaya),
                Text(keterangan, style: const TextStyle(color: Colors.black87)),
              ],
            ),
          ),
        ],
      ),
      if (aksi != null) ...[const SizedBox(height: 8), aksi!],
    ],
  );
}
