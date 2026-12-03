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

/// Penanda kecil dengan ikon dan teks, berwarna menurut [nada].
class _Penanda extends StatelessWidget {
  const _Penanda({required this.ikon, required this.teks, required this.nada});

  final IconData ikon;
  final String teks;
  final Nada nada;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: Jarak.s1),
    decoration: BoxDecoration(color: nada.latar, borderRadius: BorderRadius.circular(999), border: Border.all(color: nada.garis)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(child: Icon(ikon, size: 16, color: nada.ikon)),
        const SizedBox(width: Jarak.s1),
        Flexible(
          child: Text(
            teks,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(color: nada.teks, fontWeight: FontWeight.w600),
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
    final tema = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      child: Material(
        color: milik ? Warna.tinta50 : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: Sudut.rSedang,
          side: BorderSide(color: milik ? Warna.tinta600 : Warna.tinta100, width: milik ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: Sudut.rSedang,
          onTap: padaBuka,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s3, Jarak.s3, Jarak.s1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: Jarak.s2,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Kelas ${pertemuan.kelas}', style: tema.titleSmall),
                    if (milik) _Penanda(ikon: Icons.star_outline, teks: tampil.peserta ? 'Kelasmu' : 'Kelas yang kamu ampu', nada: Nada.info),
                    if (lintas) const _Penanda(ikon: Icons.swap_horiz, teks: labelLintasKelas, nada: Nada.peringatan),
                    LabelStatusPertemuan(status),
                  ],
                ),
                const SizedBox(height: Jarak.s2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ExcludeSemantics(child: Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.schedule, size: 18, color: Warna.tinta700))),
                    const SizedBox(width: Jarak.s2),
                    Expanded(child: Text(teksWaktuPertemuan(pertemuan))),
                  ],
                ),
                if (judul.isNotEmpty) ...[const SizedBox(height: 2), Text(judul, style: tema.bodySmall)],
                const SizedBox(height: Jarak.s2),
                Wrap(
                  spacing: Jarak.s2,
                  runSpacing: Jarak.s1,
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
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? Jarak.s3 : Jarak.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Jarak.s1),
            child: Semantics(header: true, child: Text(judul, style: Theme.of(context).textTheme.titleMedium)),
          ),
          for (final b in baris) ...[const SizedBox(height: Jarak.s2), b],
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
