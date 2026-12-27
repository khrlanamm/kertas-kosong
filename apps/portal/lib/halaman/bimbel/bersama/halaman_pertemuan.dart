import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_presensi.dart' show StatusAbstrak;
import '../../../data/bimbel/model_program.dart' show StatusProgram;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/bimbel/bersama/baris_jadwal.dart' show TandaJadwalDigeser, labelLintasKelas;
import '../../../widget/bimbel/bersama/daftar_kehadiran.dart';
import '../../../widget/bimbel/bersama/daftar_materi.dart';
import '../../../widget/bimbel/bersama/kartu_abstrak.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart';
import '../../../widget/bimbel/bersama/latar_program.dart';
import '../../../widget/bimbel/bersama/provider_bersama.dart';
import '../../../widget/kartu_bagian.dart';
import '../../../widget/kepala_halaman.dart';
import '../../../widget/konten.dart';
import '../../../widget/umum.dart';
import '../fasilitator/dialog_pertemuan.dart' show ubahMeetPertemuan, ubahRekamanPertemuan;
import '../peserta/widget_peserta.dart' show aksiAbsen;

/// Detail satu pertemuan (`/pertemuan/:programId/:id`, di luar cangkang anggota): judul, mapel, kelas, fase, jadwal, status,
/// catatan, rekaman, materi (dimuat saat halaman dibuka), daftar hadir, dan, bagi peserta yang berhak, kartu abstrak.
/// Tautan Meet hanya untuk anggota diterima dan admin. Peserta mendapat tombol Absen selama absen terbuka. Fasilitator slot dan admin mendapat tombol ke layar QR; meninjau
/// abstrak dilakukan di layar QR, bukan di sini. Admin memasang tautan Meet, rekaman, catatan, dan materi dari sini: ia tidak
/// punya beranda fasilitator atau tentor.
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
            padding: const EdgeInsets.all(Jarak.s4),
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

