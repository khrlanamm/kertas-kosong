import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/providers.dart' show penggunaProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/layar_nyala.dart' show LayarNyala, layarNyalaProvider;
import '../../../util/bimbel/suntingan_belum_disimpan.dart' show LapisanTerbuka, lapisanTerbukaProvider;
import '../../../util/waktu.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/latar.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../fasilitator/halaman_qr_absen.dart' show lebarDuaKolomQr;
import '../fasilitator/kendali_qr_absen.dart';
import '../fasilitator/panel_kode.dart';
import '../fasilitator/penyedia_fasilitator.dart';
import '../fasilitator/sumber_absen.dart';
import 'seminar/hitungan_hadir_seminar.dart';
import 'seminar/panel_hadir_seminar.dart';

/// Layar QR absen seminar untuk admin (rute `/admin/program/:id/qr`, layar penuh di luar kerangka admin): buka, tutup, dan
/// putar ulang absen; QR besar dan kode 6 digit yang berputar menurut jam server; statistik dan daftar hadir langsung dengan
/// hadir manual di sampingnya (layar lebar) atau di bawahnya (ponsel). Mode layar bersama untuk proyektor hanya menampilkan
/// QR, kode, dan angka "X dari Y hadir", tanpa nama: daftar belum hadir memuat data pendaftar.
class HalamanQrSeminar extends ConsumerStatefulWidget {
  const HalamanQrSeminar({super.key, required this.programId});

  final String programId;

  @override
  ConsumerState<HalamanQrSeminar> createState() => _HalamanQrSeminarState();
}

class _HalamanQrSeminarState extends ConsumerState<HalamanQrSeminar> with WidgetsBindingObserver, KendaliQrAbsen<HalamanQrSeminar> {
  late final LayarNyala _layar;
  late final LapisanTerbuka _lapisan;
  late final SumberAbsenSeminar _sumber = SumberAbsenSeminar(widget.programId);

  bool _bersama = false;

  /// Wake lock sudah diminta (hanya setelah akses terbukti).
  bool _layarMenyala = false;

  // Keadaan terakhir yang dihitung build, dibaca oleh pemeriksa per detik.
  ProgramBimbel? _program;
  bool _diizinkan = false;

  @override
  SumberAbsen get sumberAbsen => _sumber;

  @override
  CerminAbsen? get cerminAbsen => _program == null ? null : CerminAbsen.seminar(_program!);

