import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_anggota.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/model.dart' show JenisProgram, StatusPendaftar;
import '../../../data/providers.dart' show penggunaProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart' show GalatSebaris;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../widget/umum.dart';
import 'form/baris_peran.dart';
import 'form/kartu_status.dart';
import 'form/penyedia_daftar.dart';

/// Daftar program bimbel yang pendaftarannya terbuka (rute /daftar). Seminar tidak ada di sini. Tiap kartu menunjukkan
/// keadaan pendaftaran tiga peran; bila akun sudah mendaftar di program itu, kartu menampilkan statusnya.
class HalamanDaftar extends ConsumerWidget {
  const HalamanDaftar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final program = ref.watch(programTerbitBimbelProvider);
    // Jam menit: jendela pendaftaran tidak butuh detik, dan seluruh daftar tidak perlu dibangun ulang tiap detik.
    final sekarang = ref.watch(sekarangMenitProvider);
    final admin = ref.watch(penggunaProvider).value?.admin ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('Daftar program'), actions: const [MenuAkun()]),
      body: program.when(
        loading: () => const Memuat(pesan: 'Memuat program'),
        error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(programTerbitBimbelProvider)),
        data: (semua) {
          final daftar = programBimbelTerbuka(semua, sekarang, sertakanUji: admin);
          return ListView(
            children: [
              Lebar(
                maks: 760,
                child: daftar.isEmpty
                    ? const Kosong(
                        ikon: Icons.event_busy_outlined,
                        judul: 'Belum ada pendaftaran yang dibuka.',
                        pesan: 'Pantau Instagram kami.',
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Pilih programmu', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          const Text('Pilih peran yang kamu minati. Satu akun hanya bisa terdaftar di satu program yang sedang berjalan.'),
                          const SizedBox(height: 16),
                          for (final p in daftar) Padding(padding: const EdgeInsets.only(bottom: 16), child: _KartuProgram(program: p, sekarang: sekarang)),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _KartuProgram extends ConsumerWidget {
  const _KartuProgram({required this.program, required this.sekarang});

  final ProgramBimbel program;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sayaAsync = ref.watch(pendaftarSayaProvider(program.id));
    final saya = sayaAsync.value;
    final tema = Theme.of(context);
    final struktur = ringkasanStruktur(program);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(program.judul, style: tema.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            if (struktur.isNotEmpty) ...[const SizedBox(height: 4), Text(struktur)],
            if (rentangFase(program.fase).isNotEmpty) Text('Kelas berlangsung ${rentangFase(program.fase)}.'),
            if (program.fase.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [for (final f in program.fase) Chip(label: Text(f.nama.isEmpty ? 'Fase ${f.no}' : f.nama), visualDensity: VisualDensity.compact)],
              ),
            ],
            const SizedBox(height: 12),
            // Status pendaftaran yang gagal dimuat bukan "belum mendaftar": diberi tahu dengan "Coba lagi".
            if (sayaAsync.hasError) ...[
              GalatSebaris('Status pendaftaranmu belum bisa dimuat.', ulangi: () => ref.invalidate(pendaftarSayaProvider(program.id))),
              const SizedBox(height: 8),
            ],
            if (saya != null)
              _StatusSaya(program: program, saya: saya, sekarang: sekarang)
            else
              for (final peran in PeranProgram.values)
                BarisPeranDaftar(
                  program: program,
                  peran: peran,
                  sekarang: sekarang,
                  padaDaftar: () => context.push(Rute.formDaftar(program.id, peran)),
                ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: () => context.push(Rute.program(program.id)), child: const Text('Lihat detail program')),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusSaya extends StatelessWidget {
  const _StatusSaya({required this.program, required this.saya, required this.sekarang});

  final ProgramBimbel program;
  final PendaftarProgram saya;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context) {
    final bisaUbah = saya.status != StatusPendaftar.ditolak && keadaanPeran(program, saya.peran, sekarang) == KeadaanPeran.dibuka;
    return KartuStatusDaftar(
      saya: saya,
      jenis: JenisProgram.bimbel,
      aksi: saya.status == StatusPendaftar.ditolak
          ? null
          : Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Buka beranda')),
                if (bisaUbah)
                  OutlinedButton(onPressed: () => context.push(Rute.formDaftar(program.id, saya.peran)), child: const Text('Ubah data')),
              ],
            ),
    );
  }
}
