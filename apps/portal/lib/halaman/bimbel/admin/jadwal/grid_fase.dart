import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_program.dart' show Fase, ProgramBimbel;
import '../../../../tema.dart';
import '../../../../util/bimbel/jadwal_grid.dart';
import '../../../../widget/umum.dart';
import 'model_jadwal.dart';

/// Satu sel jadwal (satu pertemuan): tanggal dan jam, atau "Belum dijadwalkan". Seluruh sel bisa ditekan (>= 48 dp).
class SelJadwal extends StatelessWidget {
  const SelJadwal({
    super.key,
    required this.keadaan,
    required this.nama,
    this.judulKelas,
    this.sorot = false,
    this.padaTekan,
  });

  final KeadaanSel keadaan;

  /// Untuk semantik, mis. "Kelas A, Penalaran Umum, Fase 1".
  final String nama;

  /// Dipakai pada tampilan kartu ponsel: label kelas di atas isi.
  final String? judulKelas;
  final bool sorot;
  final VoidCallback? padaTekan;

  String get _ringkas {
    if (!keadaan.ada) return 'pertemuan belum dibuat';
    if (!keadaan.terjadwal) return 'belum dijadwalkan';
    return '${teksTanggalSel(keadaan.mulai!)}, ${teksRentangJam(keadaan.mulai!, keadaan.selesai!)}';
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final k = keadaan;
    final semantik = [
      nama,
      _ringkas,
      if (k.judul.isNotEmpty) 'judul ${k.judul}',
      if (k.berubah) 'belum disimpan',
      if (sorot) 'terkena peringatan bentrok',
    ].join('. ');
    return Semantics(
      container: true,
      button: padaTekan != null,
      enabled: padaTekan != null,
      label: semantik,
      excludeSemantics: true,
      onTap: padaTekan,
      child: Material(
        color: sorot ? Warna.stabilo.withValues(alpha: 0.35) : (k.berubah ? Warna.tintaMuda.withValues(alpha: 0.5) : Colors.transparent),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: sorot ? const BorderSide(color: Warna.raguTeks, width: 2) : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: padaTekan,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (judulKelas != null) Text(judulKelas!, style: tema.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
                  if (!k.ada)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.block, size: 16),
                        const SizedBox(width: 6),
                        Expanded(child: Text('Belum dibuat', style: tema.bodyMedium?.copyWith(fontStyle: FontStyle.italic))),
                      ],
                    )
                  else if (k.terjadwal) ...[
                    Text(teksTanggalSel(k.mulai!), style: tema.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                    Text(teksRentangJam(k.mulai!, k.selesai!), style: tema.bodyMedium),
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.event_busy_outlined, size: 16),
                        const SizedBox(width: 6),
                        Expanded(child: Text('Belum dijadwalkan', style: tema.bodyMedium)),
                      ],
                    ),
                  if (k.ada && k.judul.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(k.judul, style: tema.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                  if (k.berubah || sorot)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (k.berubah) const Label('Belum disimpan', warna: Warna.raguTeks),
                          if (sorot) const Label('Bentrok', warna: Warna.salah),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Grid satu fase: baris per mapel, kolom per kelas (lebar >= 600 dp), atau kartu per mapel (ponsel).
class GridFase extends StatelessWidget {
  const GridFase({
    super.key,
    required this.program,
    required this.fase,
    required this.keadaan,
    required this.sorot,
    required this.kunciSel,
    required this.padaSel,
  });

  final ProgramBimbel program;
  final Fase fase;

  /// Keadaan per id pertemuan.
  final Map<String, KeadaanSel> keadaan;
  final Set<String> sorot;

  /// Kunci per id pertemuan, supaya sel yang disorot bisa digulir ke layar.
  final GlobalKey Function(String id) kunciSel;

  /// Null = hanya baca.
  final void Function(String id)? padaSel;

  static const double lebarMinTabel = 600;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      // Tabel butuh lebih lebar bila kelasnya banyak atau teks diperbesar; selain itu pakai kartu.
      final skala = MediaQuery.textScalerOf(context).scale(10) / 10;
      final perlu = (140 + 150 * program.kelas.length) * skala.clamp(1.0, 2.0);
      return c.maxWidth >= (perlu > lebarMinTabel ? perlu : lebarMinTabel) ? _tabel(context) : _kartu(context);
    },
  );

  Widget _sel(String kelas, String mapelId, {bool denganKelas = false}) {
    final id = idPertemuan(kelas, mapelId, fase.no);
    final k = keadaan[id] ?? KeadaanSel(id: id, ada: false);
    return KeyedSubtree(
      key: kunciSel(id),
      child: SelJadwal(
        key: Key('sel-$id'),
        keadaan: k,
        nama: namaSel(program, id),
        judulKelas: denganKelas ? 'Kelas $kelas' : null,
        sorot: sorot.contains(id),
        padaTekan: (padaSel == null || !k.ada) ? null : () => padaSel!(id),
      ),
    );
  }

  Widget _tabel(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final garis = BorderSide(color: Warna.tintaMuda);
    Widget kepala(String teks, {bool pertama = false}) => Padding(
      padding: const EdgeInsets.all(10),
      child: Semantics(header: true, child: Text(teks, style: tema.titleSmall)),
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 11, child: kepala('Mapel')),
                for (final k in program.kelas) Expanded(flex: 10, child: kepala('Kelas $k')),
              ],
            ),
          ),
          for (final m in program.mapel)
            DecoratedBox(
              decoration: BoxDecoration(border: Border(top: garis)),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 11,
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Align(alignment: Alignment.centerLeft, child: Text(m.nama, style: tema.bodyMedium?.copyWith(fontWeight: FontWeight.w600))),
                      ),
                    ),
                    for (final k in program.kelas)
                      Expanded(
                        flex: 10,
                        child: Padding(padding: const EdgeInsets.all(4), child: _sel(k, m.id)),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _kartu(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Column(
      children: [
        for (final m in program.mapel)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                      child: Semantics(header: true, child: Text(m.nama, style: tema.titleSmall)),
                    ),
                    for (var i = 0; i < program.kelas.length; i++) ...[
                      if (i > 0) const Divider(height: 8),
                      _sel(program.kelas[i], m.id, denganKelas: true),
                    ],
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Daftar peringatan bentrok yang bisa ditekan untuk menyorot sel terkait. Tidak memblokir penyimpanan.
class DaftarPeringatan extends StatelessWidget {
  const DaftarPeringatan({super.key, required this.peringatan, required this.teks, required this.padaTekan, required this.sorot});

  final List<PeringatanBentrok> peringatan;
  final String Function(PeringatanBentrok) teks;
  final void Function(PeringatanBentrok) padaTekan;
  final Set<String> sorot;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Card(
      color: Warna.stabilo.withValues(alpha: 0.18),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.warning_amber_rounded, color: Warna.raguTeks),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('Ada ${peringatan.length} jadwal yang bertabrakan', key: const Key('judul-peringatan'), style: tema.titleSmall),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('Ini hanya peringatan: jadwal tetap bisa disimpan. Tekan satu baris untuk menyorot selnya di grid.', style: tema.bodySmall),
            const SizedBox(height: 8),
            for (final b in peringatan)
              Semantics(
                button: true,
                label: teks(b),
                excludeSemantics: true,
                onTap: () => padaTekan(b),
                child: InkWell(
                  key: Key('peringatan-${kunciBentrok(b)}'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => padaTekan(b),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(b.ids.every(sorot.contains) ? Icons.my_location : Icons.chevron_right, size: 20),
                          const SizedBox(width: 8),
                          Expanded(child: Text(teks(b))),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
