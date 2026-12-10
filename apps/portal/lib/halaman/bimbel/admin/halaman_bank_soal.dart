import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_bank.dart';
import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart' show programAdminProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/saring.dart';
import '../../../util/waktu.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/bimbel/bersama/komponen_umum.dart' show BarisFilter;
import '../../../widget/saringan.dart';
import '../../../widget/umum.dart';
import '../banksoal/dialog_salin.dart';
import '../banksoal/penyedia_bank.dart';
import '../banksoal/tampilan_bank.dart';

/// Antrean tinjau bank soal (rute /admin/bank-soal): tab Diajukan, Perlu revisi, Disetujui, Draf (draf buatan admin), dan
/// Semua, saringan mapel, pencarian teks soal dan penulis, penyalinan butir yang disetujui ke tryout, dan tombol menulis soal
/// baru oleh admin.
class HalamanBankSoalAdmin extends ConsumerStatefulWidget {
  const HalamanBankSoalAdmin({super.key});

  @override
  ConsumerState<HalamanBankSoalAdmin> createState() => _HalamanBankSoalAdminState();
}

/// Tab antrean menurut urutan tampil; status null berarti Semua. [hitung]: tab menampilkan jumlah butir. Disetujui dan Semua
/// tanpa hitungan supaya halaman tidak menambah pendengar 300 dokumen yang tidak sedang dilihat.
const List<({String label, StatusBank? status, bool hitung})> _tab = [
  (label: 'Diajukan', status: StatusBank.diajukan, hitung: true),
  (label: 'Perlu revisi', status: StatusBank.perluRevisi, hitung: true),
  (label: 'Disetujui', status: StatusBank.disetujui, hitung: false),
  (label: 'Draf', status: StatusBank.draf, hitung: true),
  (label: 'Semua', status: null, hitung: false),
];

/// Batas kueri antrean bank soal (registri `bankSoal*`).
const int _batasKueri = 300;

/// Butir yang tampil di tab [status] dari hasil kuerinya. Kueri status draf juga memuat draf tentor (milik program, belum
/// diajukan); tab Draf hanya untuk draf buatan admin.
List<SoalBank> _butirTab(StatusBank? status, List<SoalBank> hasil) => status == StatusBank.draf ? [for (final b in hasil) if (b.drafAdmin) b] : hasil;

class _HalamanBankSoalAdminState extends ConsumerState<HalamanBankSoalAdmin> {
  String? _mapel;
  final _cari = TextEditingController();

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  /// Butir disetujui yang dicentang untuk disalin (id ke butir terakhir yang terlihat).
  final Map<String, SoalBank> _terpilih = {};

  void _ubahPilihan(SoalBank b, bool pilih) => setState(() => pilih ? _terpilih[b.id] = b : _terpilih.remove(b.id));

  Future<void> _salin() async {
    final hasil = await bukaDialogSalin(context, _terpilih.values.toList());
    if (hasil != null && mounted) setState(_terpilih.clear);
  }

  List<DropdownMenuItem<String?>> _itemMapel(List<ProgramBimbel> program) {
    final id = idMapelBank(program);
    if (_mapel != null) id.add(_mapel!);
    return [
      const DropdownMenuItem<String?>(value: null, child: Text('Semua mapel')),
      for (final i in id)
        DropdownMenuItem<String?>(
          value: i,
          child: Text(namaMapelBank(i, program), overflow: TextOverflow.ellipsis),
        ),
    ];
  }

  /// Jumlah butir tab [status] (dengan saringan mapel) untuk label tab; null selama memuat atau gagal. Memakai provider yang
  /// sama dengan isi tab, jadi tidak ada kueri tambahan saat tab itu dibuka.
  String? _hitungan(StatusBank status) {
    final hasil = ref.watch(bankSoalAntreanProvider(SaringanBank(status: status, mapel: _mapel))).value;
    if (hasil == null) return null;
    final n = _butirTab(status, hasil).length;
    return hasil.length >= _batasKueri ? '$n+' : '$n';
  }

