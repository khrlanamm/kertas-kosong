import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart' show programAdminProvider;
import '../../../data/model.dart' show Ujian;
import '../../../data/providers.dart' show semuaUjianProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/saring.dart';
import '../../../util/waktu.dart';
import '../../../widget/bilah_aksi.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/kotak_nomor.dart';
import '../../../widget/saringan.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../banksoal/dialog_salin.dart';
import '../banksoal/modul_bank.dart';
import '../banksoal/panel_bank.dart';
import '../banksoal/penyedia_bank.dart';
import '../banksoal/tampilan_bank.dart';

/// Bank soal admin (rute /admin/bank-soal, A-188). Tanpa [mapel]: satu kartu modul per mapel berisi kisi nomor semua soal,
/// termasuk draf. Dengan [mapel] (query): daftar soal mapel itu, tempat mencentang soal untuk disalin ke tryout. Filter
/// meredupkan nomor yang tidak cocok; pencarian menggantinya dengan daftar hasil.
///
/// Kedua tampilan memakai State yang sama, jadi filter dan pilihan centang tetap saat berpindah mapel.
class HalamanBankSoalAdmin extends ConsumerStatefulWidget {
  const HalamanBankSoalAdmin({super.key, this.mapel});

  final String? mapel;

  @override
  ConsumerState<HalamanBankSoalAdmin> createState() => _HalamanBankSoalAdminState();
}

const double _lebarMaks = 1200;

class _HalamanBankSoalAdminState extends ConsumerState<HalamanBankSoalAdmin> {
  final _cari = TextEditingController();
  FilterBank _filter = const FilterBank();

  /// Id soal yang dicentang untuk disalin.
  final Set<String> _terpilih = {};

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  void _buka(String id) => context.push(Rute.adminBankSoalDetail(id, status: _filter.status?.kunci, pakai: _filter.kunciPakai));

  Future<void> _salin(List<SoalBernomor> soal) async {
    final hasil = await bukaDialogSalin(context, soal);
    if (hasil != null && mounted) setState(_terpilih.clear);
  }

  void _hapusFilter() => setState(() {
    _cari.clear();
    _filter = const FilterBank();
  });

