import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/bimbel/bersama/baris_jadwal.dart' show labelLintasKelas;
import '../../../widget/bimbel/bersama/daftar_kehadiran.dart';
import '../../../widget/bimbel/bersama/daftar_materi.dart';
import '../../../widget/bimbel/bersama/kartu_abstrak.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart';
import '../../../widget/bimbel/bersama/latar_program.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart';
import '../../../widget/konten.dart';
import '../../../widget/umum.dart';

/// Detail satu pertemuan (`/pertemuan/:programId/:id`, di luar cangkang anggota): judul, mapel, kelas, fase, jadwal, status,
/// catatan, rekaman, materi (dimuat saat halaman dibuka), daftar hadir, dan, bagi peserta yang berhak, kartu abstrak.
/// Tautan Meet hanya untuk anggota diterima dan admin. Fasilitator slot dan admin mendapat tombol ke layar QR; meninjau
/// abstrak dilakukan di layar QR, bukan di sini.
class HalamanPertemuan extends StatelessWidget {
  const HalamanPertemuan({super.key, required this.programId, required this.pertemuanId});

  final String programId;
  final String pertemuanId;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Pertemuan'),
      leading: context.canPop()
          ? null
          : IconButton(tooltip: 'Ke beranda', icon: const Icon(Icons.home_outlined), onPressed: () => context.go(Rute.beranda)),
      actions: const [MenuAkun()],
    ),
    body: IsiProgram(
      programId: programId,
      pembangun: (context, tampil) => IsiPertemuan(tampil: tampil, pertemuanId: pertemuanId),
    ),
  );
}

/// Isi layar pertemuan untuk satu program yang sudah dimuat.
class IsiPertemuan extends ConsumerWidget {
  const IsiPertemuan({super.key, required this.tampil, required this.pertemuanId});

  final TampilProgram tampil;
  final String pertemuanId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pid = tampil.programId;
    final semua = ref.watch(pertemuanProgramProvider(pid));
    return semua.when(
      loading: () => const Memuat(pesan: 'Memuat pertemuan'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(pertemuanProgramProvider(pid))),
      data: (daftar) {
        final p = daftar.where((x) => x.id == pertemuanId).firstOrNull;
        if (p == null) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Kosong(
                ikon: Icons.event_busy_outlined,
                judul: 'Pertemuan tidak ditemukan',
                pesan: 'Pertemuan ini tidak ada di program ini atau sudah dihapus.',
                aksi: FilledButton(onPressed: () => context.go(Rute.jadwal), child: const Text('Lihat jadwal')),
              ),
            ],
          );
        }
        return _Isi(tampil: tampil, pertemuan: p);
      },
    );
  }
}

class _Seksi extends StatelessWidget {
  const _Seksi({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [child]),
    ),
  );
}

class _Isi extends ConsumerWidget {
  const _Isi({required this.tampil, required this.pertemuan});

  final TampilProgram tampil;
  final Pertemuan pertemuan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final program = tampil.program;
    final p = pertemuan;
    final sekarang = ref.watch(sekarangMenitProvider);
    final fase = program.faseNomor(p.fase);
    final namaFase = fase == null || fase.nama.trim().isEmpty ? 'Fase ${p.fase}' : fase.nama.trim();
    final lintas = tampil.peserta && tampil.kelas != null && tampil.kelas != p.kelas;
    final catatan = p.catatan.trim();

    final Widget meetBagian;
    if (tampil.bolehMeet) {
      final kunciMeet = (pid: program.id, pertemuanId: p.id);
      final meet = ref.watch(meetPertemuanProvider(kunciMeet));
      // Galat dibedakan dari "belum diisi": tautan yang gagal dimuat bukan tautan yang belum dipasang fasilitator.
      meetBagian = meet.hasError
          ? GalatSebaris('Tautan Meet belum bisa dimuat.', ulangi: () => ref.invalidate(meetPertemuanProvider(kunciMeet)))
          : TombolMeet(pertemuan: p, meet: meet.value, sekarang: sekarang);
    } else {
      meetBagian = const SizedBox.shrink();
    }

    final slotAsync = tampil.fasilitator ? ref.watch(slotProgramProvider(program.id)) : null;
    final slot = slotAsync?.value;
    final bolehQr = tampil.admin || (slot?.any((s) => s.kelas == p.kelas && s.mapel == p.mapel && s.fasilitatornya(tampil.uid)) ?? false);
    // Slot yang gagal dimuat menyembunyikan tombol QR tanpa kabar bila tidak diberi tahu.
    final slotGagal = !bolehQr && (slotAsync?.hasError ?? false);

    return ListView(
      children: [
        Lebar(
          maks: 800,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(judulPertemuan(program, p), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Label(program.namaMapel(p.mapel)),
                  Label('Kelas ${p.kelas}'),
                  Label(namaFase),
                  if (lintas) const Label(labelLintasKelas),
                  LabelStatusPertemuan(statusTampil(p, sekarang)),
                ],
              ),
              const SizedBox(height: 16),
              _Seksi(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const JudulBagian('Jadwal', ikon: Icons.schedule),
                    const SizedBox(height: 6),
                    Text(teksWaktuPertemuan(p)),
                    if (fase != null && rentangFase(fase).isNotEmpty) Text('$namaFase: ${rentangFase(fase)}', style: const TextStyle(color: Colors.black87)),
                    if (tampil.bolehMeet) ...[const SizedBox(height: 8), Align(alignment: Alignment.centerLeft, child: meetBagian)],
                    if (bolehQr) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.icon(
                          onPressed: () => context.push(Rute.qrAbsen(program.id, p.id)),
                          icon: const Icon(Icons.qr_code_2),
                          label: const Text('Buka layar QR absen'),
                        ),
                      ),
                    ],
                    if (slotGagal) ...[
                      const SizedBox(height: 8),
                      GalatSebaris('Daftar slot belum bisa dimuat, jadi tombol layar QR absen belum tampil.', ulangi: () => ref.invalidate(slotProgramProvider(program.id))),
                    ],
                  ],
                ),
              ),
              if (catatan.isNotEmpty) ...[
                const SizedBox(height: 12),
                _Seksi(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [const JudulBagian('Catatan', ikon: Icons.notes), const SizedBox(height: 8), Konten(catatan)],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _Seksi(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const JudulBagian('Rekaman', ikon: Icons.smart_display_outlined),
                    const SizedBox(height: 8),
                    Align(alignment: Alignment.centerLeft, child: TombolRekaman(url: p.linkRekaman)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              KartuAbstrak(tampil: tampil, pertemuan: p),
              _Seksi(child: DaftarMateri(pid: program.id, pertemuanId: p.id)),
              const SizedBox(height: 12),
              _Seksi(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const JudulBagian('Kehadiran', ikon: Icons.groups_outlined),
                    const SizedBox(height: 8),
                    DaftarKehadiran(program: program, pertemuanId: p.id, uidSaya: tampil.uid),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
