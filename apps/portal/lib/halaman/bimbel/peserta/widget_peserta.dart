import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_presensi.dart' show Absen;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/jendela_meet.dart';
import '../../../util/bimbel/tautan.dart';
import '../../../util/waktu.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart' show GalatSebaris, namaRapat;
import '../../../widget/umum.dart';
import 'logika_peserta.dart';
import 'provider_peserta.dart';

// Potongan tampilan yang dipakai beberapa bagian beranda peserta.

/// Tombol teks dengan sasaran sentuh minimal 48 dp.
final ButtonStyle gayaTombolTeks = TextButton.styleFrom(minimumSize: const Size(48, 48));

/// Keadaan memuat, galat, atau data satu bagian, tanpa memblokir bagian lain. Memuat dan galat dibuat ringkas (satu baris)
/// supaya kartu yang belum siap tidak lebih menonjol daripada kartu yang sudah berisi.
Widget tampilAsync<T>(AsyncValue<T> nilai, {required Widget Function(T data) data, required VoidCallback ulangi, String pesanMemuat = 'Memuat'}) => nilai.when(
  skipLoadingOnReload: true,
  loading: () => _MemuatSebaris(pesanMemuat),
  error: (e, _) => GalatSebaris(GalatBimbel.dari(e).pesan, ulangi: ulangi),
  data: data,
);

/// Lingkaran kecil berputar dan kalimat dalam satu baris.
class _MemuatSebaris extends StatelessWidget {
  const _MemuatSebaris(this.pesan);

  final String pesan;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Jarak.s2),
    child: Row(
      children: [
        const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
        const SizedBox(width: Jarak.s3),
        Flexible(child: Text(pesan, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup))),
      ],
    ),
  );
}

/// Teks kosong ringkas di dalam kartu (ikon dan kalimat).
class TeksKosong extends StatelessWidget {
  const TeksKosong(this.ikon, this.teks, {super.key});

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ExcludeSemantics(child: Icon(ikon, size: 20, color: Warna.teksRedup)),
      const SizedBox(width: Jarak.s2),
      Expanded(child: Text(teks, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup))),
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

/// Tombol "Buka Google Meet" (atau "Buka Zoom", menurut tautannya) satu pertemuan. Aktif hanya di dalam jendela Meet (`jendelaMeet`: dari 15 menit sebelum mulai
/// sampai selesai) dan bila tautannya ada dan sah; selain itu dinonaktifkan dengan keterangan alasannya. Tautan yang gagal
/// dimuat dibedakan dari tautan yang belum dipasang: ada tombol "Coba lagi" yang membaca ulang daftar Meet program.
class TombolMeet extends ConsumerWidget {
  const TombolMeet({super.key, required this.programId, required this.pertemuan, required this.sekarang, this.label});

  final String programId;
  final Pertemuan pertemuan;
  final DateTime sekarang;

  /// Pengganti teks tombolnya.
  final String? label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    String? tautan;
    String? keterangan;
    var gagalMemuat = false;
    final jendela = jendelaMeet(pertemuan, sekarang);
    if (jendela != JendelaMeet.terbuka) {
      keterangan = jendela == JendelaMeet.belumDibuka ? 'Tombol aktif ${jendelaMeetSebelum.inMinutes} menit sebelum kelas dimulai.' : 'Kelas ini sudah selesai.';
    } else {
      final meet = ref.watch(meetProgramProvider(programId));
      if (meet.hasError) {
        gagalMemuat = true;
      } else if (meet.hasValue) {
        final m = meetUntuk(meet.requireValue, pertemuan.id);
        if (m == null || !m.ada) {
          keterangan = 'Tautan belum dipasang fasilitator';
        } else if (!tautanMeetValid(m.tautan)) {
          keterangan = 'Tautan Meet tidak valid. Hubungi fasilitator.';
        } else {
          tautan = m.tautan;
        }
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
          label: Text(label ?? 'Buka ${namaRapat(url)}'),
        ),
        if (keterangan != null) Padding(padding: const EdgeInsets.only(top: Jarak.s1), child: Text(keterangan, style: Theme.of(context).textTheme.bodySmall)),
        if (gagalMemuat) GalatSebaris('Tautan Meet belum bisa dimuat.', ulangi: () => ref.invalidate(meetProgramProvider(programId))),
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

/// Yang tampil di tempat tombol Absen satu pertemuan, di beranda dan halaman pertemuan: keterangan bila peserta sudah absen ([absen],
/// miliknya di pertemuan itu) atau poinnya sudah didapat dari abstrak ([abstrakDiterima], server menolak absennya), [TombolAbsen] bila
/// absennya terbuka, atau null bila tidak ada apa-apa. Dengan [programAktif] false tombolnya tidak ada, karena server menolak absen di
/// program yang sudah berakhir.
Widget? aksiAbsen({
  required String programId,
  required Pertemuan pertemuan,
  required DateTime sekarang,
  required Absen? absen,
  required bool abstrakDiterima,
  bool programAktif = true,
}) {
  if (absen != null) {
    final waktu = absen.waktu;
    return _KeteranganAbsen(waktu == null ? 'Kamu sudah absen' : 'Kamu sudah absen, ${formatTanggalSingkat(waktu)}');
  }
  if (!programAktif || !pertemuan.absenTerbuka(sekarang)) return null;
  if (abstrakDiterima) return const _KeteranganAbsen('Poin sudah didapat dari abstrak');
  return TombolAbsen(programId: programId, pertemuanId: pertemuan.id);
}

/// Pil keterangan setinggi tombol, supaya sebaris dengan tombol Meet di sebelahnya.
class _KeteranganAbsen extends StatelessWidget {
  const _KeteranganAbsen(this.teks);

  final String teks;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Center(
      widthFactor: 1,
      heightFactor: 1,
      child: Label(teks, nada: Nada.sukses, ikon: Icons.check_circle_outline),
    ),
  );
}

/// Jadwal satu pertemuan: tanggal, jam mulai, dan jam selesai.
String teksJadwal(Pertemuan p) {
  final a = p.mulai;
  if (a == null) return 'Belum dijadwalkan';
  final b = p.selesai;
  return b == null ? formatTanggalJam(a) : formatRentang(a, b);
}

/// Nama mapel dan nomor fase, mis. "Penalaran Umum, Fase 1".
String judulPertemuan(Pertemuan p, String Function(String mapelId) namaMapel) => '${namaMapel(p.mapel)}, Fase ${p.fase}';