  /// Kepala halaman: pencarian dan chip filter untuk [lingkup] (semua soal atau satu mapel).
  Widget _kepala(List<SoalBernomor> lingkup, {required bool terpotong}) => Lebar(
    maks: _lebarMaks,
    padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s4, Jarak.s4, Jarak.s2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KolomCari(key: const ValueKey('cari-bank'), controller: _cari, label: 'Cari teks soal atau penulis', padaUbah: () => setState(() {})),
        const SizedBox(height: Jarak.s2),
        ChipFilterBank(soal: lingkup, filter: _filter, padaUbah: (f) => setState(() => _filter = f)),
        if (terpotong) ...[
          const SizedBox(height: Jarak.s2),
          const Spanduk(
            nada: Nada.peringatan,
            pesan:
                'Bank soal melewati ${Kontrak.batasLimitBankSoal} soal. Nomor dan jumlah di sini hanya menghitung '
                '${Kontrak.batasLimitBankSoal} soal yang terakhir diubah.',
          ),
        ],
      ],
    ),
  );

  List<Widget> _kartuModul(SusunanBank susunan, List<ProgramBimbel> program) => [
    SliverToBoxAdapter(
      child: Lebar(
        maks: _lebarMaks,
        padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s1, Jarak.s4, Jarak.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _filter.kosong
                  ? '${susunan.semua.length} soal · ${susunan.terpakai} sudah dipakai di tryout'
                  : '${susunan.semua.where(_filter.cocok).length} dari ${susunan.semua.length} soal cocok dengan filter',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: Jarak.s2),
            KeteranganBank(susunan),
          ],
        ),
      ),
    ),
    SliverToBoxAdapter(
      child: Lebar(
        maks: _lebarMaks,
        padding: const EdgeInsets.symmetric(horizontal: Jarak.s4),
        child: LayoutBuilder(
          builder: (context, c) {
            final kartu = [
              for (final m in susunan.modul)
                Padding(
                  padding: const EdgeInsets.only(bottom: Jarak.s4),
                  child: _KartuModul(
                    modul: m,
                    nama: namaMapelBank(m.mapel, program),
                    filter: _filter,
                    padaBuka: (s) => _buka(s.id),
                    padaDaftar: () => context.go(Rute.adminBankSoalMapel(m.mapel)),
                  ),
                ),
            ];
            if (c.maxWidth < 860) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: kartu);
            // Dua kolom, dibagi bergantian: urutan mapel terbaca kiri ke kanan walau tinggi kartu berbeda.
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final sisi in [0, 1]) ...[
                  if (sisi == 1) const SizedBox(width: Jarak.s4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, k) in kartu.indexed)
                          if (i % 2 == sisi) k,
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    ),
  ];

  List<Widget> _daftar(List<SoalBernomor> lingkup, List<ProgramBimbel> program, {required bool perMapel}) {
    final adaCari = _cari.text.trim().isNotEmpty;
    final tampil = [
      for (final s in lingkup)
        if (_filter.cocok(s) && (!adaCari || cocokCari([s.butir.soal.teks, s.butir.penulisNama], _cari.text))) s,
    ];
    if (lingkup.isEmpty) {
      return [
        const SliverToBoxAdapter(
          child: Lebar(
            maks: _lebarMaks,
            child: Kosong(ikon: Icons.inbox_outlined, judul: 'Belum ada soal', pesan: 'Tekan "Soal baru" untuk menulis soal mapel ini.'),
          ),
        ),
      ];
    }
    if (tampil.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Lebar(
            maks: _lebarMaks,
            child: KosongSaring(padaReset: _hapusFilter, pesan: 'Coba kata lain, atau hapus pencarian dan filter.'),
          ),
        ),
      ];
    }
    final judulUjian = {for (final u in ref.watch(semuaUjianProvider).value ?? const <Ujian>[]) u.id: u.judul};
    // "Pilih yang disetujui" bekerja pada soal yang sedang tampil (sesudah filter dan pencarian).
    final bisaDipilih = [
      for (final s in tampil)
        if (s.jenis == JenisSoal.disetujui) s.id,
    ];
    return [
      SliverToBoxAdapter(
        child: Lebar(
          maks: _lebarMaks,
          padding: const EdgeInsets.fromLTRB(Jarak.s4, 0, Jarak.s4, Jarak.s2),
          child: SizedBox(
            // Selebar isi: tanpa ini Lebar menaruh barisnya di tengah.
            width: double.infinity,
            child: Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s1,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: bisaDipilih.isEmpty ? WrapAlignment.start : WrapAlignment.spaceBetween,
              children: [
                if (tampil.length == lingkup.length)
                  Text('${lingkup.length} soal', style: Theme.of(context).textTheme.bodySmall)
                else
                  RingkasanSaring(tampil: tampil.length, total: lingkup.length, satuan: 'soal'),
                if (bisaDipilih.isNotEmpty)
                  TextButton(
                    onPressed: () => setState(() => _terpilih.addAll(bisaDipilih)),
                    child: Text('Pilih yang disetujui (${bisaDipilih.length})'),
                  ),
              ],
            ),
          ),
        ),
      ),
      SliverList.builder(
        itemCount: tampil.length,
        itemBuilder: (context, i) {
          final s = tampil[i];
          return Lebar(
            maks: _lebarMaks,
            padding: const EdgeInsets.fromLTRB(Jarak.s4, 0, Jarak.s4, Jarak.s3),
            child: _BarisSoal(
              key: ValueKey('baris-${s.id}'),
              soal: s,
              namaMapel: perMapel ? null : namaMapelBank(s.butir.mapel, program),
              judulUjian: judulUjian,
              dipilih: _terpilih.contains(s.id),
              padaBuka: () => _buka(s.id),
              padaPilih: (v) => setState(() => v ? _terpilih.add(s.id) : _terpilih.remove(s.id)),
            ),
          );
        },
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final program = ref.watch(programAdminProvider).value ?? const <ProgramBimbel>[];
    final data = ref.watch(susunanBankProvider);
    final mapel = widget.mapel;
    // Soal yang statusnya berubah atau terhapus sesudah dicentang keluar dari pilihan, dan tidak tercentang lagi sendiri bila
    // kelak disetujui kembali.
    ref.listen(susunanBankProvider, (_, baru) {
      final semua = baru.value?.semua;
      if (semua == null || _terpilih.isEmpty) return;
      final layak = {
        for (final s in semua)
          if (s.jenis == JenisSoal.disetujui) s.id,
      };
      if (!layak.containsAll(_terpilih)) setState(() => _terpilih.retainAll(layak));
    });
    final dipilih = [
      for (final s in data.value?.semua ?? const <SoalBernomor>[])
        if (_terpilih.contains(s.id) && s.jenis == JenisSoal.disetujui) s,
    ];
    return Scaffold(
      appBar: AppBar(
        leading: mapel == null ? null : BackButton(onPressed: () => context.go(Rute.adminBankSoal)),
        title: Text(mapel == null ? 'Bank soal' : namaMapelBank(mapel, program)),
        actions: const [MenuAkun()],
      ),
      body: data.when(
        loading: () => const Memuat(pesan: 'Memuat soal'),
        error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(bankSoalSemuaProvider)),
        data: (susunan) {
          final lingkup = mapel == null ? susunan.semua : susunan.modulMapel(mapel)?.soal ?? const <SoalBernomor>[];
          final kartu = mapel == null && _cari.text.trim().isEmpty;
          return CustomScrollView(
            // Letak gulir kartu modul dan daftar tiap mapel diingat sendiri-sendiri.
            key: PageStorageKey('bank-${mapel ?? 'modul'}'),
            slivers: [
              SliverToBoxAdapter(child: _kepala(lingkup, terpotong: susunan.terpotong)),
              ...kartu ? _kartuModul(susunan, program) : _daftar(lingkup, program, perMapel: mapel != null),
              // Ruang bawah supaya baris terakhir tidak tertutup tombol "Soal baru".
              const SliverToBoxAdapter(child: SizedBox(height: 88)),
            ],
          );
        },
      ),
      // Disembunyikan selama ada pilihan supaya tidak menumpuk dengan bilah "Salin ke tryout".
      floatingActionButton: dipilih.isEmpty
          ? FloatingActionButton.extended(
              onPressed: () => context.push(Rute.adminBankSoalDetail('baru', mapel: mapel)),
              icon: const Icon(Icons.add),
              label: const Text('Soal baru'),
            )
          : null,
      bottomNavigationBar: dipilih.isEmpty
          ? null
          : BilahAksi(
              keterangan: Text('${dipilih.length} soal dipilih', style: Theme.of(context).textTheme.titleSmall),
              aksi: [
                TextButton(onPressed: () => setState(_terpilih.clear), child: const Text('Kosongkan')),
                FilledButton.icon(onPressed: () => _salin(dipilih), icon: const Icon(Icons.content_copy), label: const Text('Salin ke tryout')),
              ],
            ),
    );
  }
}

