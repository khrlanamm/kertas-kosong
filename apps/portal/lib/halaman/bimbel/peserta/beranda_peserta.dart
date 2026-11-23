import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/providers_bimbel.dart' show KonteksSaya;
import '../../../rute_bimbel/rute_path.dart';
import '../../../widget/umum.dart';
import 'kartu_info.dart';
import 'kartu_pertemuan.dart';
import 'kartu_poin.dart';

/// Lebar area konten mulai dari mana beranda dibagi dua kolom.
const double lebarDuaKolomPeserta = 900;

/// Beranda peserta (diterima, sudah berkelas): pertemuan berikutnya, kelas lain, poin dan peringkat, lencana, jadwal
/// terdekat, tim pengajar, rekaman, riwayat poin, cara absen, dan panduan program. Tiap bagian memuat datanya sendiri dan
/// menangani memuat, kosong, dan galat tanpa memblokir bagian lain. Tanpa Scaffold: bilah atas dan menu dari `AnggotaShell`.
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
    final poin = KartuPoin(konteks: konteks);
    final lencana = KartuLencana(konteks: konteks);
    final jadwal = KartuJadwalTerdekat(konteks: konteks, program: program);
    final tim = KartuTim(konteks: konteks, program: program);
    final rekaman = KartuRekaman(konteks: konteks, program: program);
    final riwayat = KartuRiwayat(konteks: konteks, program: program);
    const caraAbsen = PanelCaraAbsen();
    final panduan = PanelPanduan(program: program);

    return LayoutBuilder(
      builder: (context, batas) {
        final dua = batas.maxWidth >= lebarDuaKolomPeserta;
        final tema = Theme.of(context).textTheme;
        final kepala = Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(header: true, child: Text(sapaan, style: tema.headlineSmall?.copyWith(fontWeight: FontWeight.w800))),
              Text('Kelas ${konteks.kelas ?? '-'} · ${program.judul}', style: tema.bodyMedium),
            ],
          ),
        );
        return ListView(
          children: [
            Lebar(
              maks: 1100,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  kepala,
                  if (dua)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Column(children: [pertemuan, kelasLain, jadwal, tim, rekaman])),
                        const SizedBox(width: 16),
                        Expanded(child: Column(children: [poin, lencana, riwayat, caraAbsen, panduan])),
                      ],
                    )
                  else
                    Column(children: [pertemuan, kelasLain, poin, lencana, jadwal, tim, rekaman, riwayat, caraAbsen, panduan]),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
