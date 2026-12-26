import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart' show PeranProgram;
import '../../../data/bimbel/providers_bimbel.dart' show KonteksSaya, pertemuanProgramProvider;
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/tautan_wa.dart' show namaDepan;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/kepala_halaman.dart';
import '../../../widget/umum.dart';
import '../daftar/bagian_seminar.dart';
import '../../kabar/kartu_kabar_terbaru.dart';
import '../konsultasi/kartu_konsultasi.dart';
import 'kartu_info.dart';
import 'kartu_kejar.dart';
import 'kartu_pertemuan.dart';
import 'kartu_poin.dart';
import 'logika_peserta.dart' show panduanDiAtas;

/// Lebar area konten mulai dari mana beranda dibagi dua kolom.
const double lebarDuaKolomPeserta = 900;

/// Beranda peserta (diterima, sudah berkelas): spanduk absen seminar (bila dibuka), pertemuan sekarang atau berikutnya, Konsultasi
/// Jurusan (bila dibuka), panduan program (sampai kelas pertamanya selesai), kelas yang bisa dikejar (bila ada), kelas lain (satu baris
/// terlipat), kabar terbaru (bila ada), satu kartu poin (poin, peringkat, lencana, dan poin terbaru), jadwal terdekat, tim pengajar,
/// rekaman, cara absen, dan panduan program (sesudah kelas pertama). Tiap bagian memuat datanya sendiri dan menangani memuat, kosong, dan
/// galat tanpa memblokir bagian lain (kabar terbaru dan kelas yang bisa dikejar tidak tampil selama memuat, saat gagal, atau tanpa isi).
/// Tanpa Scaffold: bilah atas dan menu dari `AnggotaShell`.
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

    final nama = namaDepan(konteks.keanggotaan.nama);
    final sapaan = nama.isEmpty ? 'Halo!' : 'Halo, $nama!';

    final pertemuan = KartuPertemuanBerikutnya(konteks: konteks, program: program);
    final kejar = KartuKejar(konteks: konteks, program: program);
    final kelasLain = KartuKelasLain(konteks: konteks, program: program);
    // Spanduk absen seminar paling atas (mendesak); kartu Seminar tetap di kolom kanan.
    const spandukSeminar = BagianSeminar.spanduk(jarakBawah: Jarak.s4);
    const seminar = BagianSeminar(jarakBawah: Jarak.s4, spanduk: false);
    const kabar = KartuKabarTerbaru(jarakBawah: Jarak.s4);
    final poin = KartuPoin(konteks: konteks, program: program);
    final jadwal = KartuJadwalTerdekat(konteks: konteks, program: program);
    final tim = KartuTim(konteks: konteks, program: program);
    final rekaman = KartuRekaman(konteks: konteks, program: program);
    final konsultasi = program.konsultasiTerbuka ? const KartuKonsultasi(jarakBawah: Jarak.s4) : null;
    const caraAbsen = PanelCaraAbsen();
    final diAtas =
        program.panduan(PeranProgram.peserta).trim().isNotEmpty &&
        panduanDiAtas(ref.watch(pertemuanProgramProvider(konteks.programId)).value, konteks.kelas, ref.watch(sekarangMenitProvider));
    final panduan = PanelPanduan(program: program, diAtas: diAtas);

    // Pertemuan sekarang atau berikutnya adalah kartu utama: selebar halaman di atas kolom, didahului spanduk absen seminar bila ada.
    // Konsultasi Jurusan langsung di bawahnya supaya mudah ditemukan, lalu panduan selama kelas pertama belum selesai. Di layar lebar
    // sisanya dibagi dua kolom (kegiatan kelas di kiri, kabar, poin, dan panduan di kanan); di layar sempit satu kolom.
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
                  spandukSeminar,
                  pertemuan,
                  ?konsultasi,
                  if (diAtas) panduan,
                  if (dua)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Column(children: [kejar, kelasLain, jadwal, tim, rekaman])),
                        const SizedBox(width: Jarak.s4),
                        Expanded(child: Column(children: [seminar, kabar, poin, caraAbsen, if (!diAtas) panduan])),
                      ],
                    )
                  else
                    Column(children: [kejar, kelasLain, seminar, kabar, poin, jadwal, tim, rekaman, caraAbsen, if (!diAtas) panduan]),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
