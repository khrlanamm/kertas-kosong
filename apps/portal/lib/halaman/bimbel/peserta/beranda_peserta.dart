import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/providers_bimbel.dart' show KonteksSaya;
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../widget/kepala_halaman.dart';
import '../../../widget/umum.dart';
import '../daftar/bagian_seminar.dart';
import '../../kabar/kartu_kabar_terbaru.dart';
import '../konsultasi/kartu_konsultasi.dart';
import 'kartu_info.dart';
import 'kartu_pertemuan.dart';
import 'kartu_poin.dart';

/// Lebar area konten mulai dari mana beranda dibagi dua kolom.
const double lebarDuaKolomPeserta = 900;

/// Beranda peserta (diterima, sudah berkelas): pertemuan berikutnya, kelas lain, kabar terbaru (bila ada), poin dan
/// peringkat, lencana, jadwal terdekat, tim pengajar, rekaman, Konsultasi Jurusan (bila dibuka), riwayat poin, cara absen, dan
/// panduan program. Tiap bagian memuat datanya sendiri dan menangani memuat, kosong, dan galat tanpa memblokir bagian lain
/// (kabar terbaru tidak tampil selama memuat, saat gagal, atau tanpa kabar). Tanpa Scaffold: bilah atas dan menu dari
/// `AnggotaShell`.
class BerandaPeserta extends ConsumerWidget {
  const BerandaPeserta({super.key, required this.konteks});

  final KonteksSaya konteks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final program = konteks.program;
    if (program == null) {
      return ListView(
        children: [
          Lebar(
            maks: 640,
            child: Kosong(
              ikon: Icons.help_outline,
              judul: 'Program belum bisa dibuka',
              pesan: 'Program ini sedang disiapkan atau sudah dihapus panitia. Coba lagi nanti.',
              aksi: FilledButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat program lain')),
            ),
          ),
        ],
      );
    }

    final nama = konteks.keanggotaan.nama.trim().split(RegExp(r'\s+')).first;
    final sapaan = nama.isEmpty ? 'Halo!' : 'Halo, $nama!';

    final pertemuan = KartuPertemuanBerikutnya(konteks: konteks, program: program);
    final kelasLain = KartuKelasLain(konteks: konteks, program: program);
    const seminar = BagianSeminar(jarakBawah: Jarak.s4);
    const kabar = KartuKabarTerbaru(jarakBawah: Jarak.s4);
    final poin = KartuPoin(konteks: konteks);
    final lencana = KartuLencana(konteks: konteks);
    final jadwal = KartuJadwalTerdekat(konteks: konteks, program: program);
    final tim = KartuTim(konteks: konteks, program: program);
    final rekaman = KartuRekaman(konteks: konteks, program: program);
    final konsultasi = program.konsultasiTerbuka ? const KartuKonsultasi(jarakBawah: Jarak.s4) : null;
    final riwayat = KartuRiwayat(konteks: konteks, program: program);
    const caraAbsen = PanelCaraAbsen();
    final panduan = PanelPanduan(program: program);

    // Pertemuan berikutnya adalah kartu utama: selebar halaman di atas kolom. Di layar lebar sisanya dibagi dua kolom
    // (kegiatan kelas di kiri, kabar, poin, dan panduan di kanan); di layar sempit satu kolom.
    return LayoutBuilder(
      builder: (context, batas) {
        final dua = batas.maxWidth >= lebarDuaKolomPeserta;
        return ListView(
          children: [
            Lebar(
              maks: 1100,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  KepalaHalaman(judul: sapaan, keterangan: 'Kelas ${konteks.kelas ?? '-'} · ${program.judul}'),
                  pertemuan,
                  if (dua)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Column(children: [kelasLain, jadwal, tim, rekaman, ?konsultasi])),
                        const SizedBox(width: Jarak.s4),
                        Expanded(child: Column(children: [seminar, kabar, poin, lencana, riwayat, caraAbsen, panduan])),
                      ],
                    )
                  else
                    Column(children: [kelasLain, seminar, kabar, poin, lencana, jadwal, tim, rekaman, ?konsultasi, riwayat, caraAbsen, panduan]),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
