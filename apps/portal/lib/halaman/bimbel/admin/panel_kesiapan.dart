import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/kesiapan_ui.dart';
import '../../../util/bimbel/sebutan_id.dart';
import '../../../widget/spanduk.dart';
import 'jadwal/kesiapan_provider.dart';

/// Membuka langkah editor [langkah] (`info`, `struktur`, `pendaftaran`, ...). [bagian] = bagian di dalam langkah itu yang
/// perlu dibuka (peran di Pendaftaran), bila ada.
typedef BukaLangkah = void Function(String langkah, {String? bagian});

/// Tinggi paling besar daftar butir. Daftar yang lebih panjang digulir di dalam panel, jadi kepala (tombol lipat) dan tombol
/// Segarkan tetap terlihat.
const double _tinggiIsiMaks = 320;

/// Panel kesiapan program di atas editor. `padaLangkah` dipanggil saat admin menekan "Buka (langkah)" atau butir berperan
/// ("Buka tab Tentor"). [langkahAktif] = langkah yang sedang dibuka di editor: grupnya diberi label "Sedang dibuka".
///
/// Kepala selalu terlihat dan bisa diketuk untuk membuka atau melipat. Terlipat bila admin belum memilih, kecuali ada
/// penghalang; pilihan admin diingat per program selama sesi ([kesiapanTerbukaProvider]). Isi dikelompokkan per langkah,
/// yang menghalangi lebih dulu.
///
/// Memanggil `kelolaProgram.kesiapan`; dimuat ulang otomatis saat program atau jadwal pertemuan berubah, sesudah aksi admin yang
/// mengubah pendaftar atau penempatan, saat panel dibuka dari terlipat (tautan Meet dipasang orang lain), dan lewat tombol
/// "Segarkan". Jenjang yang belum dipilih dan tanggal draf yang sudah lewat tidak ada di `kesiapan`, jadi portal menambahkannya
/// sendiri. Program seminar tidak punya panel: hanya peringatan jenjang bila perlu. Galat memuat hanya pesan kecil: editor tetap
/// bisa dipakai. Pemeriksaan ulang yang gagal mempertahankan hasil terakhir dan menandainya.
class PanelKesiapan extends ConsumerStatefulWidget {
  const PanelKesiapan({super.key, required this.programId, required this.padaLangkah, this.langkahAktif, this.gulirSemua = false});

  final String programId;
  final BukaLangkah padaLangkah;
  final String? langkahAktif;

  /// Kepala, butir, dan kaki digulir bersama. Untuk panel di jendela sendiri (layar pendek), yang tingginya bisa habis oleh
  /// kepala dan kakinya saja. Selain itu hanya daftar butirnya yang digulir.
  final bool gulirSemua;

  @override
  ConsumerState<PanelKesiapan> createState() => _PanelKesiapanState();
}

class _PanelKesiapanState extends ConsumerState<PanelKesiapan> {
  final ScrollController _gulir = ScrollController();

  @override
  void dispose() {
    _gulir.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.programId;
    // Tunggu program dimuat dulu: seminar tidak punya panel dan tidak perlu memanggil server.
    final program = ref.watch(programBimbelProvider(id)).value;
    if (program == null) return const SizedBox.shrink();
    return _isi(program);
  }

  /// Seminar, memuat, dan galat hanya satu kartu atau spanduk: ikut digulir bila header editor terlalu pendek (ponsel kecil
  /// dengan teks besar).
  static Widget _bisaGulir(Widget anak) => SingleChildScrollView(primary: false, child: anak);