/// Kartu modul satu mapel: nama, jumlah per status, dan kisi nomor semua soalnya.
class _KartuModul extends StatelessWidget {
  const _KartuModul({required this.modul, required this.nama, required this.filter, required this.padaBuka, required this.padaDaftar});

  final ModulBank modul;
  final String nama;
  final FilterBank filter;
  final ValueChanged<SoalBernomor> padaBuka;
  final VoidCallback padaDaftar;

  String get _ringkasan {
    if (modul.soal.isEmpty) return 'Belum ada soal';
    return [
      '${modul.soal.length} soal',
      for (final j in JenisSoal.values)
        if (modul.jumlah(j) > 0) '${modul.jumlah(j)} ${j.label.toLowerCase()}',
      if (modul.terpakai > 0) '${modul.terpakai} sudah dipakai',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final total = modul.soal.length;
    return Card(
      key: ValueKey('modul-${modul.mapel}'),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            button: true,
            child: InkWell(
              onTap: padaDaftar,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s4, Jarak.s3, Jarak.s3),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(nama, style: tema.textTheme.titleMedium),
                          const SizedBox(height: 2),
                          Text(_ringkasan, style: tema.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    const SizedBox(width: Jarak.s2),
                    Text('Daftar', style: tema.textTheme.labelLarge?.copyWith(color: Warna.tinta700)),
                    const ExcludeSemantics(child: Icon(Icons.chevron_right, color: Warna.tinta700)),
                  ],
                ),
              ),
            ),
          ),
          if (total > 0) ...[
            // Bagian yang sudah disetujui; angkanya ada di ringkasan.
            ExcludeSemantics(
              child: LinearProgressIndicator(
                value: modul.jumlah(JenisSoal.disetujui) / total,
                minHeight: 4,
                color: Warna.benar,
                backgroundColor: Warna.garis,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(Jarak.s4),
              child: KisiNomor(
                anak: [for (final s in modul.soal) KotakSoalBank(s, key: ValueKey('nomor-${s.id}'), filter: filter, onTap: () => padaBuka(s))],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Satu soal di daftar mapel atau hasil pencarian.
class _BarisSoal extends StatelessWidget {
  const _BarisSoal({
    super.key,
    required this.soal,
    required this.namaMapel,
    required this.judulUjian,
    required this.dipilih,
    required this.padaBuka,
    required this.padaPilih,
  });

  final SoalBernomor soal;

  /// Null di daftar satu mapel: namanya sudah ada di judul halaman.
  final String? namaMapel;
  final Map<String, String> judulUjian;
  final bool dipilih;
  final VoidCallback padaBuka;
  final ValueChanged<bool> padaPilih;

  /// Tryout yang memakai soal ini: judulnya bila sedikit, jumlahnya bila banyak.
  String? get _pemakaian {
    final id = {for (final p in soal.dipakai) p.ujianId};
    if (id.isEmpty) return null;
    final judul = [for (final i in id) ?judulUjian[i]];
    return judul.length == id.length && id.length <= 2 ? 'Dipakai di ${judul.join(' dan ')}' : 'Dipakai di ${id.length} tryout';
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final b = soal.butir;
    final penulis = b.penulisNama.trim().isEmpty ? 'Penulis tidak diketahui' : b.penulisNama;
    final pemakaian = _pemakaian;
    return Card(
      clipBehavior: Clip.antiAlias,
      // Soal terpilih: kotak centang, latar tinta muda, dan garis tepi tinta.
      color: dipilih ? Terpilih.latar : null,
      shape: dipilih ? Terpilih.bentuk : null,
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: Jarak.s1),
            child: soal.jenis == JenisSoal.disetujui
                ? Checkbox(value: dipilih, semanticLabel: 'Pilih soal ${soal.nomor}', onChanged: (v) => padaPilih(v == true))
                : const SizedBox.square(dimension: 48),
          ),
          Expanded(
            child: MergeSemantics(
              child: Semantics(
                container: true,
                button: true,
                child: InkWell(
                  onTap: padaBuka,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Jarak.s1, Jarak.s3, Jarak.s4, Jarak.s3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        KotakSoalBank(soal),
                        const SizedBox(width: Jarak.s3),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(potonganSoal(b.soal.teks, maks: 260), style: tema.textTheme.bodyLarge, maxLines: 3, overflow: TextOverflow.ellipsis),
                              const SizedBox(height: Jarak.s2),
                              Wrap(
                                spacing: Jarak.s2,
                                runSpacing: Jarak.s1,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Label(soal.jenis.label, nada: nadaJenis(soal.jenis), ikon: ikonJenis(soal.jenis)),
                                  if (pemakaian != null) Label(pemakaian, warna: Warna.tintaTua),
                                  if (namaMapel != null) Text(namaMapel!, style: tema.textTheme.labelLarge),
                                  Text(
                                    '$penulis · ${b.tipe.label}${b.diperbarui == null ? '' : ' · ${formatTanggalSingkat(b.diperbarui!)}'}',
                                    style: tema.textTheme.bodySmall,
                                  ),
                                ],
                              ),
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
        ],
      ),
    );
  }
}
