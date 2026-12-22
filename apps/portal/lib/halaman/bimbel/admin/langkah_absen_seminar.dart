import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../fasilitator/sumber_absen.dart';
import 'pemantauan/penyedia.dart' show unduhCsv;
import 'seminar/hitungan_hadir_seminar.dart';
import 'seminar/panel_hadir_seminar.dart';
import 'widget_program.dart' show KepalaLangkah;

/// Langkah "Absen" editor seminar (di antara Pendaftar dan Lanjutan): buka, tutup, dan putar ulang absen, buka layar QR,
/// statistik dan daftar hadir dengan hadir manual, dan unduh CSV. Hanya tindakan: tidak ada isian yang perlu disimpan.
/// Absen hanya bisa dibuka saat program terbit; hadir manual juga boleh saat program selesai (kontrak `hadirSeminar`).
class LangkahAbsenSeminar extends ConsumerStatefulWidget {
  const LangkahAbsenSeminar({super.key, required this.programId});

  final String programId;

  @override
  ConsumerState<LangkahAbsenSeminar> createState() => _LangkahAbsenSeminarState();
}

class _LangkahAbsenSeminarState extends ConsumerState<LangkahAbsenSeminar> {
  bool _sibuk = false;
  String? _galat;

  /// Hasil buka atau tutup yang belum tercermin di dokumen program.
  AbsenLokal? _lokal;

  SumberAbsenSeminar get _sumber => SumberAbsenSeminar(widget.programId);

  DateTime get _sekarang => ref.read(jamServerProvider).sekarang();

