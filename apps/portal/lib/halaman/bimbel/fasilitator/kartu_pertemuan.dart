import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_kelas.dart' show Meet, Pertemuan, StatusPertemuan;
import '../../../data/bimbel/model_presensi.dart' show StatusAbstrak;
import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/tautan.dart' show hostDari;
import '../../../util/waktu.dart';
import '../../../widget/umum.dart';
import 'dialog_pertemuan.dart';
import 'penyedia_fasilitator.dart';

/// Kartu daftar periksa satu pertemuan di beranda fasilitator: jadwal, tautan Meet, rekaman, absen, bonus, dan abstrak
/// menunggu, ditambah tombol "Buka layar QR" dan "Detail". Hitungan absen dan abstrak datang dari stream per pertemuan
/// yang hanya hidup selama kartunya tampil.
class KartuPertemuan extends ConsumerWidget {
  const KartuPertemuan({
    super.key,
    required this.program,
    required this.pertemuan,
    required this.meet,
    required this.uid,
    required this.sekarang,
    this.bacaSaja = false,
  });

  final ProgramBimbel program;
  final Pertemuan pertemuan;

  /// Tautan Meet pertemuan ini; null bila belum dipasang.
  final Meet? meet;

  /// Uid fasilitator yang sedang masuk (ditulis ke `diperbaruiOleh`).
  final String uid;
  final DateTime sekarang;

  /// Program selesai: tanpa tombol ubah.
  final bool bacaSaja;

  String get _nama => '${program.namaMapel(pertemuan.mapel)}, kelas ${pertemuan.kelas}';

  Future<void> _ubahMeet(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => DialogUbahMeet(programId: program.id, pertemuanId: pertemuan.id, uid: uid, judul: _nama, tautanAwal: meet?.tautan ?? ''),
    );
    if (ok == true && context.mounted) tampilkanPesan(context, 'Tautan Meet disimpan.');
  }

  Future<void> _ubahRekaman(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => DialogUbahRekaman(
        programId: program.id,
        pertemuanId: pertemuan.id,
        uid: uid,
        judul: _nama,
        rekamanAwal: pertemuan.linkRekaman,
        catatanAwal: pertemuan.catatan,
      ),
    );
    if (ok == true && context.mounted) tampilkanPesan(context, 'Rekaman dan catatan disimpan.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context);
    final p = pertemuan;
    final kunci = (programId: program.id, pertemuanId: p.id);
    final absen = ref.watch(absenPertemuanProvider(kunci));
    final abstrak = ref.watch(abstrakPertemuanProvider(kunci));
    final status = p.status(sekarang);
    final fase = program.faseNomor(p.fase)?.nama;

    final hadir = absen.value?.length;
    final diBonus = absen.value?.where((a) => a.poinBonus > 0).length;
    final menunggu = abstrak.value?.where((a) => a.status == StatusAbstrak.diajukan).length;

    final hostMeet = meet != null && meet!.ada ? hostDari(meet!.tautan) : null;
    final hostRekaman = p.adaRekaman ? hostDari(p.linkRekaman) : null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_nama, style: tema.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(
              [if (fase != null && fase.isNotEmpty) fase else 'Fase ${p.fase}', if (p.judul.isNotEmpty) p.judul].join(' · '),
              style: tema.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Label(status.label, warna: switch (status) {
                  StatusPertemuan.absenTerbuka => Warna.benar,
                  StatusPertemuan.belumDijadwalkan => Warna.raguTeks,
                  _ => Warna.tintaTua,
                }),
                Text(
                  p.terjadwal && p.selesai != null ? '${formatTanggalJam(p.mulai!)} sampai ${formatJam(p.selesai!)}' : 'Jadwal belum diatur admin',
                  style: tema.textTheme.bodyMedium,
                ),
              ],
            ),
            const SizedBox(height: 12),
            _BarisPeriksa(
              selesai: meet != null && meet!.ada,
              judul: 'Tautan Meet',
              keterangan: meet != null && meet!.ada ? 'Sudah dipasang${hostMeet == null ? '' : ' ($hostMeet)'}' : 'Belum dipasang',
              aksi: bacaSaja ? null : TextButton(onPressed: () => _ubahMeet(context), child: Text(meet != null && meet!.ada ? 'Ubah Meet' : 'Pasang Meet')),
            ),
            _BarisPeriksa(
              selesai: p.adaRekaman,
              judul: 'Rekaman',
              keterangan: p.adaRekaman ? 'Sudah dipasang${hostRekaman == null ? '' : ' ($hostRekaman)'}' : 'Belum ada',
              aksi: bacaSaja ? null : TextButton(onPressed: () => _ubahRekaman(context), child: Text(p.adaRekaman ? 'Ubah rekaman' : 'Pasang rekaman')),
            ),
            _BarisPeriksa(
              selesai: status == StatusPertemuan.absenTerbuka || (hadir ?? 0) > 0,
              judul: 'Absen',
              keterangan: [
                status == StatusPertemuan.absenTerbuka ? 'Terbuka' : 'Tertutup',
                if (absen.hasError) 'jumlah hadir belum bisa dimuat' else if (hadir == null) 'memuat jumlah hadir...' else '$hadir hadir',
              ].join(', '),
            ),
            _BarisPeriksa(
              selesai: (diBonus ?? 0) > 0,
              judul: 'Bonus',
              keterangan: diBonus == null || hadir == null
                  ? 'Memuat...'
                  : hadir == 0
                  ? 'Belum ada peserta hadir'
                  : '$diBonus dari $hadir peserta hadir sudah diberi bonus',
            ),
            _BarisPeriksa(
              selesai: menunggu == 0,
              judul: 'Abstrak',
              keterangan: abstrak.hasError
                  ? 'Belum bisa dimuat'
                  : menunggu == null
                  ? 'Memuat...'
                  : menunggu == 0
                  ? 'Tidak ada yang menunggu'
                  : '$menunggu abstrak menunggu tinjauan',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => context.push(Rute.qrAbsen(program.id, p.id)),
                  icon: const Icon(Icons.qr_code_2),
                  label: const Text('Buka layar QR'),
                ),
                OutlinedButton(onPressed: () => context.push(Rute.pertemuan(program.id, p.id)), child: const Text('Detail')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Satu baris daftar periksa: ikon sudah/belum (bentuk ikon berbeda, tidak hanya warna), judul, keterangan, dan aksi.
class _BarisPeriksa extends StatelessWidget {
  const _BarisPeriksa({required this.selesai, required this.judul, required this.keterangan, this.aksi});

  final bool selesai;
  final String judul;
  final String keterangan;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, right: 10),
            child: Icon(
              selesai ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 20,
              color: selesai ? Warna.benar : Warna.tintaTua,
              semanticLabel: selesai ? 'Sudah' : 'Belum',
            ),
          ),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '$judul: ', style: const TextStyle(fontWeight: FontWeight.w700)),
                        TextSpan(text: keterangan),
                      ],
                    ),
                    style: tema.textTheme.bodyMedium,
                  ),
                ),
                ?aksi,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
