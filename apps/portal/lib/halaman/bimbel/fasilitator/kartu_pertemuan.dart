import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_kelas.dart' show Meet, Pertemuan, StatusPertemuan;
import '../../../data/bimbel/model_presensi.dart' show Absen;
import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/tautan.dart' show hostDari;
import '../../../util/waktu.dart';
import '../../../widget/bimbel/bersama/baris_jadwal.dart' show TandaJadwalDigeser;
import '../../../widget/umum.dart';
import 'dialog_geser_jadwal.dart';
import 'dialog_pertemuan.dart';
import 'penyedia_fasilitator.dart';

/// Kartu daftar periksa satu pertemuan di beranda fasilitator: jadwal, tautan Meet, rekaman, absen, bonus, dan abstrak
/// menunggu, ditambah tombol "Buka layar QR", "Detail", dan "Geser jadwal" (hanya selama penggeseran masih diizinkan server). Hitungan absen dan abstrak datang dari stream per pertemuan
/// yang hanya hidup selama kartunya tampil.
class KartuPertemuan extends ConsumerWidget {
  const KartuPertemuan({
    super.key,
    required this.program,
    required this.pertemuan,
    required this.meet,
    this.meetSiap = true,
    required this.uid,
    required this.sekarang,
    this.bacaSaja = false,
  });

  final ProgramBimbel program;
  final Pertemuan pertemuan;

  /// Tautan Meet pertemuan ini; null bila belum dipasang.
  final Meet? meet;

  /// False selama daftar Meet memuat atau gagal dimuat: "Belum dipasang" dan tombol Pasang akan menimpa tautan yang sudah ada.
  final bool meetSiap;

  /// Uid fasilitator yang sedang masuk (ditulis ke `diperbaruiOleh`).
  final String uid;
  final DateTime sekarang;

  /// Program selesai: tanpa tombol ubah, dan tanpa baris Tautan Meet karena tautannya dihapus otomatis (A-219).
  final bool bacaSaja;

  String get _nama => '${program.namaMapel(pertemuan.mapel)}, kelas ${pertemuan.kelas}';

