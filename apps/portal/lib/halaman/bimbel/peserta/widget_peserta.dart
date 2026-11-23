import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../util/bimbel/tautan.dart';
import '../../../util/waktu.dart';
import '../../../widget/umum.dart';
import 'logika_peserta.dart';
import 'provider_peserta.dart';

// Potongan tampilan yang dipakai beberapa bagian beranda peserta.

/// Tombol teks dengan sasaran sentuh minimal 48 dp.
final ButtonStyle gayaTombolTeks = TextButton.styleFrom(minimumSize: const Size(48, 48));

/// Kartu satu bagian beranda: judul (dengan ikon) dan isi, plus tautan opsional di bawah. Jarak bawah 16 sudah termasuk.
class KartuBagian extends StatelessWidget {
  const KartuBagian({super.key, required this.judul, required this.child, this.ikon, this.tautan});

  final String judul;
  final IconData? ikon;
  final Widget child;

  /// Tombol tautan di bawah isi (mis. "Lihat peringkat").
  final Widget? tautan;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (ikon != null) ...[
                  ExcludeSemantics(child: Icon(ikon, size: 22)),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Semantics(header: true, child: Text(judul, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
                ),
              ],
            ),
            const SizedBox(height: 12),
            child,
            if (tautan != null) ...[const SizedBox(height: 8), Align(alignment: Alignment.centerLeft, child: tautan)],
          ],
        ),
      ),
    ),
  );
}

/// Keadaan memuat, galat, atau data satu bagian, tanpa memblokir bagian lain.
Widget tampilAsync<T>(AsyncValue<T> nilai, {required Widget Function(T data) data, required VoidCallback ulangi, String pesanMemuat = 'Memuat'}) => nilai.when(
  skipLoadingOnReload: true,
  loading: () => Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Memuat(pesan: pesanMemuat)),
  error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: ulangi),
  data: data,
);

/// Teks kosong ringkas di dalam kartu (ikon dan kalimat).
class TeksKosong extends StatelessWidget {
  const TeksKosong(this.ikon, this.teks, {super.key});

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ExcludeSemantics(child: Icon(ikon, size: 20)),
      const SizedBox(width: 8),
      Expanded(child: Text(teks)),
    ],
  );
}

/// Buka [url] di tab baru bila lolos [sah]; selain itu atau bila gagal, tampilkan pesan Indonesia.
Future<void> bukaTautanAman(BuildContext context, WidgetRef ref, String url, {required bool Function(Object?) sah, String nama = 'Tautan'}) async {
  if (!sah(url)) {
    tampilkanPesan(context, '$nama tidak valid, jadi tidak dibuka.', galat: true);
    return;
  }
  final uri = Uri.tryParse(url);
  if (uri == null) {
    tampilkanPesan(context, '$nama tidak valid, jadi tidak dibuka.', galat: true);
    return;
  }
  var berhasil = false;
  try {
    berhasil = await ref.read(pembukaTautanProvider)(uri);
  } catch (_) {
    berhasil = false;
  }
  if (!berhasil && context.mounted) tampilkanPesan(context, '$nama tidak bisa dibuka. Salin tautannya atau coba lagi.', galat: true);
}

/// Tombol "Buka Google Meet" satu pertemuan. Aktif hanya dari 15 menit sebelum mulai sampai selesai dan bila tautannya ada
/// dan sah; selain itu dinonaktifkan dengan keterangan alasannya.
class TombolMeet extends ConsumerWidget {
  const TombolMeet({super.key, required this.programId, required this.pertemuan, required this.sekarang, this.label = 'Buka Google Meet'});

  final String programId;
  final Pertemuan pertemuan;
  final DateTime sekarang;
  final String label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    String? tautan;
    String? keterangan;
    if (!meetAktif(pertemuan, sekarang)) {
      final awal = awalMeet(pertemuan);
      keterangan = awal != null && sekarang.isBefore(awal) ? 'Tombol aktif ${jendelaMeetSebelum.inMinutes} menit sebelum kelas dimulai.' : 'Kelas ini sudah selesai.';
    } else {
      final meet = ref.watch(meetProgramProvider(programId));
      final daftar = meet.value;
      if (daftar != null) {
        final m = meetUntuk(daftar, pertemuan.id);
        if (m == null || !m.ada) {
          keterangan = 'Tautan belum dipasang fasilitator';
        } else if (!tautanMeetValid(m.tautan)) {
          keterangan = 'Tautan Meet tidak valid. Hubungi fasilitator.';
        } else {
          tautan = m.tautan;
        }
      } else if (meet.hasError) {
        keterangan = 'Tautan Meet belum bisa dimuat. Muat ulang halaman ini.';
      } else {
        keterangan = 'Memuat tautan Meet.';
      }
    }
    final url = tautan;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FilledButton.tonalIcon(
          onPressed: url == null ? null : () => bukaTautanAman(context, ref, url, sah: tautanMeetValid, nama: 'Tautan Meet'),
          icon: const Icon(Icons.videocam_outlined),
          label: Text(label),
        ),
        if (keterangan != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(keterangan, style: Theme.of(context).textTheme.bodySmall)),
      ],
    );
  }
}

/// Tombol "Absen" yang menuju halaman absen untuk pertemuan ini (kode diketik di sana).
class TombolAbsen extends StatelessWidget {
  const TombolAbsen({super.key, required this.programId, required this.pertemuanId});

  final String programId;
  final String pertemuanId;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: () => context.push(Rute.absen(programId: programId, pertemuanId: pertemuanId)),
    icon: const Icon(Icons.how_to_reg_outlined),
    label: const Text('Absen'),
  );
}

/// Jadwal satu pertemuan: tanggal, jam mulai, dan jam selesai.
String teksJadwal(Pertemuan p) {
  final a = p.mulai;
  if (a == null) return 'Belum dijadwalkan';
  final b = p.selesai;
  return b == null ? formatTanggalJam(a) : '${formatTanggalJam(a)} sampai ${formatJam(b)}';
}

/// Nama mapel dan nomor fase, mis. "Penalaran Umum, Fase 1".
String judulPertemuan(Pertemuan p, String Function(String mapelId) namaMapel) => '${namaMapel(p.mapel)}, Fase ${p.fase}';