  Widget _labelTab(BuildContext context, String label, String? hitungan) {
    if (hitungan == null) return Text(label);
    final skema = Theme.of(context).colorScheme;
    // Label dan hitungan dua Text terpisah: pencari tab dengan teks label persis tetap bekerja.
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label),
        const SizedBox(width: Jarak.s2),
        DecoratedBox(
          decoration: BoxDecoration(color: skema.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            child: Text(hitungan, style: Theme.of(context).textTheme.labelSmall),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final program = ref.watch(programAdminProvider).value ?? const <ProgramBimbel>[];
    return DefaultTabController(
      length: _tab.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Bank soal'),
          actions: const [MenuAkun()],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              for (final t in _tab) Tab(child: _labelTab(context, t.label, t.hitung && t.status != null ? _hitungan(t.status!) : null)),
            ],
          ),
        ),
        body: Column(
          children: [
            Lebar(
              maks: 1100,
              padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s3, Jarak.s4, Jarak.s1),
              child: BarisFilter(
                anak: [
                  DropdownButtonFormField<String?>(
                    style: Theme.of(context).textTheme.bodyLarge,
                    key: ValueKey('mapel-${_mapel ?? ''}'),
                    initialValue: _mapel,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Mapel'),
                    items: _itemMapel(program),
                    onChanged: (v) => setState(() => _mapel = v),
                  ),
                  KolomCari(key: const ValueKey('cari-bank'), controller: _cari, label: 'Cari teks soal atau penulis', padaUbah: () => setState(() {})),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  for (final t in _tab)
                    _Antrean(
                      key: ValueKey('antrean-${t.status?.nilai ?? 'semua'}'),
                      saringan: SaringanBank(status: t.status, mapel: _mapel),
                      cari: _cari.text,
                      hapusCari: () => setState(_cari.clear),
                      program: program,
                      terpilih: _terpilih.keys.toSet(),
                      ubahPilihan: _ubahPilihan,
                    ),
                ],
              ),
            ),
          ],
        ),
        // Disembunyikan selama ada pilihan supaya tidak menumpuk dengan bilah "Salin ke tryout".
        floatingActionButton: _terpilih.isEmpty
            ? FloatingActionButton.extended(
                onPressed: () => context.push(Rute.adminBankSoalDetail('baru')),
                icon: const Icon(Icons.add),
                label: const Text('Soal baru'),
              )
            : null,
        bottomNavigationBar: _terpilih.isEmpty
            ? null
            : Material(
                color: Theme.of(context).colorScheme.surface,
                shape: const Border(top: BorderSide(color: Warna.garis)),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s3),
                    child: Wrap(
                      spacing: Jarak.s3,
                      runSpacing: Jarak.s2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text('${_terpilih.length} soal dipilih', style: Theme.of(context).textTheme.titleSmall),
                        Wrap(
                          spacing: Jarak.s2,
                          runSpacing: Jarak.s2,
                          children: [
                            TextButton(onPressed: () => setState(_terpilih.clear), child: const Text('Kosongkan')),
                            FilledButton.icon(onPressed: _salin, icon: const Icon(Icons.content_copy), label: const Text('Salin ke tryout')),
                          ],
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

class _Antrean extends ConsumerWidget {
  const _Antrean({
    super.key,
    required this.saringan,
    required this.cari,
    required this.hapusCari,
    required this.program,
    required this.terpilih,
    required this.ubahPilihan,
  });

  final SaringanBank saringan;

  /// Kata pencarian (teks soal dan nama penulis); kosong = semua.
  final String cari;
  final VoidCallback hapusCari;
  final List<ProgramBimbel> program;
  final Set<String> terpilih;
  final void Function(SoalBank, bool) ubahPilihan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(bankSoalAntreanProvider(saringan));
    return data.when(
      loading: () => const Memuat(pesan: 'Memuat soal'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(bankSoalAntreanProvider(saringan))),
      data: (hasil) {
        final daftar = _butirTab(saringan.status, hasil);
        if (daftar.isEmpty) {
          return ListView(
            children: [
              Lebar(
                maks: 1100,
                child: Kosong(
                  ikon: Icons.inbox_outlined,
                  judul: switch (saringan.status) {
                    StatusBank.diajukan => 'Tidak ada soal yang menunggu',
                    StatusBank.perluRevisi => 'Tidak ada soal yang perlu revisi',
                    StatusBank.disetujui => 'Belum ada soal yang disetujui',
                    StatusBank.draf => 'Belum ada draf',
                    _ => 'Belum ada soal',
                  },
                  pesan: saringan.mapel != null
                      ? 'Coba pilih mapel lain atau semua mapel.'
                      : saringan.status == StatusBank.draf
                      ? 'Soal baru yang kamu simpan sebagai draf muncul di sini.'
                      : 'Soal dari tentor dan admin muncul di sini.',
                ),
              ),
            ],
          );
        }
        final adaCari = cari.trim().isNotEmpty;
        final tampil = adaCari ? [for (final b in daftar) if (cocokCari([b.soal.teks, b.penulisNama], cari)) b] : daftar;
        // "Pilih yang disetujui" bekerja pada butir yang sedang tampil (sesudah pencarian).
        final bisaDipilih = [for (final b in tampil) if (b.status == StatusBank.disetujui) b];
        return ListView.builder(
          // Ruang bawah supaya baris terakhir tidak tertutup tombol "Soal baru".
          padding: const EdgeInsets.only(bottom: 96),
          itemCount: tampil.isEmpty ? 2 : tampil.length + 1,
          itemBuilder: (context, i) {
            if (i == 1 && tampil.isEmpty) {
              return Lebar(
                maks: 1100,
                child: KosongSaring(padaReset: hapusCari, pesan: 'Coba kata lain, atau hapus pencarian.'),
              );
            }
            if (i == 0) {
              return Lebar(
                maks: 1100,
                padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s1, Jarak.s4, Jarak.s2),
                child: Wrap(
                  spacing: Jarak.s2,
                  runSpacing: Jarak.s1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  // Satu anak dengan spaceBetween malah ditaruh di tengah; hitungan soal tetap rata kiri.
                  alignment: bisaDipilih.isEmpty ? WrapAlignment.start : WrapAlignment.spaceBetween,
                  children: [
                    if (adaCari)
                      RingkasanSaring(tampil: tampil.length, total: daftar.length, satuan: 'soal')
                    else
                      Text('${daftar.length} soal${hasil.length >= _batasKueri ? ' ($_batasKueri terbaru)' : ''}', style: Theme.of(context).textTheme.bodySmall),
                    if (bisaDipilih.isNotEmpty)
                      TextButton(
                        onPressed: () {
                          for (final b in bisaDipilih.take(salinMaksButir)) {
                            ubahPilihan(b, true);
                          }
                        },
                        child: Text('Pilih yang disetujui (${bisaDipilih.length > salinMaksButir ? salinMaksButir : bisaDipilih.length})'),
                      ),
                  ],
                ),
              );
            }
            final b = tampil[i - 1];
            return Lebar(
              maks: 1100,
              padding: const EdgeInsets.fromLTRB(Jarak.s4, 0, Jarak.s4, Jarak.s3),
              child: _BarisAntrean(
                butir: b,
                namaMapel: namaMapelBank(b.mapel, program),
                mapelSaring: saringan.mapel,
                dipilih: terpilih.contains(b.id),
                ruangCentang: saringan.status == null || saringan.status == StatusBank.disetujui,
                ubahPilihan: (v) => ubahPilihan(b, v),
              ),
            );
          },
        );
      },
    );
  }
}

