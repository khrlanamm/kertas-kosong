import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/providers.dart' show penggunaProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../util/waktu.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/umum.dart';
import 'form/penyedia_daftar.dart';

/// Tujuan tombol "Daftar sebagai ..." di website (rute /daftar/:peran). Mencari program terbit yang pendaftaran perannya
/// dibuka: satu program langsung membuka formulirnya, beberapa program menampilkan pilihan, tidak ada menampilkan pesan ramah.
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
        final dibuka = [for (final p in terbuka) if (p.aturan(dikenal).sedangDibuka(sekarang)) p];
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
                Text('Pilih program', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('Ada beberapa program yang membuka pendaftaran $namaPeran. Pilih salah satu.'),
                const SizedBox(height: 16),
                for (final p in dibuka)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(p.judul, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                            const SizedBox(height: 4),
                            Text(teksKeadaanPeran(p, dikenal, sekarang)),
                            const SizedBox(height: 12),
                            FilledButton(onPressed: () => context.go(Rute.formDaftar(p.id, dikenal)), child: Text('Daftar di ${p.judul}')),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        }

        // Tidak ada yang dibuka: beri tahu kapan program berikutnya buka bila ada.
        final akan = [
          for (final p in terbuka)
            if (keadaanPeran(p, dikenal, sekarang) == KeadaanPeran.belumBuka) p.aturan(dikenal).buka!,
        ]..sort();
        return _Kerangka(
          judul: 'Daftar sebagai ${dikenal.label}',
          isi: Kosong(
            ikon: Icons.event_busy_outlined,
            judul: 'Pendaftaran $namaPeran belum dibuka',
            pesan: akan.isEmpty ? 'Pantau Instagram kami untuk kabar terbaru.' : 'Pendaftaran $namaPeran dibuka ${formatTanggalSingkat(akan.first)}.',
            aksi: FilledButton(onPressed: () => context.go(Rute.daftar), child: const Text('Lihat semua program')),
          ),
        );
      },
    );
  }
}

class _Kerangka extends StatelessWidget {
  const _Kerangka({required this.judul, required this.isi});

  final String judul;
  final Widget isi;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(judul), actions: const [MenuAkun()]),
    body: ListView(children: [Lebar(maks: 640, child: isi)]),
  );
}

/// Mengganti halaman ini dengan [tujuan] begitu bingkai pertama selesai (`context.go`, bukan `push`, supaya tombol
/// kembali tidak membawa pengguna ke halaman perantara).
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
      if (mounted) context.go(widget.tujuan);
    });
  }

  @override
  Widget build(BuildContext context) => const _Kerangka(judul: 'Daftar', isi: Memuat(pesan: 'Membuka formulir pendaftaran'));
}
