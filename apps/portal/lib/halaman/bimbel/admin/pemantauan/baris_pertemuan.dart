import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_kelas.dart';
import '../../../../data/bimbel/model_presensi.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../tema.dart';
import '../../../../widget/umum.dart';
import 'hitungan.dart';
import 'ringkasan.dart';

/// Keadaan hitungan kehadiran satu pertemuan. Belum dibaca = tidak ada di peta keadaan.
sealed class MuatanHitungan {
  const MuatanHitungan();
}

class MuatanMemuat extends MuatanHitungan {
  const MuatanMemuat();
}

class MuatanSiap extends MuatanHitungan {
  MuatanSiap(this.absen) : hitungan = hitungKehadiran(absen);

  final List<Absen> absen;
  final Hitungan hitungan;
}

class MuatanGagal extends MuatanHitungan {
  const MuatanGagal(this.pesan);

  final String pesan;
}

/// Satu pertemuan di tabel kehadiran: ringkasan di baris, rincian dan aksi saat dibuka.
class BarisPertemuan extends StatelessWidget {
  const BarisPertemuan({
    super.key,
    required this.program,
    required this.pertemuan,
    required this.sekarang,
    required this.muatan,
    required this.sibuk,
    required this.padaBuka,
    required this.padaMuatUlang,
    required this.padaReset,
    required this.padaBukaQr,
  });

  final ProgramBimbel program;
  final Pertemuan pertemuan;
  final DateTime sekarang;
  final MuatanHitungan? muatan;

  /// Ada aksi lain yang sedang berjalan: semua tombol aksi dinonaktifkan.
  final bool sibuk;
  final VoidCallback padaBuka;
  final VoidCallback padaMuatUlang;
  final VoidCallback padaReset;
  final VoidCallback padaBukaQr;

  String _ringkas() => switch (muatan) {
    null => 'Hitungan belum dimuat',
    MuatanMemuat() => 'Memuat hitungan',
    MuatanGagal() => 'Hitungan gagal dimuat',
    MuatanSiap(:final hitungan) =>
      'Hadir ${teksJumlah(hitungan.hadir, terpotong: hitungan.terpotong)} · Lintas kelas ${hitungan.lintas} · Manual ${hitungan.manual}',
  };

  @override
  Widget build(BuildContext context) {
    final status = pertemuan.status(sekarang);
    final terbuka = status == StatusPertemuan.absenTerbuka;
    final tema = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        key: ValueKey('baris-${pertemuan.id}'),
        shape: const Border(),
        collapsedShape: const Border(),
        onExpansionChanged: (buka) {
          if (buka) padaBuka();
        },
        title: Text(namaBaris(program, pertemuan), style: tema.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(teksJadwal(pertemuan)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Label(status.label, warna: terbuka ? Warna.benar : Warna.tintaTua),
                if (terbuka) const Icon(Icons.qr_code_2, size: 18, semanticLabel: 'Absen sedang terbuka'),
                Text(_ringkas()),
              ],
            ),
          ],
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Rincian(muatan: muatan, padaCobaLagi: padaMuatUlang),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (terbuka)
                FilledButton.tonalIcon(onPressed: padaBukaQr, icon: const Icon(Icons.qr_code_2), label: const Text('Buka layar QR')),
              OutlinedButton.icon(
                onPressed: sibuk ? null : padaReset,
                icon: const Icon(Icons.lock_reset),
                label: const Text('Reset kunci percobaan'),
              ),
              if (muatan is MuatanSiap)
                TextButton.icon(onPressed: sibuk ? null : padaMuatUlang, icon: const Icon(Icons.refresh), label: const Text('Muat ulang hitungan')),
            ],
          ),
        ],
      ),
    );
  }
}

class _Rincian extends StatelessWidget {
  const _Rincian({required this.muatan, required this.padaCobaLagi});

  final MuatanHitungan? muatan;
  final VoidCallback padaCobaLagi;

  @override
  Widget build(BuildContext context) => switch (muatan) {
    null || MuatanMemuat() => const Row(
      children: [
        SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
        SizedBox(width: 12),
        Flexible(child: Text('Memuat hitungan kehadiran...')),
      ],
    ),
    MuatanGagal(:final pesan) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(pesan, style: const TextStyle(color: Warna.salah)),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: padaCobaLagi, child: const Text('Coba lagi')),
      ],
    ),
    MuatanSiap(:final hitungan) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            KotakAngka(label: 'Hadir', nilai: teksJumlah(hitungan.hadir, terpotong: hitungan.terpotong)),
            KotakAngka(label: 'Lintas kelas', nilai: '${hitungan.lintas}'),
            KotakAngka(label: 'Dicatat manual', nilai: '${hitungan.manual}'),
          ],
        ),
        if (hitungan.terpotong) ...[
          const SizedBox(height: 8),
          const Text('Hanya 300 absen pertama yang dibaca, jadi jumlah sebenarnya bisa lebih banyak.'),
        ],
      ],
    ),
  };
}
