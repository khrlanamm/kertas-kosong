import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_kelas.dart' show Pertemuan;
import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/riwayat_poin.dart';
import '../../../util/waktu.dart';
import '../../umum.dart';
import 'provider_bersama.dart';

// Riwayat poin satu peserta: provider gabungan dan widget yang dipakai kartu beranda peserta, halaman Riwayat poin, dan dialog
// Riwayat poin di langkah Peringkat (admin, A-216).

Duration? _tanpaUlang(int percobaan, Object galat) => null;

/// Koreksi poin milik sendiri (riwayat poin).
final koreksiPoinSayaProvider = StreamProvider.autoDispose.family<List<Koreksi>, KunciSaya>(
  (ref, k) => ref.watch(repoBimbelProvider).pantauKoreksiSaya(k.pid, k.uid),
  retry: _tanpaUlang,
);

/// Riwayat poin milik sendiri: absen, abstrak diterima, hadiah, dan koreksi, terbaru di atas. Galat salah satu sumber
/// poin menjadi galat; daftar pertemuan hanya pelengkap (judul, mapel abstrak), jadi galatnya diabaikan.
final riwayatPoinSayaProvider = Provider.autoDispose.family<AsyncValue<List<EntriPoin>>, KunciSaya>((ref, k) {
  final absen = ref.watch(absenSayaProvider(k));
  final abstrak = ref.watch(abstrakSayaProvider(k));
  final hadiah = ref.watch(hadiahSayaProvider((programId: k.pid, uid: k.uid)));
  final koreksi = ref.watch(koreksiPoinSayaProvider(k));
  final pertemuan = ref.watch(pertemuanProgramProvider(k.pid));
  final sumber = <AsyncValue<Object?>>[absen, abstrak, hadiah, koreksi];
  for (final s in sumber) {
    if (s.hasError) return AsyncError<List<EntriPoin>>(s.error!, s.stackTrace ?? StackTrace.empty);
  }
  if (sumber.any((s) => !s.hasValue) || (pertemuan.isLoading && !pertemuan.hasValue)) return const AsyncLoading<List<EntriPoin>>();
  return AsyncData(
    susunRiwayatPoin(
      absen: absen.value!,
      abstrak: abstrak.value!,
      hadiah: hadiah.value!,
      koreksi: koreksi.value!,
      pertemuan: {for (final Pertemuan p in pertemuan.value ?? const []) p.id: p},
    ),
  );
});

/// Muat ulang semua sumber riwayat poin.
void segarkanRiwayatPoin(WidgetRef ref, KunciSaya k) {
  ref.invalidate(absenSayaProvider(k));
  ref.invalidate(abstrakSayaProvider(k));
  ref.invalidate(hadiahSayaProvider((programId: k.pid, uid: k.uid)));
  ref.invalidate(koreksiPoinSayaProvider(k));
}

IconData _ikon(JenisPoin j) => switch (j) {
  JenisPoin.hadir => Icons.event_available_outlined,
  JenisPoin.abstrak => Icons.description_outlined,
  JenisPoin.hadiah => Icons.redeem_outlined,
  JenisPoin.koreksi => Icons.rule,
};

String _bertanda(int n) => n > 0 ? '+${formatAngka(n)}' : formatAngka(n);

/// Angka poin di kanan baris: hijau bila bertambah, merah bila berkurang, dengan label pembaca layar.
class _AngkaPoin extends StatelessWidget {
  const _AngkaPoin(this.poin);

  final int poin;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Semantics(
      label: '${poin < 0 ? 'kurang' : 'tambah'} ${formatAngka(poin.abs())} poin',
      child: ExcludeSemantics(
        child: Text(_bertanda(poin), style: tema.angka.copyWith(fontSize: tema.titleMedium?.fontSize, color: poin < 0 ? Warna.salah : Warna.benar)),
      ),
    );
  }
}

/// Ringkasan poin per sumber: kehadiran, bonus, abstrak, hadiah, koreksi, dan totalnya. Total tampil paling kecil 0, sama dengan
/// beranda dan peringkat.
class RingkasanSumberPoin extends StatelessWidget {
  const RingkasanSumberPoin({super.key, required this.ringkasan});

  final RingkasanSumber ringkasan;

