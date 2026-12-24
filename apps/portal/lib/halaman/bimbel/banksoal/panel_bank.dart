import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../data/bimbel/model_bank.dart' show StatusBank;
import '../../../tema.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart' show BarisFilter;
import '../../../widget/kotak_nomor.dart';
import '../../../widget/saringan.dart';
import 'modul_bank.dart';
import 'penyedia_bank.dart';
import 'tampilan_bank.dart';

/// Nada kotak nomor per jenis soal; sama dengan label statusnya.
Nada nadaJenis(JenisSoal j) => switch (j) {
  JenisSoal.diajukan => nadaStatusBank(StatusBank.diajukan),
  JenisSoal.perluRevisi => nadaStatusBank(StatusBank.perluRevisi),
  JenisSoal.disetujui => nadaStatusBank(StatusBank.disetujui),
  JenisSoal.draf || JenisSoal.drafTentor => nadaStatusBank(StatusBank.draf),
};

IconData ikonJenis(JenisSoal j) => switch (j) {
  JenisSoal.diajukan => ikonStatusBank(StatusBank.diajukan),
  JenisSoal.perluRevisi => ikonStatusBank(StatusBank.perluRevisi),
  JenisSoal.disetujui => ikonStatusBank(StatusBank.disetujui),
  JenisSoal.draf => ikonStatusBank(StatusBank.draf),
  JenisSoal.drafTentor => Icons.person_outline,
};

/// Kotak nomor satu soal bank.
class KotakSoalBank extends StatelessWidget {
  const KotakSoalBank(this.soal, {super.key, this.filter = const FilterBank(), this.aktif = false, this.dicentang, this.onTap});

  final SoalBernomor soal;
  final FilterBank filter;
  final bool aktif;
  final bool? dicentang;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => KotakNomor(
    nomor: soal.nomor,
    keterangan: soal.keterangan,
    nada: nadaJenis(soal.jenis),
    ikon: ikonJenis(soal.jenis),
    titik: soal.sudahDipakai,
    aktif: aktif,
    redup: !filter.cocok(soal),
    dicentang: dicentang,
    onTap: onTap,
  );
}

/// Arti ikon dan titik di kotak nomor. Hanya jenis yang ada di [susunan] yang dijelaskan.
class KeteranganBank extends StatelessWidget {
  const KeteranganBank(this.susunan, {super.key});

  final SusunanBank susunan;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Jarak.s4,
    runSpacing: 6,
    children: [
      for (final j in JenisSoal.values)
        if (susunan.jumlah(j) > 0)
          KeteranganNomor(
            teks: j.label,
            tanda: Icon(ikonJenis(j), size: 16, color: nadaJenis(j).ikon),
          ),
      const KeteranganNomor(teks: 'Sudah dipakai di tryout', tanda: TitikPakai()),
    ],
  );
}

/// Dua baris chip filter: status dan pemakaian. Hitungan tiap chip mengikuti pilihan di baris yang lain.
class ChipFilterBank extends StatelessWidget {
  const ChipFilterBank({super.key, required this.soal, required this.filter, required this.padaUbah});

  final Iterable<SoalBernomor> soal;
  final FilterBank filter;
  final ValueChanged<FilterBank> padaUbah;

  int _hitung(FilterBank f) => soal.where(f.cocok).length;

  @override
  Widget build(BuildContext context) {
    final status = ChipSaring<JenisSoal?>(
      awalanKunci: 'status',
      terpilih: filter.status,
      padaPilih: (j) => padaUbah(FilterBank(status: j, dipakai: filter.dipakai)),
      pilihan: [
        PilihanSaring(
          null,
          'Semua status',
          jumlah: _hitung(FilterBank(dipakai: filter.dipakai)),
          kunci: 'semua',
        ),
        for (final j in JenisSoal.values)
          // Draf tentor jarang ada; chipnya hanya muncul bila perlu.
          if (j != JenisSoal.drafTentor || filter.status == j || soal.any((s) => s.jenis == j))
            PilihanSaring(
              j,
              j.label,
              jumlah: _hitung(FilterBank(status: j, dipakai: filter.dipakai)),
              kunci: j.kunci,
            ),
      ],
    );
    final pakai = ChipSaring<bool?>(
      awalanKunci: 'pakai',
      terpilih: filter.dipakai,
      padaPilih: (v) => padaUbah(FilterBank(status: filter.status, dipakai: v)),
      pilihan: [
        const PilihanSaring(null, 'Semua pemakaian', kunci: 'semua'),
        PilihanSaring(
          false,
          'Belum dipakai',
          jumlah: _hitung(FilterBank(status: filter.status, dipakai: false)),
          kunci: 'belum',
        ),
        PilihanSaring(
          true,
          'Sudah dipakai',
          jumlah: _hitung(FilterBank(status: filter.status, dipakai: true)),
          kunci: 'sudah',
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth >= 600
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [status, pakai])
          // Ponsel: tiap baris digeser mendatar supaya filter tidak memakan separuh layar.
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Kunci sendiri: tanpa ini letak gulirnya tertukar dengan letak gulir halaman.
                SingleChildScrollView(key: const PageStorageKey('chip-status'), scrollDirection: Axis.horizontal, child: status),
                SingleChildScrollView(key: const PageStorageKey('chip-pakai'), scrollDirection: Axis.horizontal, child: pakai),
              ],
            ),
    );
  }
}

