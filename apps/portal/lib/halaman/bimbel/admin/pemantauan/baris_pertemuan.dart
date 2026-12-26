import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_kelas.dart';
import '../../../../data/bimbel/model_presensi.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../tema.dart';
import '../../../../widget/bimbel/bersama/baris_jadwal.dart' show TandaJadwalDigeser;
import '../../../../widget/bimbel/bersama/komponen_umum.dart' show LabelStatusPertemuan, statusTampil;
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
    required this.kurang,
    required this.muatan,
    required this.sibuk,
    required this.padaBuka,
    required this.padaMuatUlang,
    required this.padaReset,
    required this.padaBukaQr,
    required this.padaLihat,
    required this.padaKelolaMateri,
  });

  final ProgramBimbel program;
  final Pertemuan pertemuan;
  final DateTime sekarang;

  /// Yang belum ada di pertemuan ini ([kurangPertemuan]).
  final List<String> kurang;
  final MuatanHitungan? muatan;

  /// Ada aksi lain yang sedang berjalan: semua tombol aksi dinonaktifkan.
  final bool sibuk;
  final VoidCallback padaBuka;
  final VoidCallback padaMuatUlang;
  final VoidCallback padaReset;
  final VoidCallback padaBukaQr;

  /// Buka halaman pertemuannya.
  final VoidCallback padaLihat;
  final VoidCallback padaKelolaMateri;

  String _ringkas() => switch (muatan) {
    null => 'Hitungan belum dimuat',
    MuatanMemuat() => 'Memuat hitungan',
    MuatanGagal() => 'Hitungan gagal dimuat',
    MuatanSiap(:final hitungan) =>
      'Hadir ${teksJumlah(hitungan.hadir, terpotong: hitungan.terpotong)} · Lintas kelas ${hitungan.lintas} · Manual ${hitungan.manual}',
  };

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: Jarak.s2),
      child: ExpansionTile(
        key: ValueKey('baris-${pertemuan.id}'),
        shape: const Border(),
        collapsedShape: const Border(),
        onExpansionChanged: (buka) {
          if (buka) padaBuka();
        },
        title: Text(namaBaris(program, pertemuan), style: tema.titleSmall),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(teksJadwal(pertemuan), style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
            const SizedBox(height: Jarak.s1),
            Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                LabelStatusPertemuan(statusTampil(pertemuan, sekarang)),
                if (mulaiHariIni(pertemuan, sekarang)) const Label('Hari ini', nada: Nada.info),
                Text(_ringkas(), style: tema.bodySmall),
              ],
            ),
            if (kurang.isNotEmpty) ...[
              const SizedBox(height: Jarak.s1),
              Text('${kurang.join('. ')}.', style: tema.bodySmall?.copyWith(color: Nada.peringatan.teks)),
            ],
          ],
        ),
        childrenPadding: const EdgeInsets.fromLTRB(Jarak.s4, 0, Jarak.s4, Jarak.s4),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (pertemuan.geserTerakhir != null) ...[TandaJadwalDigeser(pertemuan: pertemuan), const SizedBox(height: Jarak.s3)],
          _Rincian(muatan: muatan, padaCobaLagi: padaMuatUlang),
          const SizedBox(height: Jarak.s3),
          Wrap(
            spacing: Jarak.s2,
            runSpacing: Jarak.s2,
            children: [
              // Di sana absen dibuka dan kehadiran dibetulkan, jadi tombolnya tidak menunggu absennya terbuka.
              if (pertemuan.terjadwal)
                if (pertemuan.absenTerbuka(sekarang))
                  FilledButton.tonalIcon(onPressed: padaBukaQr, icon: const Icon(Icons.qr_code_2), label: const Text('Buka layar QR'))
                else
                  OutlinedButton.icon(onPressed: padaBukaQr, icon: const Icon(Icons.qr_code_2), label: const Text('Buka layar QR')),
              TextButton.icon(onPressed: padaLihat, icon: const Icon(Icons.open_in_new), label: const Text('Lihat pertemuan')),
              TextButton.icon(onPressed: padaKelolaMateri, icon: const Icon(Icons.folder_open_outlined), label: const Text('Kelola materi')),
              if (muatan is MuatanSiap)
                TextButton.icon(onPressed: sibuk ? null : padaMuatUlang, icon: const Icon(Icons.refresh), label: const Text('Muat ulang hitungan')),
              OutlinedButton.icon(
                onPressed: sibuk ? null : padaReset,
                icon: const Icon(Icons.lock_reset),
                label: const Text('Reset kunci percobaan'),
              ),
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
        SizedBox(width: Jarak.s3),
        Flexible(child: Text('Memuat hitungan kehadiran...')),
      ],
    ),
    MuatanGagal(:final pesan) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(pesan, style: TextStyle(color: Nada.bahaya.ikon)),
        const SizedBox(height: Jarak.s2),
        OutlinedButton(onPressed: padaCobaLagi, child: const Text('Coba lagi')),
      ],
    ),
    MuatanSiap(:final hitungan) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: Jarak.s3,
          runSpacing: Jarak.s3,
          children: [
            KotakAngka(label: 'Hadir', nilai: teksJumlah(hitungan.hadir, terpotong: hitungan.terpotong)),
            KotakAngka(label: 'Lintas kelas', nilai: '${hitungan.lintas}'),
            KotakAngka(label: 'Dicatat manual', nilai: '${hitungan.manual}'),
          ],
        ),
        if (hitungan.terpotong) ...[
          const SizedBox(height: Jarak.s2),
          const Text('Hanya 300 absen pertama yang dibaca, jadi jumlah sebenarnya bisa lebih banyak.'),
        ],
      ],
    ),
  };
}