  @override
  Widget build(BuildContext context) {
    final r = ringkasan;
    final tema = Theme.of(context).textTheme;
    Widget baris(String label, String? keterangan, int poin, {bool tebal = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Jarak.s1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: tebal ? tema.titleSmall : tema.bodyMedium),
                if (keterangan != null) Text(keterangan, style: tema.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: Jarak.s3),
          Text(
            tebal ? formatAngka(poin) : _bertanda(poin),
            style: tema.angka.copyWith(fontSize: (tebal ? tema.titleMedium : tema.bodyLarge)?.fontSize, fontWeight: tebal ? null : FontWeight.w600),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        baris('Kehadiran', '${r.hadir} kali hadir${r.lintas > 0 ? ', ${r.lintas} lintas kelas' : ''}', r.dasar),
        baris('Bonus kehadiran', null, r.bonus),
        baris('Abstrak', null, r.abstrak),
        baris('Hadiah', null, r.hadiah),
        baris('Koreksi', null, r.koreksi),
        const Divider(height: Jarak.s4),
        baris('Total', r.total < 0 ? keteranganPoinNegatif(r.total) : null, math.max(0, r.total), tebal: true),
      ],
    );
  }
}

/// Poin per mapel dari kehadiran dan abstrak.
class RingkasanMapelPoin extends StatelessWidget {
  const RingkasanMapelPoin({super.key, required this.program, required this.daftar});

  final ProgramBimbel program;
  final List<RingkasanMapel> daftar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final m in daftar)
          Padding(
            key: ValueKey('mapel-${m.mapel}'),
            padding: const EdgeInsets.symmetric(vertical: Jarak.s2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(m.mapel.isEmpty ? 'Mapel tidak diketahui' : program.namaMapel(m.mapel), style: tema.titleSmall),
                      Text(
                        [
                          '${m.hadir} kali hadir${m.lintas > 0 ? ' (${m.lintas} lintas kelas)' : ''}: ${formatAngka(m.poinHadir)} poin',
                          if (m.poinAbstrak > 0) 'abstrak ${formatAngka(m.poinAbstrak)} poin',
                        ].join(', '),
                        style: tema.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Jarak.s3),
                _AngkaPoin(m.poinHadir + m.poinAbstrak),
              ],
            ),
          ),
      ],
    );
  }
}

/// Satu baris riwayat poin: asal, kelas dan mapel (kehadiran dan abstrak), waktu, dan poinnya.
class BarisEntriPoin extends StatelessWidget {
  const BarisEntriPoin({super.key, required this.entri, required this.program, this.oleh});

  final EntriPoin entri;
  final ProgramBimbel program;

  /// Siapa yang memberi hadiah atau koreksi ("Oleh kamu"). Hanya diisi di layar admin.
  final String? oleh;

  @override
  Widget build(BuildContext context) {
    final e = entri;
    final tema = Theme.of(context).textTheme;
    final mapel = e.mapel == null ? null : program.namaMapel(e.mapel!);
    final judul = switch (e.jenis) {
      JenisPoin.hadir => mapel ?? 'Kehadiran',
      JenisPoin.abstrak => mapel == null ? 'Abstrak' : 'Abstrak $mapel',
      JenisPoin.hadiah => e.judul.isEmpty ? 'Hadiah poin' : e.judul,
      JenisPoin.koreksi => e.judul.isEmpty ? 'Koreksi poin' : e.judul,
    };
    final tempat = [if (e.fase != null) 'Fase ${e.fase}', if (e.kelas != null && e.kelas!.isNotEmpty) 'Kelas ${e.kelas}'].join(' · ');
    final namaFase = e.fase == null ? null : program.faseNomor(e.fase!)?.nama;
    return Padding(
      key: ValueKey('entri-${e.jenis.name}-${e.id}'),
      padding: const EdgeInsets.symmetric(vertical: Jarak.s2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: ExcludeSemantics(child: Icon(_ikon(e.jenis), size: 20, color: Warna.teksRedup)),
          ),
          const SizedBox(width: Jarak.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: Jarak.s2,
                  runSpacing: Jarak.s1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(judul, style: tema.titleSmall),
                    Label(e.jenis.label, nada: Nada.info),
                    if (e.lintasKelas) const Label('Lintas kelas', nada: Nada.info),
                    if (e.manual) const Label('Dicatat manual', nada: Nada.info),
                  ],
                ),
                const SizedBox(height: 2),
                if (e.judulPertemuan != null) Text(e.judulPertemuan!, style: tema.bodySmall),
                if (tempat.isNotEmpty && !judulMemuatTempat(e.judulPertemuan ?? '', fase: e.fase, namaFase: namaFase, kelas: e.kelas))
                  Text(tempat, style: tema.bodySmall),
                if (e.jenis == JenisPoin.hadir) Text(e.poinBonus > 0 ? '${e.poinDasar} dasar + ${e.poinBonus} bonus' : '${e.poinDasar} dasar', style: tema.bodySmall),
                if (e.catatan.isNotEmpty) Text(e.catatan, style: tema.bodySmall),
                if (e.waktu != null) Text(formatTanggalSingkat(e.waktu!), style: tema.bodySmall),
                if (oleh != null) Text(oleh!, style: tema.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: Jarak.s3),
          _AngkaPoin(e.poin),
        ],
      ),
    );
  }
}