/// Kartu polos dengan jarak dalam yang sama dengan [KartuBagian], untuk isi yang membawa judul bagiannya sendiri (materi).
class _Seksi extends StatelessWidget {
  const _Seksi({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width >= 600 ? Jarak.s5 : Jarak.s4),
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
    final programAktif = program.aktif(sekarang);
    final lintas = programAktif && tampil.peserta && tampil.kelas != null && tampil.kelas != p.kelas;
    final catatan = p.catatan.trim();

    final adminMengurus = tampil.admin && program.status != StatusProgram.dihapus;

    final bolehMeet = tampil.bolehMeetPada(sekarang);
    final Widget meetBagian;
    if (bolehMeet) {
      final kunciMeet = (pid: program.id, pertemuanId: p.id);
      final meet = ref.watch(meetPertemuanProvider(kunciMeet));
      // Galat dibedakan dari "belum diisi": tautan yang gagal dimuat bukan tautan yang belum dipasang fasilitator.
      meetBagian = meet.hasError
          ? GalatSebaris('Tautan Meet belum bisa dimuat.', ulangi: () => ref.invalidate(meetPertemuanProvider(kunciMeet)))
          : !meet.hasValue
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TombolMeet(pertemuan: p, meet: meet.value, sekarang: sekarang),
                if (adminMengurus)
                  TextButton.icon(
                    onPressed: () => ubahMeetPertemuan(context, program: program, pertemuan: p, uid: tampil.uid, tautanAwal: meet.value?.tautan ?? ''),
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(meet.value?.ada ?? false ? 'Ubah Meet' : 'Pasang Meet'),
                  ),
              ],
            );
    } else {
      meetBagian = const SizedBox.shrink();
    }

    final slotAsync = tampil.fasilitator ? ref.watch(slotProgramProvider(program.id)) : null;
    final slot = slotAsync?.value;
    final bolehQr = tampil.admin || (slot?.any((s) => s.kelas == p.kelas && s.mapel == p.mapel && s.fasilitatornya(tampil.uid)) ?? false);
    // Slot yang gagal dimuat menyembunyikan tombol QR tanpa kabar bila tidak diberi tahu.
    final slotGagal = !bolehQr && (slotAsync?.hasError ?? false);

    // Peserta yang membuka pertemuan saat absen terbuka langsung bisa absen dari sini, seperti di beranda.
    final kunciSaya = (pid: program.id, uid: tampil.uid);
    final absensi = !tampil.peserta
        ? null
        : aksiAbsen(
            programId: program.id,
            pertemuan: p,
            sekarang: sekarang,
            programAktif: programAktif,
            absen: ref.watch(absenSayaProvider(kunciSaya)).value?.where((a) => a.pertemuanId == p.id).firstOrNull,
            abstrakDiterima: ref.watch(abstrakSayaProvider(kunciSaya)).value?.any((a) => a.pertemuanId == p.id && a.status == StatusAbstrak.diterima) ?? false,
          );

    final tema = Theme.of(context).textTheme;
    return ListView(
      children: [
        Lebar(
          maks: 800,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KepalaHalaman(
                judul: judulPertemuan(program, p),
                aksi: [
                  Label(program.namaMapel(p.mapel), nada: Nada.info),
                  Label('Kelas ${p.kelas}', nada: Nada.info),
                  Label(namaFase, nada: Nada.info),
                  if (lintas) const Label(labelLintasKelas, nada: Nada.peringatan),
                  LabelStatusPertemuan(statusTampil(p, sekarang, programAktif: programAktif)),
                ],
                jarakBawah: Jarak.s4,
              ),
              KartuBagian(
                judul: 'Jadwal',
                ikon: Icons.schedule,
                jarakBawah: Jarak.s3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(teksWaktuPertemuan(p), style: tema.titleSmall),
                    TandaJadwalDigeser(pertemuan: p, jarakAtas: Jarak.s2),
                    if (fase != null && rentangFase(fase).isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text('$namaFase: ${rentangFase(fase)}', style: tema.bodySmall),
                    ],
                    if (bolehMeet) ...[const SizedBox(height: Jarak.s3), Align(alignment: Alignment.centerLeft, child: meetBagian)],
                    if (absensi != null) ...[const SizedBox(height: Jarak.s2), Align(alignment: Alignment.centerLeft, child: absensi)],
                    if (bolehQr) ...[
                      const SizedBox(height: Jarak.s2),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: programAktif
                            ? FilledButton.icon(
                                onPressed: () => context.push(Rute.qrAbsen(program.id, p.id)),
                                icon: const Icon(Icons.qr_code_2),
                                label: const Text('Buka layar QR absen'),
                              )
                            // Absennya tidak bisa dibuka lagi. Admin masih bisa meninjau abstrak di sana.
                            : OutlinedButton.icon(
                                onPressed: () => context.push(Rute.qrAbsen(program.id, p.id)),
                                icon: const Icon(Icons.groups_outlined),
                                label: Text(tampil.admin ? 'Lihat daftar hadir dan abstrak' : 'Lihat daftar hadir'),
                              ),
                      ),
                    ],
                    if (slotGagal) ...[
                      const SizedBox(height: Jarak.s2),
                      GalatSebaris('Daftar slot belum bisa dimuat, jadi tombol layar QR absen belum tampil.', ulangi: () => ref.invalidate(slotProgramProvider(program.id))),
                    ],
                  ],
                ),
              ),
              if (catatan.isNotEmpty) KartuBagian(judul: 'Catatan', ikon: Icons.notes, jarakBawah: Jarak.s3, child: Konten(catatan)),
              KartuBagian(
                judul: 'Rekaman',
                ikon: Icons.smart_display_outlined,
                jarakBawah: Jarak.s3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TombolRekaman(url: p.linkRekaman),
                    if (adminMengurus) ...[
                      const SizedBox(height: Jarak.s2),
                      TextButton.icon(
                        onPressed: () => ubahRekamanPertemuan(context, program: program, pertemuan: p, uid: tampil.uid),
                        icon: const Icon(Icons.edit_outlined),
                        label: Text(p.adaRekaman || catatan.isNotEmpty ? 'Ubah rekaman dan catatan' : 'Pasang rekaman dan catatan'),
                      ),
                    ],
                  ],
                ),
              ),
              // Tanpa kunci, tulisan yang belum terkirim terbawa ke pertemuan lain bila alamatnya berganti di halaman yang sama.
              KartuAbstrak(key: ValueKey((program.id, p.id)), tampil: tampil, pertemuan: p),
              _Seksi(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DaftarMateri(pid: program.id, pertemuanId: p.id),
                    if (adminMengurus) ...[
                      const SizedBox(height: Jarak.s2),
                      TextButton.icon(
                        onPressed: () => context.push(Rute.kelolaMateri(program.id, p.id)),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Kelola materi'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: Jarak.s3),
              KartuBagian(
                judul: 'Kehadiran',
                ikon: Icons.groups_outlined,
                child: DaftarKehadiran(program: program, pertemuanId: p.id, uidSaya: tampil.uid, mulai: p.mulai),
              ),
              const SizedBox(height: Jarak.s6),
            ],
          ),
        ),
      ],
    );
  }
}