  Widget _isi(ProgramBimbel program) {
    final id = widget.programId;
    final tanpaJenjang = [for (final p in program.peranTanpaJenjang) p.nilai];
    if (!program.bimbel) {
      if (tanpaJenjang.isEmpty) return const SizedBox.shrink();
      return _bisaGulir(
        Padding(
          padding: const EdgeInsets.only(top: Jarak.s3),
          child: Spanduk(
            key: const Key('peringatan-jenjang'),
            nada: Nada.peringatan,
            pesan: '${pesanJenjangKosong(tanpaJenjang.first)} Selama kosong, pendaftaran tertutup.',
            aksi: TextButton(
              key: const Key('perbaiki-jenjang'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => widget.padaLangkah('pendaftaran', bagian: tanpaJenjang.first),
              child: const Text('Perbaiki: Pendaftaran'),
            ),
          ),
        ),
      );
    }
    final kesiapan = ref.watch(kesiapanProgramProvider(id));
    void segarkan() => ref.invalidate(kesiapanProgramProvider(id));

    return kesiapan.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      skipError: true,
      loading: () => _bisaGulir(
        const _KartuKecil(
          ikon: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          teks: 'Memeriksa kesiapan program...',
        ),
      ),
      error: (e, _) => _bisaGulir(
        _KartuKecil(
          ikon: Icon(Icons.error_outline, color: Nada.bahaya.ikon),
          teks: 'Kesiapan program belum bisa diperiksa. ${GalatBimbel.dari(e).pesan}',
          aksi: TextButton.icon(
            key: const Key('coba-lagi-kesiapan'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: segarkan,
            icon: const Icon(Icons.refresh),
            label: const Text('Coba lagi'),
          ),
        ),
      ),
      data: (hasil) {
        final t = kesiapanLengkap(ref, program, hasil);
        final terbuka = ref.watch(kesiapanTerbukaProvider(id)) ?? t.adaBlokir;
        return _Panel(
          tampilan: t,
          program: program,
          terbuka: terbuka,
          memuatUlang: kesiapan.isLoading,
          gagalUlang: kesiapan.hasError && !kesiapan.isLoading ? GalatBimbel.dari(kesiapan.error!).pesan : null,
          padaLipat: () {
            ref.read(kesiapanTerbukaProvider(id).notifier).atur(!terbuka);
            if (!terbuka) segarkan();
          },
          padaSegarkan: segarkan,
          padaLangkah: widget.padaLangkah,
          langkahAktif: widget.langkahAktif,
          gulir: _gulir,
          gulirSemua: widget.gulirSemua,
        );
      },
    );
  }
}

class _KartuKecil extends StatelessWidget {
  const _KartuKecil({required this.ikon, required this.teks, this.aksi});