class _BarisAntrean extends StatelessWidget {
  const _BarisAntrean({
    required this.butir,
    required this.namaMapel,
    required this.mapelSaring,
    required this.dipilih,
    required this.ruangCentang,
    required this.ubahPilihan,
  });

  final SoalBank butir;
  final String namaMapel;

  /// Saringan mapel antrean; dibawa ke halaman tinjau supaya "Setujui & berikutnya" mengikuti antrean yang sama.
  final String? mapelSaring;
  final bool dipilih;

  /// Sisakan lajur kotak centang (tab yang memuat butir disetujui).
  final bool ruangCentang;
  final ValueChanged<bool> ubahPilihan;

  String get _penulis => butir.penulisNama.trim().isEmpty ? 'Penulis tidak diketahui' : butir.penulisNama;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final bisaDipilih = butir.status == StatusBank.disetujui;
    final pakai = butir.dipakaiDi.length;
    final potongan = Text(potonganSoal(butir.soal.teks), style: tema.textTheme.bodyLarge, maxLines: 3, overflow: TextOverflow.ellipsis);
    final pemakaian = pakai == 0 ? null : Label('Dipakai di $pakai tryout', warna: Warna.tintaTua);
    final diperbarui = butir.diperbarui;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      // Butir terpilih: kotak centang, latar tinta muda, dan garis tepi tinta.
      color: dipilih ? Terpilih.latar : null,
      shape: dipilih ? Terpilih.bentuk : null,
      child: LayoutBuilder(
        builder: (context, c) {
          final lebar = c.maxWidth >= 720;
          final centang = bisaDipilih
              ? Checkbox(
                  value: dipilih,
                  semanticLabel: 'Pilih soal ${potonganSoal(butir.soal.teks, maks: 40)}',
                  onChanged: (v) => ubahPilihan(v == true),
                )
              : SizedBox(width: ruangCentang ? 48 : 0, height: 48);
          final isi = InkWell(
            onTap: () => context.push(Rute.adminBankSoalDetail(butir.id, mapel: mapelSaring)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Jarak.s3, vertical: Jarak.s3),
              child: lebar
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(flex: 5, child: potongan),
                        const SizedBox(width: Jarak.s4),
                        Expanded(
                          flex: 2,
                          child: Text(_penulis, maxLines: 2, overflow: TextOverflow.ellipsis),
                        ),
                        const SizedBox(width: Jarak.s4),
                        Expanded(
                          flex: 2,
                          child: Text('$namaMapel\n${butir.tipe.label}', maxLines: 3, overflow: TextOverflow.ellipsis, style: tema.textTheme.bodySmall),
                        ),
                        const SizedBox(width: Jarak.s4),
                        Expanded(
                          flex: 2,
                          child: Wrap(
                            spacing: Jarak.s2,
                            runSpacing: Jarak.s1,
                            children: [
                              LabelStatusBank(butir.status),
                              ?pemakaian,
                              if (diperbarui != null) Text(formatTanggalSingkat(diperbarui), style: tema.textTheme.bodySmall),
                            ],
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: Jarak.s2,
                          runSpacing: Jarak.s1,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [LabelStatusBank(butir.status), ?pemakaian, Text(namaMapel, style: tema.textTheme.labelLarge)],
                        ),
                        const SizedBox(height: Jarak.s2),
                        potongan,
                        const SizedBox(height: Jarak.s2),
                        Text(
                          '$_penulis · ${butir.tipe.label}${diperbarui == null ? '' : ' · ${formatTanggalSingkat(diperbarui)}'}',
                          style: tema.textTheme.bodySmall,
                        ),
                      ],
                    ),
            ),
          );
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Padding(padding: EdgeInsets.only(left: ruangCentang ? Jarak.s1 : 0), child: centang),
              Expanded(child: isi),
            ],
          );
        },
      ),
    );
  }
}