  @override
  bool get kendaliDiizinkan => _diizinkan;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _layar = ref.read(layarNyalaProvider);
    _lapisan = ref.read(lapisanTerbukaProvider)
      ..pasang(this, lingkup: Rute.adminProgramQr(widget.programId), terbuka: () => _bersama && _diizinkan, tutup: _tutupBersama);
  }

  /// Keluar dari Mode layar bersama: tombol di pojoknya, atau Back peramban (Back berikutnya baru meninggalkan layar QR).
  void _tutupBersama() => setState(() => _bersama = false);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_layarMenyala) unawaited(_layar.matikan());
    _lapisan.lepas(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Kembali ke tab: jam dan rahasia mungkin sudah berubah selama tab tersembunyi.
    if (state == AppLifecycleState.resumed) periksaKode(paksa: true);
  }

  Widget _pesan(IconData ikon, String judul, String pesan) =>
      SingleChildScrollView(padding: const EdgeInsets.all(Jarak.s5), child: Kosong(ikon: ikon, judul: judul, pesan: pesan));

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<DateTime>>(detakDetikProvider, (_, _) => saatDetak());
    final pid = widget.programId;
    final admin = ref.watch(adminSayaProvider);
    final program = ref.watch(programBimbelProvider(pid));

    Widget badan;
    _diizinkan = false;
    if (admin.hasError) {
      badan = PesanGalat(GalatBimbel.dari(admin.error!).pesan, ulangi: () => ref.invalidate(penggunaProvider));
    } else if (!admin.hasValue) {
      badan = const MemuatDiam('Memeriksa akses...');
    } else if (admin.requireValue != true) {
      badan = _pesan(Icons.lock_outline, 'Hanya admin', 'Layar QR absen seminar hanya bisa dibuka oleh admin.');
    } else if (program.hasError) {
      badan = PesanGalat(GalatBimbel.dari(program.error!).pesan, ulangi: () => ref.invalidate(programBimbelProvider(pid)));
    } else if (!program.hasValue) {
      badan = const MemuatDiam('Memuat seminar...');
    } else {
      final p = program.value;
      if (p == null) {
        badan = _pesan(Icons.search_off, 'Program tidak ditemukan', 'Program ini mungkin sudah dihapus. Kembali ke daftar program.');
      } else if (p.bimbel) {
        badan = _pesan(Icons.info_outline, 'Bukan seminar', 'Layar ini hanya untuk seminar. Absen bimbel dibuka dari layar QR tiap pertemuan.');
      } else {
        _program = p;
        _diizinkan = true;
        badan = _badanUtama(context, p);
      }
    }

    if (_diizinkan) {
      if (!_layarMenyala) {
        _layarMenyala = true;
        unawaited(_layar.nyalakan());
      }
      // Pemeriksa per detik bisa datang sebelum data pertama; periksa juga setelah tiap bingkai.
      WidgetsBinding.instance.addPostFrameCallback((_) => periksaKode());
    }

    if (_bersama && _diizinkan) {
      // Mode layar bersama: latar tinta gelap supaya kartu QR putih menonjol di proyektor.
      return Scaffold(
        backgroundColor: Warna.tinta950,
        body: LatarGarisBuku(warna: Colors.white.withValues(alpha: 0.05), child: SafeArea(child: badan)),
      );
    }
    return Scaffold(
      appBar: AppBar(
        // Dibuka langsung lewat tautan atau markah: tanpa riwayat, tombol kembali membawa ke langkah Absen di editor.
        leading: context.canPop() ? null : BackButton(onPressed: () => context.go(Rute.adminProgramEditor(pid, langkah: 'absen'))),
        title: const Text('QR seminar'),
        actions: const [MenuAkun()],
      ),
      body: badan,
    );
  }

  Widget _badanUtama(BuildContext context, ProgramBimbel p) {
    final k = keadaanSekarang(CerminAbsen.seminar(p));
    return LayoutBuilder(
      builder: (context, box) {
        final lebar = box.maxWidth >= lebarDuaKolomQr;
        // Sisi QR: di layar lebar menurut tinggi (kartu QR, kode, dan angka hadir muat tanpa digulir), di ponsel menurut
        // lebar layar dikurangi jarak tepi dan bingkai kartu. Layar bersama punya rumus sendiri (panel_kode.dart), dengan ruang
        // untuk angka hadir di bawah kartu.
        final mendatar = _bersama && layarBersamaMendatar(box);
        final ukuranQr = mendatar
            ? ukuranQrMendatar(box, bawah: 70)
            : _bersama
            ? ukuranQrTegak(box, bawah: 70)
            : lebar
            ? (box.maxHeight - 300).clamp(240.0, 480.0)
            : (box.maxWidth - 2 * Jarak.s4 - lebarKartuKode(0)).clamp(180.0, 300.0);
        final kode = _bagianKode(p, k, ukuranQr, lebarKolom: mendatar ? lebarKolomKode(box, ukuranQr) : null);

        if (_bersama) {
          return Stack(
            children: [
              Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: mendatar ? Jarak.s2 : Jarak.s5),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: box.maxWidth < 600 ? const EdgeInsets.only(top: Jarak.s10) : const EdgeInsets.symmetric(horizontal: Jarak.s10),
                        child: _kepala(context, p, tengah: true),
                      ),
                      SizedBox(height: mendatar ? Jarak.s2 : Jarak.s5),
                      kode,
                      SizedBox(height: mendatar ? Jarak.s2 : Jarak.s5),
                      _HadirProyektor(programId: p.id),
                    ],
                  ),
                ),
              ),
              PositionedDirectional(
                top: Jarak.s2,
                end: Jarak.s2,
                child: IconButton(
                  onPressed: _tutupBersama,
                  icon: const Icon(Icons.close_fullscreen),
                  tooltip: 'Keluar dari mode layar bersama',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white.withValues(alpha: 0.1),
                  ).copyWith(side: sisiFokus(Colors.white)),
                ),
              ),
            ],
          );
        }

        final kontrol = _kontrol(context, p, k);
        if (lebar) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: lebarKartuKode(ukuranQr) + 2 * Jarak.s6,
                child: SingleChildScrollView(padding: const EdgeInsets.all(Jarak.s6), child: Column(children: [kode])),
              ),
              Expanded(
                child: PanelHadirSeminar(
                  program: p,
                  maks: 900,
                  padding: const EdgeInsets.fromLTRB(0, Jarak.s6, Jarak.s6, Jarak.s10),
                  kepala: [_kepala(context, p), const SizedBox(height: Jarak.s4), kontrol, const SizedBox(height: Jarak.s6)],
                ),
              ),
            ],
          );
        }
        return PanelHadirSeminar(
          program: p,
          padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s4, Jarak.s4, Jarak.s10),
          // Ponsel: tombol Buka/Tutup absen di atas QR, supaya langsung terjangkau tanpa menggulir melewati QR.
          kepala: [
            _kepala(context, p),
            const SizedBox(height: Jarak.s4),
            kontrol,
            const SizedBox(height: Jarak.s4),
            Center(child: kode),
            const SizedBox(height: Jarak.s6),
          ],
        );
      },
    );
  }

  /// Judul seminar, waktu, dan tempat. [tengah] untuk mode layar bersama (latar gelap): rata tengah dan teks terang.
  Widget _kepala(BuildContext context, ProgramBimbel p, {bool tengah = false}) {
    final tema = Theme.of(context).textTheme;
    final rata = tengah ? TextAlign.center : TextAlign.start;
    final keterangan = [if (p.waktuAcara.isNotEmpty) p.waktuAcara, if (p.tempat.isNotEmpty) p.tempat].join(' · ');
    return Column(
      crossAxisAlignment: tengah ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(p.judul.isEmpty ? 'Seminar' : p.judul, style: tema.headlineSmall?.copyWith(color: tengah ? Colors.white : null), textAlign: rata),
        ),
        if (keterangan.isNotEmpty) ...[
          const SizedBox(height: Jarak.s1),
          Text(keterangan, style: tema.bodyMedium?.copyWith(color: tengah ? Warna.tinta200 : Warna.teksRedup), textAlign: rata),
        ],
      ],
    );
  }

  Widget _bagianKode(ProgramBimbel p, ({bool terbuka, int bukaKe}) k, double ukuranQr, {double? lebarKolom}) {
    if (!k.terbuka) {
      final pernah = k.bukaKe > 0;
      final pesan = p.status == StatusProgram.draf
          ? 'Terbitkan program dulu. Absen seminar hanya bisa dibuka saat program sudah terbit.'
          : !p.terbit
          ? 'Program sudah selesai.'
          : _bersama
          ? 'Kode QR tidak tampil.'
          : 'Tekan "Buka absen" untuk menampilkan QR dan kode.';
      return SizedBox(
        width: lebarKartuKode(ukuranQr),
        child: Kosong(ikon: pernah ? Icons.lock_clock_outlined : Icons.qr_code_2, judul: pernah ? 'Absen ditutup' : 'Absen belum dibuka', pesan: pesan),
      );
    }
    return kartuKodeTerbuka(k, ukuranQr, lebarKolom: lebarKolom, denganPeringatan: _bersama);
  }

  static const _penjelasanLayarBersama =
      'Mode layar bersama hanya menampilkan QR, kode, dan jumlah yang hadir, tanpa nama peserta, jadi aman untuk proyektor. '
      'Pantau daftar hadir dari perangkat lain. Tekan F11 (di Mac: Control + Command + F) supaya browser memenuhi layar; QR ikut membesar.';

  Future<void> _jelaskanLayarBersama() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text('Mode layar bersama'),
      content: const SizedBox(width: 440, child: Text(_penjelasanLayarBersama)),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup'))],
    ),
  );

  Widget _kontrol(BuildContext context, ProgramBimbel p, ({bool terbuka, int bukaKe}) k) {
    final tema = Theme.of(context);
    final sampai = sampaiTampil(CerminAbsen.seminar(p), k);
    final bisaBuka = p.terbit && p.dataDihapus == null;
    final kabar = k.terbuka
        ? 'Absen terbuka${sampai == null ? '' : ' sampai ${formatJam(sampai)}'}.'
        : p.status == StatusProgram.draf
        ? 'Program belum terbit. Layar ini hanya untuk dilihat.'
        : p.dataDihapus != null
        ? 'Program sudah selesai. Layar ini hanya untuk dilihat.'
        : !bisaBuka
        ? 'Program sudah selesai. Absen tidak bisa dibuka lagi, tetapi daftar hadir masih bisa diperbaiki.'
        : k.bukaKe > 0
        ? 'Absen ditutup.'
        : 'Absen belum dibuka.';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Wrap(
                spacing: Jarak.s2,
                runSpacing: Jarak.s2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Label(k.terbuka ? 'Terbuka' : 'Tertutup', nada: k.terbuka ? Nada.sukses : Nada.info),
                  Text(kabar, style: tema.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: Warna.tinta950)),
                ],
              ),
            ),
            if (bisaBuka || k.terbuka) ...[
              const SizedBox(height: Jarak.s4),
              Wrap(
                spacing: Jarak.s2,
                runSpacing: Jarak.s2,
                children: [
                  if (!k.terbuka)
                    FilledButton.icon(
                      onPressed: sibukAksi ? null : bukaAbsen,
                      icon: sibukAksi
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.lock_open_outlined),
                      label: const Text('Buka absen'),
                    )
                  else ...[
                    // Tombol info menempel pada tombolnya, juga saat baris tombol terlipat.
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: FilledButton.icon(
                            onPressed: () => setState(() => _bersama = true),
                            icon: const Icon(Icons.cast_outlined),
                            label: const Text('Mode layar bersama'),
                          ),
                        ),
                        IconButton(tooltip: 'Tentang mode layar bersama', icon: const Icon(Icons.info_outline), onPressed: _jelaskanLayarBersama),
                      ],
                    ),
                    if (bisaBuka)
                      OutlinedButton.icon(onPressed: sibukAksi ? null : putarUlangKode, icon: const Icon(Icons.autorenew), label: const Text('Putar ulang kode')),
                    OutlinedButton.icon(onPressed: sibukAksi ? null : tutupAbsen, icon: const Icon(Icons.lock_outline), label: const Text('Tutup absen')),
                  ],
                ],
              ),
            ],
            if (galatAksi != null) ...[const SizedBox(height: Jarak.s3), Spanduk(nada: Nada.bahaya, pesan: galatAksi!, umumkan: true)],
            if (peringatanKode(k) case final peringatan?) ...[const SizedBox(height: Jarak.s3), peringatan],
          ],
        ),
      ),
    );
  }
}

/// Angka "X dari Y hadir" untuk proyektor: tanpa nama, langsung dari aliran pendaftar.
class _HadirProyektor extends ConsumerWidget {
  const _HadirProyektor({required this.programId});

  final String programId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final daftar = ref.watch(pendaftarProgramProvider(programId)).value;
    if (daftar == null) return const SizedBox.shrink();
    final h = hitungHadirSeminar(daftar);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Jarak.s5, vertical: Jarak.s3),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: Sudut.rPil),
      child: Text(
        '${h.hadir} dari ${h.diterima} hadir',
        key: const ValueKey('hadir-proyektor'),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: Colors.white, fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    );
  }
}