  final Widget ikon;
  final String teks;
  final Widget? aksi;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s3),
      child: Wrap(
        spacing: Jarak.s3,
        runSpacing: Jarak.s1,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ikon,
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Text(teks, key: const Key('teks-kesiapan-kecil')),
          ),
          ?aksi,
        ],
      ),
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.tampilan,
    required this.program,
    required this.terbuka,
    required this.memuatUlang,
    required this.gagalUlang,
    required this.padaLipat,
    required this.padaSegarkan,
    required this.padaLangkah,
    required this.langkahAktif,
    required this.gulir,
    required this.gulirSemua,
  });

  final TampilanKesiapan tampilan;
  final ProgramBimbel program;
  final bool terbuka;
  final bool memuatUlang;

  /// Sebab pemeriksaan ulang terakhir gagal; [tampilan] berasal dari pemeriksaan sebelumnya. Null bila berhasil.
  final String? gagalUlang;
  final VoidCallback padaLipat;
  final VoidCallback padaSegarkan;
  final BukaLangkah padaLangkah;
  final String? langkahAktif;
  final ScrollController gulir;
  final bool gulirSemua;

  /// [anak] dengan penggulung yang selalu terlihat: tanda bahwa masih ada butir di bawah tepinya.
  Widget _digulir(Widget anak, {EdgeInsets? padding}) => Scrollbar(
    controller: gulir,
    thumbVisibility: true,
    child: SingleChildScrollView(controller: gulir, padding: padding, child: anak),
  );

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final t = tampilan;
    // Status program yang sudah terbit tidak menyebut "siap terbit", supaya tidak dikira belum tayang.
    final sudahTerbit = program.terbit;
    final (ikon, nada, status) = t.siap
        ? (Icons.check_circle, Nada.sukses, sudahTerbit ? 'Tidak ada masalah' : 'Siap terbit')
        : t.adaBlokir
        ? (Icons.block, Nada.bahaya, 'Ada yang perlu diperbaiki')
        : (Icons.warning_amber_rounded, Nada.peringatan, sudahTerbit ? 'Ada peringatan' : 'Siap terbit, ada peringatan');
    final hitungan = <String>[
      if (t.jumlahBlokir > 0) '${t.jumlahBlokir} penghalang',
      if (t.jumlahPeringatan > 0) '${t.jumlahPeringatan} peringatan',
    ].join(', ');
    // Grup per langkah: yang menghalangi dulu, lalu menurut urutan langkah editor.
    final grup = [
      for (final status in [StatusLangkah.terblokir, StatusLangkah.perhatian]) ...t.langkah.where((l) => l.status == status && l.jumlah > 0),
    ];
    final ringkasan = [for (final g in grup) '${g.label} ${g.jumlah}'].join(' · ');
    const tandaGagal = 'Pemeriksaan ulang gagal';

    final kepala = Semantics(
      container: true,
      button: true,
      expanded: terbuka,
      label:
          'Kesiapan program. $status. ${hitungan.isEmpty ? 'Tidak ada butir.' : '$hitungan.'}${ringkasan.isEmpty ? '' : ' $ringkasan.'} '
          '${gagalUlang == null ? '' : '$tandaGagal. '}${terbuka ? 'Tekan untuk melipat.' : 'Tekan untuk membuka.'}',
      child: InkWell(
        key: const Key('lipat-kesiapan'),
        borderRadius: terbuka ? const BorderRadius.vertical(top: Radius.circular(Sudut.besar)) : Sudut.rBesar,
        onTap: padaLipat,
        child: ExcludeSemantics(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s2, Jarak.s2, Jarak.s2),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: nada.latar,
                      shape: BoxShape.circle,
                      border: Border.all(color: nada.garis),
                    ),
                    child: Icon(ikon, size: 16, color: nada.ikon),
                  ),
                  const SizedBox(width: Jarak.s3),
                  Expanded(
                    child: Wrap(
                      spacing: Jarak.s3,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('Kesiapan program', style: tema.titleSmall),
                        Text(
                          status,
                          key: const Key('status-kesiapan'),
                          style: tema.bodyMedium?.copyWith(color: nada.teks, fontWeight: FontWeight.w700),
                        ),
                        if (hitungan.isNotEmpty) Text(hitungan, key: const Key('hitungan-kesiapan'), style: tema.bodySmall),
                        if (ringkasan.isNotEmpty)
                          Text(
                            ringkasan,
                            key: const Key('ringkasan-kesiapan'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tema.bodySmall?.copyWith(color: Warna.teksRedup),
                          ),
                        if (gagalUlang != null)
                          Text(
                            tandaGagal,
                            style: tema.bodySmall?.copyWith(color: Nada.bahaya.teks, fontWeight: FontWeight.w700),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Jarak.s2),
                  Icon(terbuka ? Icons.expand_less : Icons.expand_more, color: Warna.teksRedup),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    const tepiIsi = EdgeInsets.fromLTRB(Jarak.s3, 0, Jarak.s3, Jarak.s2);
    final butir = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final g in grup)
          _Grup(key: Key('grup-kesiapan-${g.langkah}'), langkah: g, program: program, aktif: g.langkah == langkahAktif, padaLangkah: padaLangkah),
      ],
    );
    final isi = !terbuka || grup.isEmpty
        ? null
        : gulirSemua
        ? Padding(padding: tepiIsi, child: butir)
        : ConstrainedBox(constraints: const BoxConstraints(maxHeight: _tinggiIsiMaks), child: _digulir(butir, padding: tepiIsi));

    final keterangan = Padding(
      padding: const EdgeInsets.symmetric(vertical: Jarak.s2),
      child: gagalUlang != null
          ? Semantics(
              liveRegion: true,
              child: Text(
                'Ini hasil pemeriksaan sebelumnya. $gagalUlang',
                style: tema.bodySmall?.copyWith(color: Nada.bahaya.teks),
              ),
            )
          : t.siap
          ? Text('Semua pemeriksaan sudah terpenuhi.${sudahTerbit ? '' : ' Program siap diterbitkan.'}', key: const Key('kesiapan-siap'))
          : Text(
              sudahTerbit && t.adaBlokir ? 'Program sudah terbit.' : 'Tahap berikutnya: ${t.judulTahap}',
              style: tema.bodySmall?.copyWith(color: Warna.teksRedup),
            ),
    );
    final tombolSegarkan = TextButton.icon(
      key: const Key('segarkan-kesiapan'),
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      onPressed: memuatUlang ? null : padaSegarkan,
      icon: memuatUlang ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.refresh),
      label: Text(memuatUlang ? 'Memuat...' : 'Segarkan'),
    );
    final kaki = !terbuka
        ? null
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isi != null) const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(Jarak.s3, 0, Jarak.s1, 0),
                child: gulirSemua
                    ? Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [keterangan, tombolSegarkan])
                    : Row(children: [Expanded(child: keterangan), tombolSegarkan]),
              ),
            ],
          );

    return Card(
      key: const Key('panel-kesiapan'),
      child: LayoutBuilder(
        builder: (context, c) {
          final atasIsi = [if (terbuka) const Divider(height: 1)];
          if (gulirSemua) {
            return _digulir(Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [kepala, ...atasIsi, ?isi, ?kaki]));
          }
          // Tanpa batas tinggi (panel di dalam halaman bergulir, atau sedang disembunyikan): semua menurut tinggi aslinya.
          if (!c.hasBoundedHeight) {
            return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [kepala, ...atasIsi, ?isi, ?kaki]);
          }
          // Di header editor yang tingginya dibatasi: kepala didahulukan, lalu kaki, dan daftar butir mendapat sisanya (digulir
          // di dalam). Kepala dan kaki ikut bisa digulir bila ruangnya tidak cukup (ponsel kecil dengan teks besar), jadi tidak
          // pernah meluap.
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: c.maxHeight),
                child: SingleChildScrollView(
                  primary: false,
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [kepala, ...atasIsi]),
                ),
              ),
              if (terbuka)
                Flexible(
                  child: LayoutBuilder(
                    builder: (context, sisa) => Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (isi != null) Flexible(child: isi),
                        if (kaki != null)
                          ConstrainedBox(
                            constraints: BoxConstraints(maxHeight: sisa.maxHeight),
                            child: SingleChildScrollView(primary: false, child: kaki),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Satu langkah editor di panel: kepala grup (status, label, jumlah, tombol "Buka (langkah)") dan butirnya.
class _Grup extends StatelessWidget {
  const _Grup({super.key, required this.langkah, required this.program, required this.aktif, required this.padaLangkah});

  final LangkahTampil langkah;
  final ProgramBimbel program;

  /// Langkah ini yang sedang dibuka di editor.
  final bool aktif;
  final BukaLangkah padaLangkah;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final nada = langkah.status == StatusLangkah.terblokir ? Nada.bahaya : Nada.peringatan;
    return Padding(
      padding: const EdgeInsets.only(top: Jarak.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Jarak.s2,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(langkah.ikon, size: 18, color: nada.ikon),
                  const SizedBox(width: Jarak.s2),
                  Flexible(child: Text('${langkah.label} · ${langkah.jumlah}', style: tema.titleSmall)),
                ],
              ),
              if (aktif)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Jarak.s3, vertical: Jarak.s3),
                    child: Text(
                      'Sedang dibuka',
                      key: Key('sedang-dibuka-${langkah.langkah}'),
                      style: tema.labelLarge?.copyWith(color: Warna.teksRedup),
                    ),
                  ),
                )
              else
                TextButton(
                  key: Key('buka-langkah-${langkah.langkah}'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => padaLangkah(langkah.langkah, bagian: langkah.butir.first.bagian),
                  child: Text('Buka ${langkah.label}'),
                ),
            ],
          ),
          for (final b in langkah.butir) _Butir(butir: b, program: program, padaLangkah: padaLangkah),
        ],
      ),
    );
  }
}