  Future<void> _ubahMeet(BuildContext context) async {
    final hasil = await showDialog<HasilUbahMeet>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DialogUbahMeet(programId: program.id, pertemuanId: pertemuan.id, uid: uid, judul: _nama, tautanAwal: meet?.tautan ?? ''),
    );
    if (hasil == null || !context.mounted) return;
    tampilkanPesan(context, switch (hasil) {
      HasilUbahMeet.disimpan => 'Tautan Meet disimpan.',
      HasilUbahMeet.dihapus => 'Tautan Meet dihapus.',
    });
  }

  Future<void> _ubahRekaman(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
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

  Future<void> _geser(BuildContext context) async {
    final hasil = await tampilkanDialogGeserJadwal(context, program: program, pertemuan: pertemuan, admin: false);
    if (hasil != null && context.mounted) tampilkanPesan(context, 'Jadwal digeser.');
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
    final uidHadir = {for (final a in absen.value ?? const <Absen>[]) a.uid};
    final menunggu = switch (abstrak.value) {
      final semua? => abstrakMenunggu(semua, uidHadir).length,
      null => null,
    };

    final hostMeet = meet != null && meet!.ada ? hostDari(meet!.tautan) : null;
    final hostRekaman = p.adaRekaman ? hostDari(p.linkRekaman) : null;

    final adaMeet = meet != null && meet!.ada;
    final bisaGeser = !bacaSaja && !absen.hasError && bolehGeserFasilitator(program, p, sekarang, jumlahAbsen: hadir);

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s4, Jarak.s4, Jarak.s3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(_nama, style: tema.textTheme.titleMedium)),
                const SizedBox(height: 2),
                Text(
                  [if (fase != null && fase.isNotEmpty) fase else 'Fase ${p.fase}', if (p.judul.isNotEmpty) p.judul].join(' · '),
                  style: tema.textTheme.bodySmall,
                ),
                const SizedBox(height: Jarak.s3),
                Wrap(
                  spacing: Jarak.s2,
                  runSpacing: Jarak.s1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    switch (status) {
                      StatusPertemuan.absenTerbuka => Label(status.label, nada: Nada.sukses),
                      StatusPertemuan.belumDijadwalkan => Label(status.label, nada: Nada.peringatan),
                      StatusPertemuan.terjadwal when p.mulai != null && !sekarang.isBefore(p.mulai!) => const Label('Sedang berlangsung', nada: Nada.sukses),
                      StatusPertemuan.terjadwal => Label(status.label, nada: Nada.info),
                      StatusPertemuan.selesai => Label(status.label, warna: Warna.teksRedup),
                    },
                    Text(
                      p.terjadwal && p.selesai != null ? formatRentang(p.mulai!, p.selesai!) : 'Jadwal belum diatur panitia',
                      style: tema.textTheme.bodyMedium,
                    ),
                  ],
                ),
                TandaJadwalDigeser(pertemuan: p, jarakAtas: Jarak.s2),
              ],
            ),
          ),
          const Divider(height: 1),
          // Daftar periksa: satu baris per hal yang harus beres sebelum, selama, dan sesudah kelas.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!bacaSaja)
                  _BarisPeriksa(
                    selesai: adaMeet,
                    judul: 'Tautan Meet',
                    keterangan: !meetSiap
                        ? 'Belum bisa dimuat'
                        : adaMeet
                        ? 'Sudah dipasang${hostMeet == null ? '' : ' ($hostMeet)'}'
                        : 'Belum dipasang',
                    labelAksi: !meetSiap ? null : (adaMeet ? 'Ubah Meet' : 'Pasang Meet'),
                    padaAksi: () => _ubahMeet(context),
                  ),
                _BarisPeriksa(
                  selesai: p.adaRekaman,
                  judul: 'Rekaman',
                  keterangan: p.adaRekaman ? 'Sudah dipasang${hostRekaman == null ? '' : ' ($hostRekaman)'}' : 'Belum ada',
                  labelAksi: bacaSaja ? null : (p.adaRekaman ? 'Ubah rekaman' : 'Pasang rekaman'),
                  padaAksi: () => _ubahRekaman(context),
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
                  keterangan: absen.hasError
                      ? 'Belum bisa dimuat'
                      : diBonus == null || hadir == null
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
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(Jarak.s4),
            child: Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s2,
              children: [
                FilledButton.icon(
                  onPressed: () => context.push(Rute.qrAbsen(program.id, p.id)),
                  icon: const Icon(Icons.qr_code_2),
                  label: const Text('Buka layar QR'),
                ),
                OutlinedButton(onPressed: () => context.push(Rute.pertemuan(program.id, p.id)), child: const Text('Detail')),
                if (bisaGeser)
                  OutlinedButton.icon(
                    key: ValueKey('geser-${p.id}'),
                    onPressed: () => _geser(context),
                    icon: const Icon(Icons.edit_calendar_outlined),
                    label: const Text('Geser jadwal'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Satu baris daftar periksa: ikon sudah/belum (bentuk ikon berbeda, tidak hanya warna), judul, keterangan, dan aksi. Bila
/// muat, aksi berada di kanan baris; di layar sempit atau teks besar aksi turun ke bawah keterangan.
class _BarisPeriksa extends StatelessWidget {
  const _BarisPeriksa({required this.selesai, required this.judul, required this.keterangan, this.labelAksi, this.padaAksi});

  final bool selesai;
  final String judul;
  final String keterangan;

  /// Teks tombol aksi; null berarti tanpa tombol.
  final String? labelAksi;
  final VoidCallback? padaAksi;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final teks = Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$judul: ', style: const TextStyle(fontWeight: FontWeight.w700, color: Warna.tinta950)),
          TextSpan(text: keterangan),
        ],
      ),
      style: tema.bodyMedium,
    );
    final label = labelAksi;
    // Tiap baris setinggi tombol (48 dp); ikon, teks, dan tombol sejajar pada baris pertama keterangan.
    const tepi = (48 - 20) / 2;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: tepi),
          child: Icon(
            selesai ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 20,
            color: selesai ? Nada.sukses.ikon : Warna.teksRedup,
            semanticLabel: selesai ? 'Sudah' : 'Belum',
          ),
        ),
        const SizedBox(width: Jarak.s3),
        Expanded(
          child: label == null
              ? Padding(padding: const EdgeInsets.symmetric(vertical: tepi), child: teks)
              : LayoutBuilder(
                  builder: (context, box) {
                    final sebaris = box.maxWidth >= MediaQuery.textScalerOf(context).scale(340);
                    if (sebaris) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: tepi), child: teks)),
                          const SizedBox(width: Jarak.s2),
                          TextButton(onPressed: padaAksi, child: Text(label)),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(padding: const EdgeInsets.only(top: tepi), child: teks),
                        // Rata kiri dengan keterangan; sasaran sentuh tetap 48 dp.
                        TextButton(
                          onPressed: padaAksi,
                          style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: AlignmentDirectional.centerStart),
                          child: Text(label),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }
}
