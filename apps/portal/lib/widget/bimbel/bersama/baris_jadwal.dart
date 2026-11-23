import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../tema.dart';
import '../../umum.dart';
import 'komponen_umum.dart';
import 'provider_bersama.dart';

/// Label kelas lain untuk peserta: boleh ikut, poin tetap dihitung.
const String labelLintasKelas = 'Lintas kelas — boleh ikut';

/// Penanda kecil dengan ikon dan teks.
class _Penanda extends StatelessWidget {
  const _Penanda({required this.ikon, required this.teks, required this.warna});

  final IconData ikon;
  final String teks;
  final Color warna;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: warna.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(child: Icon(ikon, size: 16, color: warna)),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            teks,
            style: TextStyle(color: warna, fontWeight: FontWeight.w600, fontSize: 12),
          ),
        ),
      ],
    ),
  );
}

/// Satu pertemuan di layar jadwal: kelas, waktu, status, tombol Meet, dan tautan ke detail. Kelas sendiri disorot dengan
/// bingkai tebal dan penanda "Kelasmu" (bukan warna saja); kelas lain bagi peserta berlabel [labelLintasKelas].
class BarisJadwal extends StatelessWidget {
  const BarisJadwal({
    super.key,
    required this.program,
    required this.pertemuan,
    required this.tampil,
    required this.meet,
    required this.sekarang,
    required this.padaBuka,
    this.idSlotSaya = const {},
  });

  final ProgramBimbel program;
  final Pertemuan pertemuan;
  final TampilProgram tampil;

  /// Tautan Meet pertemuan ini; hanya dipakai bila [TampilProgram.bolehMeet].
  final Meet? meet;
  final DateTime sekarang;
  final VoidCallback padaBuka;

  /// Id slot (`kelas_mapel`) yang diampu staf ini.
  final Set<String> idSlotSaya;

  /// Pertemuan ini milik kelas peserta atau slot staf.
  static bool milikSaya(TampilProgram tampil, Pertemuan p, Set<String> idSlotSaya) {
    if (tampil.peserta) return tampil.kelas != null && tampil.kelas == p.kelas;
    if (tampil.staf) return idSlotSaya.contains(Slot.buatId(p.kelas, p.mapel));
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final milik = milikSaya(tampil, pertemuan, idSlotSaya);
    final lintas = tampil.peserta && tampil.kelas != null && !milik;
    final status = statusTampil(pertemuan, sekarang);
    final judul = pertemuan.judul.trim();
    return Semantics(
      container: true,
      child: Material(
        color: milik ? Warna.tintaMuda : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: milik ? Warna.tinta : Warna.tintaMuda, width: milik ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: padaBuka,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Kelas ${pertemuan.kelas}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (milik) _Penanda(ikon: Icons.star_outline, teks: tampil.peserta ? 'Kelasmu' : 'Kelas yang kamu ampu', warna: Warna.tintaTua),
                    if (lintas) const _Penanda(ikon: Icons.swap_horiz, teks: labelLintasKelas, warna: Warna.raguTeks),
                    LabelStatusPertemuan(status),
                  ],
                ),
                const SizedBox(height: 6),
                Text(teksWaktuPertemuan(pertemuan)),
                if (judul.isNotEmpty) ...[const SizedBox(height: 2), Text(judul, style: const TextStyle(color: Colors.black87))],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (tampil.bolehMeet) TombolMeet(pertemuan: pertemuan, meet: meet, sekarang: sekarang),
                    TextButton.icon(
                      style: TextButton.styleFrom(minimumSize: const Size(sasaranSentuh, sasaranSentuh)),
                      onPressed: padaBuka,
                      icon: const Icon(Icons.chevron_right),
                      label: const Text('Lihat detail'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kartu satu mapel di dalam satu fase: judul mapel dan baris pertemuannya (satu per kelas).
class KartuMapelFase extends StatelessWidget {
  const KartuMapelFase({super.key, required this.judul, required this.baris});

  final String judul;
  final List<Widget> baris;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(judul, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          ),
          for (final b in baris) ...[const SizedBox(height: 8), b],
        ],
      ),
    ),
  );
}

/// Kosong dengan tombol menghapus filter.
class KosongFilter extends StatelessWidget {
  const KosongFilter({super.key, required this.padaHapus});

  final VoidCallback padaHapus;

  @override
  Widget build(BuildContext context) => Kosong(
    ikon: Icons.filter_alt_off_outlined,
    judul: 'Tidak ada yang cocok',
    pesan: 'Coba ubah atau hapus filter di atas.',
    aksi: OutlinedButton(onPressed: padaHapus, child: const Text('Hapus filter')),
  );
}