  Future<void> _buka({bool rotasi = false}) async {
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    try {
      final h = await _sumber.buka(ref.read(fungsiBimbelProvider), rotasi: rotasi);
      if (!mounted) return;
      setState(() => _lokal = AbsenLokal(bukaKe: h.bukaKe, terbuka: h.absenDibuka, sampai: h.absenSampai));
      final sampai = h.absenSampai;
      tampilkanPesan(
        context,
        rotasi ? 'Kode diputar ulang. Kode lama tidak berlaku lagi.' : (sampai == null ? 'Absen dibuka.' : 'Absen dibuka sampai ${formatJam(sampai)}.'),
      );
    } catch (e) {
      if (!mounted) return;
      final pesan = GalatBimbel.dari(e).pesan;
      setState(() => _galat = pesan);
      tampilkanPesan(context, pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _putarUlang() async {
    final ya = await konfirmasi(
      context,
      judul: 'Putar ulang kode?',
      isi: 'Kode yang sekarang tampil langsung mati. Peserta yang belum absen harus memindai kode yang baru. Yang sudah absen tidak terpengaruh. Batas waktu absen dihitung ulang dari sekarang.',
      ya: 'Putar ulang',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    await _buka(rotasi: true);
  }

  Future<void> _tutup(CerminAbsen c) async {
    final ya = await konfirmasi(
      context,
      judul: 'Tutup absen?',
      isi: 'Peserta tidak bisa lagi absen atau mendaftar di tempat sampai kamu membukanya kembali. Yang sudah hadir tetap tercatat.',
      ya: 'Tutup absen',
    );
    if (!ya || !mounted) return;
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    try {
      final bukaKe = keadaanAbsen(c, _lokal, _sekarang).bukaKe;
      await _sumber.tutup(ref.read(fungsiBimbelProvider));
      if (!mounted) return;
      setState(() => _lokal = AbsenLokal(bukaKe: bukaKe, terbuka: false));
      tampilkanPesan(context, 'Absen ditutup.');
    } catch (e) {
      if (!mounted) return;
      final pesan = GalatBimbel.dari(e).pesan;
      setState(() => _galat = pesan);
      tampilkanPesan(context, pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _unduh(ProgramBimbel p) async {
    final daftar = ref.read(pendaftarProgramProvider(p.id)).value;
    if (daftar == null) return;
    final ok = await unduhCsv(context, ref, namaBerkasHadirSeminar(p.judul), csvHadirSeminar(daftar));
    if (ok && mounted) tampilkanPesan(context, 'Berkas CSV diunduh (${daftar.length} baris).');
  }

  void _layarQr(ProgramBimbel p) {
    final router = GoRouter.maybeOf(context);
    if (router != null) router.push(Rute.adminProgramQr(p.id));
  }

  @override
  Widget build(BuildContext context) {
    final program = ref.watch(programBimbelProvider(widget.programId));
    return program.when(
      loading: () => const Memuat(pesan: 'Memuat program'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(programBimbelProvider(widget.programId))),
      data: (p) {
        if (p == null) return const PesanGalat('Program tidak ditemukan.');
        Widget hanyaPesan(IconData ikon, String judul, String pesan) => ListView(
          children: [
            Lebar(
              maks: 1000,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [const KepalaLangkah(), Kosong(ikon: ikon, judul: judul, pesan: pesan)],
              ),
            ),
          ],
        );
        if (p.bimbel) return hanyaPesan(Icons.info_outline, 'Hanya untuk seminar', 'Absen pertemuan bimbel dibuka fasilitator dari layar QR tiap pertemuan.');
        if (p.status == StatusProgram.draf) {
          return hanyaPesan(
            Icons.publish_outlined,
            'Terbitkan program dulu',
            'Absen seminar hanya bisa dibuka saat program sudah terbit. Terbitkan program di langkah Lanjutan, lalu kembali ke sini di hari acara.',
          );
        }
        if (!bolehUbahHadirSeminar(p)) {
          return hanyaPesan(Icons.lock_outline, 'Absen tidak tersedia', 'Program ini sedang dihapus, jadi absen dan daftar hadirnya tidak bisa dibuka lagi.');
        }
        final dimuat = ref.watch(pendaftarProgramProvider(p.id)).hasValue;
        return PanelHadirSeminar(
          program: p,
          kepala: [
            const KepalaLangkah(),
            _KartuKendali(
              program: p,
              lokal: _lokal,
              sibuk: _sibuk,
              galat: _galat,
              padaBuka: () => _buka(),
              padaTutup: _tutup,
              padaPutarUlang: _putarUlang,
              padaLayarQr: () => _layarQr(p),
            ),
            const SizedBox(height: Jarak.s4),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(onPressed: dimuat ? () => _unduh(p) : null, icon: const Icon(Icons.download), label: const Text('Unduh CSV')),
            ),
            const SizedBox(height: Jarak.s4),
          ],
        );
      },
    );
  }
}

/// Kartu kendali absen: keadaan (terbuka sampai jam berapa, ditutup, atau belum dibuka) dan tombolnya. Berdetak tiap detik
/// sendiri supaya keadaan berpindah tepat saat batas absen lewat, tanpa membangun ulang daftar hadir.
class _KartuKendali extends ConsumerWidget {
  const _KartuKendali({
    required this.program,
    required this.lokal,
    required this.sibuk,
    required this.galat,
    required this.padaBuka,
    required this.padaTutup,
    required this.padaPutarUlang,
    required this.padaLayarQr,
  });

  final ProgramBimbel program;
  final AbsenLokal? lokal;
  final bool sibuk;
  final String? galat;
  final VoidCallback padaBuka;
  final ValueChanged<CerminAbsen> padaTutup;
  final VoidCallback padaPutarUlang;
  final VoidCallback padaLayarQr;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sekarang = ref.watch(detakDetikProvider).value ?? ref.read(jamServerProvider).sekarang();
    final tema = Theme.of(context).textTheme;
    final c = CerminAbsen.seminar(program);
    final k = keadaanAbsen(c, lokal, sekarang);
    final terbit = program.terbit;
    final sampai = sampaiAbsen(c, lokal, k.bukaKe);
    final kabar = k.terbuka
        ? 'Absen dibuka${sampai == null ? '' : ' sampai ${formatJam(sampai)}'}.'
        : !terbit
        ? 'Program sudah selesai. Absen tidak bisa dibuka lagi, tetapi daftar hadir masih bisa diperbaiki dan diunduh.'
        : k.bukaKe > 0
        ? 'Absen ditutup.'
        : 'Absen belum dibuka.';
    final putar = sibuk ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : null;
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
                  Text(kabar, style: tema.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: Warna.tinta950)),
                ],
              ),
            ),
            const SizedBox(height: Jarak.s4),
            Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s2,
              children: [
                if (!k.terbuka && terbit)
                  FilledButton.icon(
                    key: const ValueKey('buka-absen'),
                    onPressed: sibuk ? null : padaBuka,
                    icon: putar ?? const Icon(Icons.lock_open_outlined),
                    label: const Text('Buka absen'),
                  ),
                if (terbit && k.terbuka)
                  FilledButton.icon(key: const ValueKey('layar-qr'), onPressed: padaLayarQr, icon: const Icon(Icons.qr_code_2), label: const Text('Buka layar QR'))
                else if (terbit)
                  OutlinedButton.icon(key: const ValueKey('layar-qr'), onPressed: padaLayarQr, icon: const Icon(Icons.qr_code_2), label: const Text('Buka layar QR')),
                if (k.terbuka && terbit)
                  OutlinedButton.icon(
                    key: const ValueKey('putar-ulang'),
                    onPressed: sibuk ? null : padaPutarUlang,
                    icon: const Icon(Icons.autorenew),
                    label: const Text('Putar ulang kode'),
                  ),
                if (k.terbuka)
                  OutlinedButton.icon(
                    key: const ValueKey('tutup-absen'),
                    onPressed: sibuk ? null : () => padaTutup(c),
                    icon: putar ?? const Icon(Icons.lock_outline),
                    label: const Text('Tutup absen'),
                  ),
              ],
            ),
            if (galat != null) ...[const SizedBox(height: Jarak.s3), Spanduk(nada: Nada.bahaya, pesan: galat!, umumkan: true)],
            if (terbit) ...[
              const SizedBox(height: Jarak.s3),
              Text(
                'Absen terbuka ${formatDurasi(Kontrak.batasAbsenSeminarMenit * 60)} sejak dibuka. Selama terbuka, orang yang belum terdaftar bisa daftar di tempat. '
                'Tampilkan layar QR di proyektor dengan mode layar bersama, dan pantau daftar di bawah dari perangkat lain.',
                style: tema.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