/// Panel nomor di halaman soal: pilih mapel, filter, lalu kisi nomor modul yang sedang dibuka. Di layar lebar menempel di kiri,
/// di ponsel tampil sebagai lembar bawah.
class PanelNomorBank extends StatefulWidget {
  const PanelNomorBank({
    super.key,
    required this.susunan,
    required this.aktif,
    required this.filter,
    required this.program,
    required this.padaPilih,
    required this.padaFilter,
    this.pengendali,
  });

  final SusunanBank susunan;
  final SoalBernomor aktif;
  final FilterBank filter;
  final List<ProgramBimbel> program;

  /// Null selama halaman menyimpan: nomor tidak bisa diketuk.
  final ValueChanged<SoalBernomor>? padaPilih;
  final ValueChanged<FilterBank> padaFilter;
  final ScrollController? pengendali;

  @override
  State<PanelNomorBank> createState() => _PanelNomorBankState();
}

class _PanelNomorBankState extends State<PanelNomorBank> {
  /// Modul yang sedang dilihat; null = modul soal yang dibuka.
  String? _mapel;
  final _kunciAktif = GlobalKey();

  @override
  void initState() {
    super.initState();
    _keNomorAktif();
  }

  @override
  void didUpdateWidget(PanelNomorBank lama) {
    super.didUpdateWidget(lama);
    if (lama.aktif.id == widget.aktif.id) return;
    // Pindah soal (tombol Berikutnya bisa melewati batas modul): panel ikut ke modul soal itu.
    _mapel = null;
    _keNomorAktif();
  }

  void _keNomorAktif() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final konteks = _kunciAktif.currentContext;
    if (konteks != null && konteks.mounted) Scrollable.ensureVisible(konteks, alignment: 0.5);
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final f = widget.filter;
    final mapel = _mapel ?? widget.aktif.butir.mapel;
    final modul = widget.susunan.modulMapel(mapel);
    final soal = modul?.soal ?? const <SoalBernomor>[];
    final cocok = soal.where(f.cocok).length;
    return ListView(
      controller: widget.pengendali,
      padding: const EdgeInsets.all(Jarak.s4),
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('panel-mapel-$mapel'),
          style: tema.textTheme.bodyLarge,
          initialValue: mapel,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Mapel'),
          items: [
            for (final m in widget.susunan.modul)
              if (m.soal.isNotEmpty)
                DropdownMenuItem(
                  value: m.mapel,
                  child: Text('${namaMapelBank(m.mapel, widget.program)} (${m.soal.length})', overflow: TextOverflow.ellipsis),
                ),
          ],
          onChanged: (v) => setState(() => _mapel = v),
        ),
        const SizedBox(height: Jarak.s3),
        BarisFilter(
          rapat: true,
          anak: [
            DropdownButtonFormField<JenisSoal?>(
              key: ValueKey('panel-status-${f.status}'),
              style: tema.textTheme.bodyLarge,
              initialValue: f.status,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Status'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Semua')),
                for (final j in JenisSoal.values)
                  if (j == f.status || widget.susunan.jumlah(j) > 0)
                    DropdownMenuItem(
                      value: j,
                      child: Text(j.label, overflow: TextOverflow.ellipsis),
                    ),
              ],
              onChanged: (v) => widget.padaFilter(FilterBank(status: v, dipakai: f.dipakai)),
            ),
            DropdownButtonFormField<bool?>(
              key: ValueKey('panel-pakai-${f.dipakai}'),
              style: tema.textTheme.bodyLarge,
              initialValue: f.dipakai,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Pemakaian'),
              items: const [
                DropdownMenuItem(value: null, child: Text('Semua')),
                DropdownMenuItem(value: false, child: Text('Belum dipakai', overflow: TextOverflow.ellipsis)),
                DropdownMenuItem(value: true, child: Text('Sudah dipakai', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => widget.padaFilter(FilterBank(status: f.status, dipakai: v)),
            ),
          ],
        ),
        const SizedBox(height: Jarak.s4),
        Text(f.kosong ? '${soal.length} soal' : '$cocok dari ${soal.length} soal cocok dengan filter', style: tema.textTheme.bodySmall),
        const SizedBox(height: Jarak.s2),
        KisiNomor(
          anak: [
            for (final s in soal)
              KeyedSubtree(
                key: s.id == widget.aktif.id ? _kunciAktif : null,
                child: KotakSoalBank(
                  s,
                  key: ValueKey('nomor-${s.id}'),
                  filter: f,
                  aktif: s.id == widget.aktif.id,
                  onTap: widget.padaPilih == null ? null : () => widget.padaPilih!(s),
                ),
              ),
          ],
        ),
        const SizedBox(height: Jarak.s4),
        KeteranganBank(widget.susunan),
      ],
    );
  }
}
