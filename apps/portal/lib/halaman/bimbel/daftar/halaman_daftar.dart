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
import '../../../tema.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart' show GalatSebaris;
import '../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../util/waktu.dart';
import '../../../widget/kepala_halaman.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'form/baris_peran.dart';
import 'form/kartu_status.dart';
import 'form/penyedia_daftar.dart';

/// Daftar program bimbel yang pendaftarannya terbuka (rute /daftar). Seminar tidak didaftar di sini, kecuali spanduk di
/// atas untuk seminar yang absennya sedang dibuka (tautan ke `/absen?p=<id>`). Tiap kartu menunjukkan keadaan pendaftaran
/// tiga peran; bila akun sudah mendaftar di program itu, kartu menampilkan statusnya.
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
          final seminar = seminarAbsenDibuka(semua, sekarang, sertakanUji: admin);
          return ListView(
            children: [
              Lebar(
                maks: 760,
                child: daftar.isEmpty
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final p in seminar) _SpandukAbsenSeminar(program: p),
                          const Kosong(
                            ikon: Icons.event_busy_outlined,
                            judul: 'Belum ada pendaftaran yang dibuka.',
                            pesan: 'Pantau Instagram kami.',
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final p in seminar) _SpandukAbsenSeminar(program: p),
                          const KepalaHalaman(
                            judul: 'Pilih programmu',
                            keterangan: 'Pilih peran yang kamu minati. Satu akun hanya bisa terdaftar di satu program yang sedang berjalan.',
                          ),
                          for (final p in daftar)
                            Padding(padding: const EdgeInsets.only(bottom: Jarak.s4), child: _KartuProgram(program: p, sekarang: sekarang)),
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
    final tema = Theme.of(context).textTheme;
    final struktur = ringkasanStruktur(program);
    final rentang = rentangFase(program.fase);
    final tepi = MediaQuery.sizeOf(context).width >= 600 ? Jarak.s6 : Jarak.s4;
    return Card(
      child: Padding(
        padding: EdgeInsets.fromLTRB(tepi, tepi, tepi, Jarak.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(program.judul, style: tema.titleLarge)),
            if (struktur.isNotEmpty || rentang.isNotEmpty) const SizedBox(height: Jarak.s2),
            if (struktur.isNotEmpty) _Keterangan(Icons.view_module_outlined, struktur),
            if (rentang.isNotEmpty) _Keterangan(Icons.event_outlined, 'Kelas berlangsung $rentang.'),
            if (program.fase.isNotEmpty) ...[
              const SizedBox(height: Jarak.s2),
              Wrap(
                spacing: Jarak.s2,
                runSpacing: Jarak.s1,
                children: [for (final f in program.fase) Chip(label: Text(f.nama.isEmpty ? 'Fase ${f.no}' : f.nama), visualDensity: VisualDensity.compact)],
              ),
            ],
            const SizedBox(height: Jarak.s4),
            // Status pendaftaran yang gagal dimuat bukan "belum mendaftar": diberi tahu dengan "Coba lagi".
            if (sayaAsync.hasError) ...[
              GalatSebaris('Status pendaftaranmu belum bisa dimuat.', ulangi: () => ref.invalidate(pendaftarSayaProvider(program.id))),
              const SizedBox(height: Jarak.s2),
            ],
            if (saya != null)
              _StatusSaya(program: program, saya: saya, sekarang: sekarang)
            else
              for (final (i, peran) in PeranProgram.values.indexed)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : Jarak.s2),
                  child: BarisPeranDaftar(
                    program: program,
                    peran: peran,
                    sekarang: sekarang,
                    padaDaftar: () => context.push(Rute.formDaftar(program.id, peran)),
                    jenjang: ref.watch(penggunaProvider).value?.jenjang,
                    keProfil: () => context.push(Rute.profilKe(Rute.daftar)),
                  ),
                ),
            const SizedBox(height: Jarak.s1),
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

/// Spanduk seminar yang absennya sedang dibuka, dengan tombol **Absen** ke halaman absen seminar.
class _SpandukAbsenSeminar extends StatelessWidget {
  const _SpandukAbsenSeminar({required this.program});

  final ProgramBimbel program;

  @override
  Widget build(BuildContext context) {
    final sampai = program.absenSampai;
    return Padding(
      padding: const EdgeInsets.only(bottom: Jarak.s4),
      child: Spanduk(
        key: ValueKey('spanduk-absen-${program.id}'),
        nada: Nada.sukses,
        ikon: Icons.qr_code_2,
        judul: 'Absen ${program.judul.isEmpty ? 'seminar' : program.judul} sedang dibuka',
        pesan: '${sampai == null ? '' : 'Sampai ${formatJam(sampai)}. '}Pindai QR di layar panitia, atau ketik kodenya di halaman absen.',
        aksi: FilledButton.icon(
          onPressed: () => context.push(Rute.absen(programId: program.id)),
          icon: const Icon(Icons.how_to_reg_outlined),
          label: const Text('Absen'),
        ),
      ),
    );
  }
}

/// Satu baris keterangan program dengan ikon kecil di depannya.
class _Keterangan extends StatelessWidget {
  const _Keterangan(this.ikon, this.teks);

  final IconData ikon;
  final String teks;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Jarak.s1),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: ExcludeSemantics(child: Icon(ikon, size: 18, color: Warna.tinta600)),
        ),
        const SizedBox(width: Jarak.s2),
        Expanded(child: Text(teks)),
      ],
    ),
  );
}

class _StatusSaya extends StatelessWidget {
  const _StatusSaya({required this.program, required this.saya, required this.sekarang});

  final ProgramBimbel program;
  final PendaftarProgram saya;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context) {
    final bisaUbah = saya.status != StatusPendaftar.ditolak && keadaanPeran(program, saya.peran, sekarang, baru: false) == KeadaanPeran.dibuka;
    return KartuStatusDaftar(
      saya: saya,
      jenis: JenisProgram.bimbel,
      aksi: saya.status == StatusPendaftar.ditolak
          ? null
          : Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s2,
              children: [
                FilledButton(onPressed: () => context.go(Rute.beranda), child: const Text('Buka beranda')),
                if (bisaUbah)
                  OutlinedButton(onPressed: () => context.push(Rute.formDaftar(program.id, saya.peran)), child: const Text('Ubah data')),
              ],
            ),
    );
  }
}
