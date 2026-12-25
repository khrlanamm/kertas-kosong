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
    this.bertabrakan = false,
    this.diLuarFase = false,
    this.padaTekan,
  });

  final KeadaanSel keadaan;

  /// Untuk semantik, mis. "Kelas A, Penalaran Umum, Fase 1".
  final String nama;

  /// Dipakai pada tampilan kartu ponsel: label kelas di atas isi.
  final String? judulKelas;

  /// Sedang ditunjuk (peringatan yang ditekan, atau sel yang menahan Simpan): hanya bingkai dan latarnya.
  final bool sorot;

  /// Waktunya bersamaan dengan jadwal lain di kelas yang sama atau dengan pengajar yang sama.
  final bool bertabrakan;
  final bool diLuarFase;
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
      ...k.bentrok,
      if (bertabrakan) 'bentrok dengan jadwal lain',
      if (diLuarFase) 'di luar fase',
      if (k.digeser != null) 'jadwalnya pernah digeser',
    ].join('. ');
    return Semantics(
      container: true,
      button: padaTekan != null,
      enabled: padaTekan != null,
      label: semantik,
      child: Material(
        color: sorot ? Nada.sorot.latar : (k.berubah ? Nada.peringatan.latar : (k.terjadwal ? Colors.white : Warna.tinta50)),
        shape: RoundedRectangleBorder(
          borderRadius: Sudut.rKecil,
          side: sorot ? const BorderSide(color: Warna.raguTeks, width: 2) : BorderSide(color: k.berubah ? Nada.peringatan.garis : Warna.garis),
        ),
        child: InkWell(
          borderRadius: Sudut.rKecil,
          onTap: padaTekan,
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 72),
              child: Padding(
                padding: const EdgeInsets.all(Jarak.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (judulKelas != null) ...[Text(judulKelas!, style: tema.labelLarge?.copyWith(fontWeight: FontWeight.w700, color: Warna.tinta700)), const SizedBox(height: Jarak.s1)],
                    if (!k.ada)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.block, size: 16, color: Warna.teksRedup)),
                          const SizedBox(width: Jarak.s2),
                          Expanded(child: Text('Belum dibuat', style: tema.bodyMedium?.copyWith(fontStyle: FontStyle.italic, color: Warna.teksRedup))),
                        ],
                      )
                    else if (k.terjadwal) ...[
                      Text(teksTanggalSel(k.mulai!), style: tema.titleSmall),
                      Text(teksRentangJam(k.mulai!, k.selesai!), style: tema.bodyMedium?.copyWith(color: Warna.teksRedup)),
                    ] else
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.event_busy_outlined, size: 16, color: Warna.teksRedup)),
                          const SizedBox(width: Jarak.s2),
                          Expanded(child: Text('Belum dijadwalkan', style: tema.bodyMedium?.copyWith(color: Warna.teksRedup))),
                        ],
                      ),
                    if (k.ada && k.judul.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(k.judul, style: tema.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                      ),
                    for (final teks in k.bentrok)
                      Padding(
                        padding: const EdgeInsets.only(top: Jarak.s1),
                        child: Text(teks, style: tema.bodySmall?.copyWith(color: Nada.bahaya.teks, fontWeight: FontWeight.w600)),
                      ),
                    if (bertabrakan || diLuarFase || k.berubah || k.digeser != null)
                      Padding(
                        padding: const EdgeInsets.only(top: Jarak.s2),
                        child: Wrap(
                          spacing: Jarak.s1,
                          runSpacing: Jarak.s1,
                          children: [
                            if (bertabrakan) const Label('Bentrok', nada: Nada.bahaya),
                            if (diLuarFase) const Label('Di luar fase', nada: Nada.bahaya),
                            if (k.berubah) const Label('Belum disimpan', nada: Nada.peringatan),
                            if (k.digeser != null) const Label('Digeser', nada: Nada.info, ikon: Icons.update),
                          ],
                        ),
                      ),
                  ],
                ),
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
    required this.bertabrakan,
    required this.diLuarFase,
    required this.kunciSel,
    required this.padaSel,
  });

  final ProgramBimbel program;
  final Fase fase;

  /// Keadaan per id pertemuan.
  final Map<String, KeadaanSel> keadaan;
  final Set<String> sorot;

  /// Id pertemuan yang selalu diberi label "Bentrok" dan "Di luar fase".
  final Set<String> bertabrakan;
  final Set<String> diLuarFase;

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
        bertabrakan: bertabrakan.contains(id),
        diLuarFase: diLuarFase.contains(id),
        padaTekan: (padaSel == null || !k.ada) ? null : () => padaSel!(id),
      ),
    );
  }

  Widget _tabel(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    const garis = BorderSide(color: Warna.garis);
    Widget kepala(String teks, {bool pertama = false}) => Padding(
      padding: const EdgeInsets.all(Jarak.s3),
      child: Semantics(header: true, child: Text(teks, style: tema.titleSmall)),
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ColoredBox(
            color: Warna.tinta50,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 11, child: kepala('Mapel')),
                  for (final k in program.kelas) Expanded(flex: 10, child: kepala('Kelas $k')),
                ],
              ),
            ),
          ),
          for (final m in program.mapel)
            DecoratedBox(
              decoration: const BoxDecoration(border: Border(top: garis)),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 11,
                      child: Padding(
                        padding: const EdgeInsets.all(Jarak.s3),
                        child: Align(alignment: Alignment.centerLeft, child: Text(m.nama, style: tema.titleSmall)),
                      ),
                    ),
                    for (final k in program.kelas)
                      Expanded(
                        flex: 10,
                        child: Padding(padding: const EdgeInsets.all(Jarak.s1), child: _sel(k, m.id)),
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
            padding: const EdgeInsets.only(bottom: Jarak.s3),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(Jarak.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Jarak.s1, 0, Jarak.s1, Jarak.s2),
                      child: Semantics(header: true, child: Text(m.nama, style: tema.titleMedium)),
                    ),
                    for (var i = 0; i < program.kelas.length; i++) ...[
                      if (i > 0) const SizedBox(height: Jarak.s2),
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
class DaftarPeringatan extends StatefulWidget {
  const DaftarPeringatan({super.key, required this.peringatan, required this.teks, required this.padaTekan, required this.sorot});

  final List<PeringatanBentrok> peringatan;
  final String Function(PeringatanBentrok) teks;
  final void Function(PeringatanBentrok) padaTekan;
  final Set<String> sorot;

  /// Baris bentrok yang tampil sebelum "Lihat semua": daftar panjang tidak mendorong grid jauh ke bawah.
  static const int maks = 3;

  @override
  State<DaftarPeringatan> createState() => _DaftarPeringatanState();
}

class _DaftarPeringatanState extends State<DaftarPeringatan> {
  bool _semua = false;

  @override
  Widget build(BuildContext context) {
    final peringatan = widget.peringatan;
    final teks = widget.teks;
    final padaTekan = widget.padaTekan;
    final sorot = widget.sorot;
    final dipotong = peringatan.length > DaftarPeringatan.maks;
    final tampil = dipotong && !_semua ? peringatan.take(DaftarPeringatan.maks) : peringatan;
    final tema = Theme.of(context).textTheme;
    const nada = Nada.peringatan;
    return Card(
      color: nada.latar,
      shape: RoundedRectangleBorder(borderRadius: Sudut.rBesar, side: BorderSide(color: nada.garis)),
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, color: nada.ikon),
                const SizedBox(width: Jarak.s2),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('Ada ${peringatan.length} jadwal yang bertabrakan', key: const Key('judul-peringatan'), style: tema.titleSmall?.copyWith(color: nada.teks)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Jarak.s1),
            Text('Ini hanya peringatan: jadwal tetap bisa disimpan. Tekan satu baris untuk menyorot selnya di grid.', style: tema.bodySmall?.copyWith(color: nada.teks)),
            const SizedBox(height: Jarak.s2),
            for (final b in tampil)
              Semantics(
                container: true,
                button: true,
                label: teks(b),
                child: InkWell(
                  key: Key('peringatan-${kunciBentrok(b)}'),
                  borderRadius: Sudut.rKecil,
                  onTap: () => padaTekan(b),
                  child: ExcludeSemantics(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.all(Jarak.s2),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(b.ids.every(sorot.contains) ? Icons.my_location : Icons.chevron_right, size: 20, color: nada.teks),
                            const SizedBox(width: Jarak.s2),
                            Expanded(child: Text(teks(b), style: tema.bodyMedium?.copyWith(color: nada.teks))),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (dipotong)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const Key('lihat-semua-bentrok'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: nada.teks),
                  onPressed: () => setState(() => _semua = !_semua),
                  child: Text(_semua ? 'Tampilkan lebih sedikit' : 'Lihat semua (${peringatan.length})'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