/// Satu butir: baris rapat berikon. Butir Pendaftaran yang menyangkut satu peran bisa diketuk untuk membuka tab perannya.
class _Butir extends StatelessWidget {
  const _Butir({required this.butir, required this.program, required this.padaLangkah});

  final TombolPerbaiki butir;
  final ProgramBimbel program;
  final BukaLangkah padaLangkah;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final blokir = butir.blokir;
    final nada = blokir ? Nada.bahaya : Nada.peringatan;
    final bagian = butir.bagian;
    final kunci = Key('perbaiki-${butir.kode}-${butir.langkah}');
    final baris = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(blokir ? Icons.block : Icons.warning_amber_rounded, size: 16, color: nada.ikon),
        ),
        const SizedBox(width: Jarak.s2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: blokir ? 'Harus diperbaiki: ' : 'Sebaiknya diperbaiki: ',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: pesanRamah(butir.pesan, program)),
                  ],
                ),
                style: tema.bodyMedium?.copyWith(color: nada.teks),
              ),
              if (bagian != null)
                Text(
                  'Buka tab ${labelBagian(bagian)}',
                  style: tema.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary, decoration: TextDecoration.underline),
                ),
            ],
          ),
        ),
      ],
    );
    if (bagian == null) {
      return Padding(
        key: kunci,
        padding: const EdgeInsets.symmetric(vertical: Jarak.s1),
        child: baris,
      );
    }
    return MergeSemantics(
      key: kunci,
      child: Semantics(
        container: true,
        button: true,
        child: InkWell(
          borderRadius: Sudut.rSedang,
          onTap: () => padaLangkah(butir.langkah, bagian: bagian),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Jarak.s1),
              child: baris,
            ),
          ),
        ),
      ),
    );
  }
}
