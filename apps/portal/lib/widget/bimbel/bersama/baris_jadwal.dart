import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart';
import '../../umum.dart';
import 'komponen_umum.dart';
import 'provider_bersama.dart';

/// Label kelas lain untuk peserta selama program berjalan: boleh ikut, poin tetap dihitung.
const String labelLintasKelas = 'Lintas kelas, boleh ikut';

/// Penanda kecil dengan ikon dan teks, berwarna menurut [nada].
class _Penanda extends StatelessWidget {
  const _Penanda({required this.ikon, required this.teks, required this.nada});

  final IconData ikon;
  final String teks;
  final Nada nada;

  @override
  Widget build(BuildContext context) => Label(teks, nada: nada, ikon: ikon);
}

/// Tanda "Jadwal digeser" dengan jadwal semula dan alasannya (kontrak 4.6, A-122). Hanya tampil selama geser terakhir masih
/// berlaku ([Pertemuan.geserTerakhir]); selain itu kosong. Alasan memang terbaca semua akun sah.
class TandaJadwalDigeser extends StatelessWidget {
  const TandaJadwalDigeser({super.key, required this.pertemuan, this.jarakAtas = 0});

  final Pertemuan pertemuan;

  /// Jarak di atas tanda bila tampil (tanpa ruang kosong bila tidak tampil).
  final double jarakAtas;

  /// "Senin, 1 Maret 2027, 08.00 sampai 10.00 WIB".
  static String teksSemula(GeserJadwal g) => formatRentang(g.mulaiLama!, g.selesaiLama!);

  @override
  Widget build(BuildContext context) {
    final g = pertemuan.geserTerakhir;
    if (g == null) return const SizedBox.shrink();
    final tema = Theme.of(context).textTheme;
    final alasan = g.alasan.trim();
    return Padding(
      padding: EdgeInsets.only(top: jarakAtas),
      child: Semantics(
        container: true,
        child: Column(
          key: ValueKey('jadwal-digeser-${pertemuan.id}'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Label('Jadwal digeser', nada: Nada.peringatan, ikon: Icons.update),
            const SizedBox(height: Jarak.s1),
            Text('Semula ${teksSemula(g)}.', style: tema.bodySmall),
            if (alasan.isNotEmpty) Text('Alasan: $alasan', style: tema.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// Satu pertemuan di layar jadwal: kelas, waktu, status, tombol Meet, dan tautan ke detail. Kelas sendiri disorot dengan
/// bingkai tebal dan penanda "Kelasmu" (bukan warna saja); kelas lain bagi peserta berlabel [labelLintasKelas]. Mengetuk barisnya
/// juga membuka detail, tetapi baris itu tidak berperan tombol karena memuat tombol Meet.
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
    this.ringkas = false,
  });

  final ProgramBimbel program;
  final Pertemuan pertemuan;
  final TampilProgram tampil;

  /// Tautan Meet pertemuan ini; hanya dipakai bila [TampilProgram.bolehMeetPada] waktu [sekarang].
  final Meet? meet;
  final DateTime sekarang;
  final VoidCallback padaBuka;

  /// Id slot (`kelas_mapel`) yang diampu staf ini.
  final Set<String> idSlotSaya;

  /// Semua baris di layar dari satu kelas: kelasnya tidak ditulis ulang, tanda "Kelasmu" tidak perlu, dan "Lihat detail" menjadi
  /// panah di ujung baris. Tanda staf tetap ada karena membedakan mapel yang diampu.
  final bool ringkas;

  /// Pertemuan ini milik kelas peserta atau slot staf.
  static bool milikSaya(TampilProgram tampil, Pertemuan p, Set<String> idSlotSaya) {
    if (tampil.peserta) return tampil.kelas != null && tampil.kelas == p.kelas;
    if (tampil.staf) return idSlotSaya.contains(Slot.buatId(p.kelas, p.mapel));
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final programAktif = tampil.program.aktif(sekarang);
    final milik = milikSaya(tampil, pertemuan, idSlotSaya);
    final sorot = milik && !(ringkas && tampil.peserta);
    final lintas = programAktif && tampil.peserta && tampil.kelas != null && !milik;
    final status = statusTampil(pertemuan, sekarang, programAktif: programAktif);
    final judul = pertemuan.judul.trim();
    final tema = Theme.of(context).textTheme;
    // Tombol Meet berbingkai perlu jarak bawah penuh; "Lihat detail" saja sudah punya ruang di sasaran sentuhnya.
    final adaMeet = tampil.bolehMeetPada(sekarang) && !const {AksesMeet.tidakDijadwalkan, AksesMeet.selesai}.contains(aksesMeet(pertemuan, meet, sekarang));
    final tombolMeet = TombolMeet(pertemuan: pertemuan, meet: meet, sekarang: sekarang);
    final isi = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: Jarak.s2,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (!ringkas) Text('Kelas ${pertemuan.kelas}', style: tema.titleSmall),
            if (sorot) _Penanda(ikon: Icons.star_outline, teks: tampil.peserta ? 'Kelasmu' : 'Kelas yang kamu ampu', nada: Nada.info),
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
        TandaJadwalDigeser(pertemuan: pertemuan, jarakAtas: Jarak.s2),
        if (judul.isNotEmpty) ...[const SizedBox(height: 2), Text(judul, style: tema.bodySmall)],
        if (ringkas) ...[
          if (adaMeet) ...[const SizedBox(height: Jarak.s2), tombolMeet],
        ] else ...[
          const SizedBox(height: Jarak.s2),
          Wrap(
            spacing: Jarak.s2,
            runSpacing: Jarak.s1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (adaMeet) tombolMeet,
              TextButton.icon(
                style: TextButton.styleFrom(minimumSize: const Size(sasaranSentuh, sasaranSentuh)),
                onPressed: padaBuka,
                icon: const Icon(Icons.chevron_right),
                label: Text('Lihat detail', semanticsLabel: 'Lihat detail ${namaPertemuanLengkap(program, pertemuan)}'),
              ),
            ],
          ),
        ],
      ],
    );
    return Semantics(
      container: true,
      child: Material(
        color: sorot ? Warna.tinta50 : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: Sudut.rSedang,
          side: BorderSide(color: sorot ? Warna.tinta600 : Warna.tinta100, width: sorot ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: Sudut.rSedang,
          // Bagi pembaca layar dan papan ketik cukup tombol di dalamnya.
          excludeFromSemantics: true,
          canRequestFocus: false,
          onTap: padaBuka,
          child: ringkas
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s3, Jarak.s1, Jarak.s3),
                  child: Row(
                    children: [
                      Expanded(child: isi),
                      IconButton(
                        constraints: const BoxConstraints(minWidth: sasaranSentuh, minHeight: sasaranSentuh),
                        onPressed: padaBuka,
                        tooltip: 'Lihat detail ${judulPertemuan(program, pertemuan)}',
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                )
              : Padding(padding: EdgeInsets.fromLTRB(Jarak.s3, Jarak.s3, Jarak.s3, adaMeet ? Jarak.s3 : Jarak.s1), child: isi),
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
