import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_kelas.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/jendela_meet.dart' show meetAktif;
import '../../../util/waktu.dart';
import '../../../widget/umum.dart';
import 'logika_peserta.dart';
import 'provider_peserta.dart';
import 'widget_peserta.dart';

// Bagian beranda peserta tentang pertemuan: kartu pertemuan berikutnya, kelas lain yang sedang berlangsung, dan tiga
// pertemuan terdekat. Semua logika waktu memakai jam server lewat [sekarangServerProvider].

Label _labelStatus(Pertemuan p, DateTime sekarang) {
  if (p.absenTerbuka(sekarang)) return const Label('Absen terbuka', warna: Warna.raguTeks);
  if (sedangBerlangsung(p, sekarang)) return const Label('Sedang berlangsung', warna: Warna.benar);
  return const Label('Terjadwal');
}

/// Hitung mundur atau keterangan waktu satu pertemuan.
String teksWaktuPertemuan(Pertemuan p, DateTime sekarang) {
  final a = p.mulai;
  final b = p.selesai;
  if (a == null) return 'Belum dijadwalkan';
  if (sedangBerlangsung(p, sekarang)) return b == null ? 'Sedang berlangsung' : 'Sedang berlangsung, selesai pukul ${formatJam(b)}';
  if (sekarang.isBefore(a)) return 'Mulai dalam ${teksHitungMundur(a.difference(sekarang), formatHitungMundur)}';
  return 'Kelas sudah selesai, absen masih dibuka';
}

/// (a) Kartu pertemuan berikutnya untuk kelas sendiri.
class KartuPertemuanBerikutnya extends ConsumerWidget {
  const KartuPertemuanBerikutnya({super.key, required this.konteks, required this.program});

  final KonteksSaya konteks;
  final ProgramBimbel program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pertemuan = ref.watch(pertemuanProgramProvider(konteks.programId));
    return KartuBagian(
      judul: 'Pertemuan berikutnya',
      ikon: Icons.event_outlined,
      child: tampilAsync(
        pertemuan,
        pesanMemuat: 'Memuat jadwal',
        ulangi: () => ref.invalidate(pertemuanProgramProvider(konteks.programId)),
        data: (daftar) => _IsiPertemuanBerikutnya(konteks: konteks, program: program, daftar: daftar),
      ),
    );
  }
}

class _IsiPertemuanBerikutnya extends ConsumerWidget {
  const _IsiPertemuanBerikutnya({required this.konteks, required this.program, required this.daftar});

  final KonteksSaya konteks;
  final ProgramBimbel program;
  final List<Pertemuan> daftar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sekarang = ref.watch(sekarangServerProvider);
    final rencana = rencanaKelasSendiri(daftar, konteks.kelas ?? '', sekarang);
    final p = rencana.utama;
    if (p == null) {
      return TeksKosong(
        Icons.event_busy_outlined,
        rencana.adaPertemuan ? 'Semua pertemuan kelasmu sudah selesai. Rekamannya ada di perpustakaan.' : 'Belum ada pertemuan yang dijadwalkan untuk kelasmu.',
      );
    }
    final tema = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(program.namaMapel(p.mapel), style: tema.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            _labelStatus(p, sekarang),
          ],
        ),
        const SizedBox(height: 4),
        Text('Fase ${p.fase}${p.judul.isEmpty ? '' : ': ${p.judul}'} · Kelas ${p.kelas}'),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ExcludeSemantics(child: Icon(Icons.schedule, size: 20)),
            const SizedBox(width: 8),
            Expanded(child: Text(teksJadwal(p))),
          ],
        ),
        const SizedBox(height: 8),
        Semantics(
          liveRegion: false,
          child: Text(teksWaktuPertemuan(p, sekarang), style: tema.titleMedium?.copyWith(color: Warna.tintaTua, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.start,
          children: [
            TombolMeet(programId: konteks.programId, pertemuan: p, sekarang: sekarang),
            if (p.absenTerbuka(sekarang)) TombolAbsen(programId: konteks.programId, pertemuanId: p.id),
          ],
        ),
      ],
    );
  }
}

/// (b) Kelas lain yang sedang berlangsung atau absennya terbuka. Tidak tampil bila tidak ada, sedang memuat, atau galat
/// (kartu pertemuan berikutnya sudah menampilkan keadaan itu).
class KartuKelasLain extends ConsumerWidget {
  const KartuKelasLain({super.key, required this.konteks, required this.program});

