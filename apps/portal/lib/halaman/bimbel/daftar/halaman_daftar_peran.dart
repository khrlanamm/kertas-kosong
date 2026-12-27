import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/providers.dart' show penggunaProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/kepala_halaman.dart';
import '../../../widget/tautan_instagram.dart';
import '../../../widget/umum.dart';
import 'form/baris_peran.dart';
import 'form/penyedia_daftar.dart';

/// Tujuan tombol "Daftar sebagai ..." di website (rute /daftar/:peran). Mencari program terbit yang pendaftaran perannya
/// dibuka: satu program langsung membuka formulirnya, beberapa program menampilkan pilihan, tidak ada menampilkan pesan ramah
/// (belum dibuka, atau sudah ditutup).
class HalamanDaftarPeran extends ConsumerWidget {
  const HalamanDaftarPeran({super.key, required this.peran});

  final String peran;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dikenal = PeranProgram.dariTepat(peran);
    if (dikenal == null) {
      return _Kerangka(
        judul: 'Daftar',
        isi: Kosong(
          ikon: Icons.help_outline,
          judul: 'Peran tidak dikenal',
          pesan: 'Peran yang kamu buka tidak ada. Pilih program dan peran dari daftar.',
          aksi: FilledButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat semua program')),
        ),
      );
    }

    final program = ref.watch(programTerbitBimbelProvider);
    // Jam menit: jendela pendaftaran tidak butuh detik, dan halaman tidak perlu dibangun ulang tiap detik.
    final sekarang = ref.watch(sekarangMenitProvider);
    final admin = ref.watch(penggunaProvider).value?.admin ?? false;
    return program.when(
      loading: () => const _Kerangka(judul: 'Daftar', isi: Memuat(pesan: 'Mencari pendaftaran yang dibuka')),
      error: (e, _) => _Kerangka(judul: 'Daftar', isi: PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(programTerbitBimbelProvider))),
      data: (semua) {
        final terbuka = programBimbelTerbuka(semua, sekarang, sertakanUji: admin);
        final dibuka = [for (final p in terbuka) if (p.aturan(dikenal).sedangDibuka(sekarang) && p.aturan(dikenal).jenjang.isNotEmpty) p];
        final namaPeran = dikenal.label.toLowerCase();

        if (dibuka.length == 1) {
          return _Alihkan(tujuan: Rute.formDaftar(dibuka.first.id, dikenal));
        }
        if (dibuka.length > 1) {
          return _Kerangka(
            judul: 'Daftar sebagai ${dikenal.label}',
            isi: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KepalaHalaman(judul: 'Pilih program', keterangan: 'Ada beberapa program yang membuka pendaftaran $namaPeran. Pilih salah satu.'),
                for (final p in dibuka)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Jarak.s3),
                    child: _KartuPilihan(program: p, peran: dikenal, sekarang: sekarang),
                  ),
              ],
            ),
          );
        }

        // Tidak ada yang dibuka: beri tahu kapan program berikutnya buka bila ada, atau bahwa pendaftarannya sudah lewat.
        final akan = [
          for (final p in terbuka)
            if (keadaanPeran(p, dikenal, sekarang) == KeadaanPeran.belumBuka) p.aturan(dikenal).buka!,
        ]..sort();
        final ditutup = akan.isEmpty && terbuka.any((p) => keadaanPeran(p, dikenal, sekarang) == KeadaanPeran.ditutup);
        return _Kerangka(
          judul: 'Daftar sebagai ${dikenal.label}',
          isi: Kosong(
            ikon: Icons.event_busy_outlined,
            judul: 'Pendaftaran $namaPeran ${ditutup ? 'sudah ditutup' : 'belum dibuka'}',
            pesan: akan.isNotEmpty
                ? 'Pendaftaran $namaPeran dibuka ${formatTanggalSingkat(akan.first)}.'
                : (ditutup ? 'Ikuti Instagram kami untuk kabar angkatan berikutnya.' : null),
            aksi: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (akan.isEmpty) ...[
                  ditutup ? const TautanInstagram() : const TautanInstagram(teks: 'Pantau Instagram kami untuk kabar terbaru'),
                  const SizedBox(height: Jarak.s3),
                ],
                FilledButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat semua program')),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Satu program pilihan untuk [peran]: kartu yang bisa diketuk di mana saja, dengan ubin ikon peran, judul program,
/// jendela pendaftaran, kuota, dan tombol "Daftar di ...".
class _KartuPilihan extends StatelessWidget {
  const _KartuPilihan({required this.program, required this.peran, required this.sekarang});

  final ProgramBimbel program;
  final PeranProgram peran;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final kuota = teksKuota(program, peran);
    void buka() => context.go(Rute.formDaftar(program.id, peran));
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: buka,
        excludeFromSemantics: true,
        canRequestFocus: false,
        child: Padding(
          padding: const EdgeInsets.all(Jarak.s4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UbinPeran(peran),
              const SizedBox(width: Jarak.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 2),
                    Text(program.judul, style: tema.titleMedium),
                    const SizedBox(height: Jarak.s1),
                    Text(teksKeadaanPeran(program, peran, sekarang), style: tema.bodyMedium),
                    if (kuota.isNotEmpty) Text(kuota, style: tema.bodySmall),
                    Text(teksUntukJenjang(program, peran), style: tema.bodySmall),
                    const SizedBox(height: Jarak.s3),
                    FilledButton(onPressed: buka, child: Text('Daftar di ${program.judul}')),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Kerangka extends StatelessWidget {
  const _Kerangka({required this.judul, required this.isi});

  final String judul;
  final Widget isi;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(leading: tombolBerandaBilaPerlu(context), title: JudulBilah(judul), actions: const [MenuAkun()]),
    body: ListView(children: [Lebar(maks: 640, child: isi)]),
  );
}

/// Mengganti halaman ini dengan [tujuan] begitu bingkai pertama selesai. `Router.neglect` ikut mengganti entrinya di riwayat browser:
/// tanpa itu Kembali membuka halaman perantara ini, yang langsung mengalihkan ke formulir lagi.
class _Alihkan extends StatefulWidget {
  const _Alihkan({required this.tujuan});

  final String tujuan;

  @override
  State<_Alihkan> createState() => _AlihkanState();
}

class _AlihkanState extends State<_Alihkan> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Router.neglect(context, () => context.go(widget.tujuan));
    });
  }

  @override
  Widget build(BuildContext context) => const _Kerangka(judul: 'Daftar', isi: Memuat(pesan: 'Membuka formulir pendaftaran'));
}