  final KonteksSaya konteks;
  final ProgramBimbel program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daftar = ref.watch(pertemuanProgramProvider(konteks.programId)).value;
    if (daftar == null) return const SizedBox.shrink();
    return _IsiKelasLain(konteks: konteks, program: program, daftar: daftar);
  }
}

class _IsiKelasLain extends ConsumerWidget {
  const _IsiKelasLain({required this.konteks, required this.program, required this.daftar});

  final KonteksSaya konteks;
  final ProgramBimbel program;
  final List<Pertemuan> daftar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sekarang = ref.watch(sekarangServerProvider);
    final lain = kelasLainBerlangsung(daftar, konteks.kelas ?? '', sekarang);
    if (lain.isEmpty) return const SizedBox.shrink();
    return KartuBagian(
      judul: 'Kelas lain sedang berlangsung',
      ikon: Icons.swap_horiz,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Kamu boleh ikut dan absen di kelas lain. Poinnya tetap masuk, ditandai lintas kelas.'),
          for (final p in lain) ...[
            const Divider(height: 24),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${program.namaMapel(p.mapel)} · Kelas ${p.kelas}', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const Label('lintas kelas'),
                _labelStatus(p, sekarang),
              ],
            ),
            const SizedBox(height: 4),
            Text(teksJadwal(p)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.start,
              children: [
                if (meetAktif(p, sekarang)) TombolMeet(programId: konteks.programId, pertemuan: p, sekarang: sekarang, label: 'Ikut kelas ini'),
                if (p.absenTerbuka(sekarang)) TombolAbsen(programId: konteks.programId, pertemuanId: p.id),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// (d) Tiga pertemuan terdekat berikutnya dan tautan ke jadwal lengkap.
class KartuJadwalTerdekat extends ConsumerWidget {
  const KartuJadwalTerdekat({super.key, required this.konteks, required this.program});

  final KonteksSaya konteks;
  final ProgramBimbel program;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pertemuan = ref.watch(pertemuanProgramProvider(konteks.programId));
    return KartuBagian(
      judul: 'Jadwal terdekat',
      ikon: Icons.calendar_month_outlined,
      tautan: TextButton.icon(
        style: gayaTombolTeks,
        onPressed: () => context.go(Rute.jadwal),
        icon: const Icon(Icons.arrow_forward),
        label: const Text('Jadwal lengkap'),
      ),
      child: tampilAsync(
        pertemuan,
        pesanMemuat: 'Memuat jadwal',
        ulangi: () => ref.invalidate(pertemuanProgramProvider(konteks.programId)),
        data: (daftar) => _IsiJadwalTerdekat(konteks: konteks, program: program, daftar: daftar),
      ),
    );
  }
}

class _IsiJadwalTerdekat extends ConsumerWidget {
  const _IsiJadwalTerdekat({required this.konteks, required this.program, required this.daftar});

  final KonteksSaya konteks;
  final ProgramBimbel program;
  final List<Pertemuan> daftar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sekarang = ref.watch(sekarangServerProvider);
    final berikutnya = rencanaKelasSendiri(daftar, konteks.kelas ?? '', sekarang).berikutnya;
    if (berikutnya.isEmpty) return const TeksKosong(Icons.event_available_outlined, 'Belum ada pertemuan lain yang dijadwalkan.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < berikutnya.length; i++) ...[
          if (i > 0) const Divider(height: 8),
          _BarisJadwal(programId: konteks.programId, p: berikutnya[i], program: program, sekarang: sekarang),
        ],
      ],
    );
  }
}

class _BarisJadwal extends StatelessWidget {
  const _BarisJadwal({required this.programId, required this.p, required this.program, required this.sekarang});

  final String programId;
  final Pertemuan p;
  final ProgramBimbel program;
  final DateTime sekarang;

  @override
  Widget build(BuildContext context) {
    final absen = p.absenTerbuka(sekarang);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => context.push(Rute.pertemuan(programId, p.id)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(judulPertemuan(p, program.namaMapel), style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(teksJadwal(p), style: Theme.of(context).textTheme.bodySmall),
                        const SizedBox(height: 4),
                        _labelStatus(p, sekarang),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
          ),
        ),
        if (absen) Padding(padding: const EdgeInsets.only(bottom: 8), child: TombolAbsen(programId: programId, pertemuanId: p.id)),
      ],
    );
  }
}
