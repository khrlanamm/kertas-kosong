import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_kabar.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../data/bimbel/providers_kabar.dart';
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../tema.dart';
import '../../../../util/bimbel/kabar.dart';
import '../../../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../../../widget/kartu_bagian.dart';
import '../../../../widget/spanduk.dart';
import '../../../../widget/umum.dart';
import '../widget_program.dart' show DaftarGalat, EditorMarkdown;
import 'hasil_kabar.dart';
import 'pembangun_formulir.dart';
import 'susunan_kabar.dart' show formulirKirim;

// Pesan penerimaan (A-183): satu kabar per peran (`penerimaan-<peran>`) yang tampil sebagai popup untuk pendaftar yang
// sudah diterima, langsung (seleksi otomatis) atau setelah diputuskan admin, dan terus muncul sampai ditanggapi. Diatur di
// langkah Pendaftaran; terbit, tarik, hapus, dan hasil memakai aksi kabar biasa.

/// Id kabar pesan penerimaan satu peran (sama dengan `idKabarPenerimaan` server).
String idKabarPenerimaan(PeranProgram peran) => 'penerimaan-${peran.nilai}';

/// Label status pesan penerimaan untuk admin.
String labelStatusPenerimaan(StatusKabar s) => switch (s) {
  StatusKabar.draf => 'Belum aktif',
  StatusKabar.terbit => 'Aktif',
  StatusKabar.ditarik => 'Dinonaktifkan',
};

/// Kartu **Pesan penerimaan** satu peran: ringkasan, Buat atau Ubah, Aktifkan atau Nonaktifkan, Lihat tanggapan, Hapus.
class KartuPesanPenerimaan extends ConsumerStatefulWidget {
  const KartuPesanPenerimaan({super.key, required this.program, required this.peran, this.bacaSaja = false});

  final ProgramBimbel program;
  final PeranProgram peran;
  final bool bacaSaja;

  @override
  ConsumerState<KartuPesanPenerimaan> createState() => _KartuPesanPenerimaanState();
}

class _KartuPesanPenerimaanState extends ConsumerState<KartuPesanPenerimaan> {
  bool _sibuk = false;

  String get _pid => widget.program.id;
  String get _id => idKabarPenerimaan(widget.peran);
  String get _nama => widget.peran.label.toLowerCase();

  Future<void> _jalankan(Future<void> Function() aksi, String berhasil) async {
    setState(() => _sibuk = true);
    try {
      await aksi();
      if (mounted) tampilkanPesan(context, berhasil);
    } catch (e) {
      if (mounted) tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _ubah(Kabar? lama) async {
    final tersimpan = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DialogPesanPenerimaan(programId: _pid, peran: widget.peran, lama: lama),
    );
    if (tersimpan == true && mounted) tampilkanPesan(context, 'Pesan penerimaan disimpan.');
  }

  Future<void> _aktifkan() => _jalankan(() => ref.read(fungsiBimbelProvider).terbitkanKabar(_pid, _id), 'Pesan penerimaan aktif.');

  Future<void> _nonaktifkan() async {
    final ya = await konfirmasi(
      context,
      judul: 'Nonaktifkan pesan penerimaan?',
      isi: 'Pesan ini tidak lagi tampil untuk $_nama yang diterima. Tanggapan yang sudah masuk tetap tersimpan.',
      ya: 'Nonaktifkan',
    );
    if (!ya) return;
    await _jalankan(() => ref.read(fungsiBimbelProvider).tarikKabar(_pid, _id), 'Pesan penerimaan dinonaktifkan.');
  }

  Future<void> _hapus() async {
    final ya = await konfirmasi(context, judul: 'Hapus pesan penerimaan?', isi: 'Pesan ini dihapus dan tidak bisa dikembalikan.', ya: 'Hapus', bahaya: true);
    if (!ya) return;
    await _jalankan(() => ref.read(fungsiBimbelProvider).hapusKabar(_pid, _id), 'Pesan penerimaan dihapus.');
  }

  Future<void> _tanggapan(Kabar k) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Tanggapan: ${k.judul}'),
      scrollable: true,
      content: SizedBox(width: 720, child: HasilKabarAdmin(programId: _pid, kabar: k)),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Tutup'))],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final semua = ref.watch(kabarProgramAdminProvider(_pid));
    final tema = Theme.of(context).textTheme;
    final aktif = !widget.bacaSaja && !_sibuk;
    final Widget isi = semua.when(
      loading: () => const Text('Memuat pesan penerimaan...'),
      error: (e, _) => Spanduk(nada: Nada.bahaya, pesan: GalatBimbel.dari(e).pesan),
      data: (daftar) {
        final k = daftar.where((x) => x.id == _id).firstOrNull;
        if (k == null) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Belum ada pesan penerimaan untuk $_nama.', style: tema.bodyMedium),
              const SizedBox(height: Jarak.s3),
              FilledButton.tonalIcon(
                key: ValueKey('buat-penerimaan-${widget.peran.nilai}'),
                onPressed: aktif ? () => _ubah(null) : null,
                icon: const Icon(Icons.add),
                label: const Text('Buat pesan penerimaan'),
              ),
            ],
          );
        }
        final f = k.formulir;
        final mode = f == null || f.konfirmasiSaja ? 'Pengumuman dengan tombol "${f?.labelKonfirmasi ?? ''}"' : 'Formulir, ${f.pertanyaan.length} pertanyaan';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s1,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Label(
                  labelStatusPenerimaan(k.status),
                  key: ValueKey('status-penerimaan-${widget.peran.nilai}'),
                  nada: k.status == StatusKabar.terbit ? Nada.sukses : Nada.peringatan,
                ),
                Text('${k.jumlahJawaban} sudah menanggapi', style: tema.bodySmall),
              ],
            ),
            const SizedBox(height: Jarak.s2),
            Text(k.judul, style: tema.titleSmall),
            Text(mode, style: tema.bodySmall?.copyWith(color: Warna.teksRedup)),
            if (k.status == StatusKabar.draf)
              const Padding(
                padding: EdgeInsets.only(top: Jarak.s2),
                child: Spanduk(nada: Nada.peringatan, pesan: 'Pesan belum tampil ke siapa pun. Tekan Aktifkan setelah isinya siap.'),
              ),
            const SizedBox(height: Jarak.s3),
            Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s2,
              children: [
                OutlinedButton.icon(
                  key: ValueKey('ubah-penerimaan-${widget.peran.nilai}'),
                  onPressed: aktif ? () => _ubah(k) : null,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Ubah'),
                ),
                if (k.status == StatusKabar.terbit)
                  // Tetap bisa sesudah program selesai: hanya ini cara menarik pesan yang masih terbaca di halaman Kabar.
                  OutlinedButton.icon(onPressed: _sibuk || widget.program.status == StatusProgram.dihapus ? null : _nonaktifkan, icon: const Icon(Icons.visibility_off_outlined), label: const Text('Nonaktifkan'))
                else
                  FilledButton.icon(
                    key: ValueKey('aktifkan-penerimaan-${widget.peran.nilai}'),
                    onPressed: aktif ? _aktifkan : null,
                    icon: const Icon(Icons.campaign_outlined),
                    label: const Text('Aktifkan'),
                  ),
                if (k.status != StatusKabar.draf)
                  TextButton.icon(onPressed: () => _tanggapan(k), icon: const Icon(Icons.fact_check_outlined), label: const Text('Lihat tanggapan')),
                if (!k.dijawab)
                  TextButton.icon(
                    onPressed: aktif ? _hapus : null,
                    style: TextButton.styleFrom(foregroundColor: Warna.salah),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Hapus'),
                  ),
              ],
            ),
          ],
        );
      },
    );
    return KartuBagian(
      key: ValueKey('kartu-penerimaan-${widget.peran.nilai}'),
      judul: 'Pesan penerimaan ${widget.peran.label.toLowerCase()}',
      ikon: Icons.mark_email_read_outlined,
      keterangan:
          'Muncul sebagai popup untuk $_nama yang diterima (langsung bila seleksi otomatis, atau setelah kamu menerimanya) dan terus muncul sampai ditanggapi. Contoh: tautan grup WhatsApp.',
      child: isi,
    );
  }
}

enum _Mode { pengumuman, formulir }

/// Editor pesan penerimaan: judul, isi Markdown, lalu Pengumuman (label tombol konfirmasi) atau Formulir (pertanyaan).
/// Setelah ada tanggapan, formulir tidak bisa kembali menjadi pengumuman dan pertanyaan lama terkunci (sama dengan kabar).
class DialogPesanPenerimaan extends ConsumerStatefulWidget {
  const DialogPesanPenerimaan({super.key, required this.programId, required this.peran, this.lama});

  final String programId;
  final PeranProgram peran;
  final Kabar? lama;

  @override
  ConsumerState<DialogPesanPenerimaan> createState() => _DialogPesanPenerimaanState();
}

class _DialogPesanPenerimaanState extends ConsumerState<DialogPesanPenerimaan> with LaporIsianDialog {
  late final TextEditingController _judul = TextEditingController(text: widget.lama?.judul ?? 'Selamat, kamu diterima');
  late final TextEditingController _isi = TextEditingController(text: widget.lama?.isi ?? '');
  late final TextEditingController _label = TextEditingController(
    text: (widget.lama?.formulir?.labelKonfirmasi.isNotEmpty ?? false) ? widget.lama!.formulir!.labelKonfirmasi : 'Sudah bergabung',
  );
  late _Mode _mode = (widget.lama?.formulir?.pertanyaan.isNotEmpty ?? false) ? _Mode.formulir : _Mode.pengumuman;
  late List<PertanyaanKabar> _pertanyaan = [...?widget.lama?.formulir?.pertanyaan];
  bool _dicoba = false;
  bool _sibuk = false;
  String? _galatKirim;

  /// Ada isian yang diubah sejak dialog dibuka.
  bool _kotor = false;

  bool get _dijawab => widget.lama?.dijawab ?? false;

  /// Banyak pertanyaan yang terkunci karena sudah ada tanggapan.
  int get _terkunci => _dijawab ? (widget.lama?.formulir?.pertanyaan.length ?? 0) : 0;

  /// Formulir yang sudah ditanggapi tidak bisa kembali menjadi pengumuman.
  bool get _pengumumanTerkunci => _dijawab && (widget.lama?.formulir?.pertanyaan.isNotEmpty ?? false);

  /// Dipanggil setiap isian berubah; [ganti] untuk yang bukan kotak teks.
  void _ubah([VoidCallback? ganti]) {
    setState(() {
      ganti?.call();
      _kotor = true;
    });
    laporIsian(true);
  }

  /// Batal dan tombol mundur: isian yang belum tersimpan ditanyakan dulu.
  Future<void> _batal() async {
    if (_kotor && !await tanyaBuangIsian()) return;
    if (mounted) tutupIsian(false);
  }

  @override
  void dispose() {
    _judul.dispose();
    _isi.dispose();
    _label.dispose();
    super.dispose();
  }

  List<String> _galat() {
    final g = <String>[];
    final judul = _judul.text.trim();
    if (judul.length < Kontrak.batasKabarJudulMin) g.add('Judul minimal ${Kontrak.batasKabarJudulMin} karakter.');
    if (judul.length > Kontrak.batasKabarJudulMaks) g.add('Judul paling banyak ${Kontrak.batasKabarJudulMaks} karakter.');
    if (_isi.text.length > Kontrak.batasKabarIsiMaks) g.add('Isi paling banyak ${Kontrak.batasKabarIsiMaks} karakter.');
    if (_mode == _Mode.pengumuman) {
      final label = _label.text.trim();
      if (label.isEmpty) g.add('Tulis label tombol konfirmasi.');
      if (label.length > Kontrak.batasKabarLabelKonfirmasiMaks) g.add('Label tombol paling banyak ${Kontrak.batasKabarLabelKonfirmasiMaks} karakter.');
    } else {
      g.addAll(galatFormulirEditor(formulirKirim(_pertanyaan)));
    }
    return g;
  }

  Future<void> _simpan() async {
    setState(() {
      _dicoba = true;
      _galatKirim = null;
    });
    if (_galat().isNotEmpty) return;
    setState(() => _sibuk = true);
    try {
      await ref.read(fungsiBimbelProvider).simpanPenerimaan(
        programId: widget.programId,
        peran: widget.peran.nilai,
        judul: _judul.text.trim(),
        isi: _isi.text,
        pertanyaan: _mode == _Mode.formulir ? formulirKirim(_pertanyaan).pertanyaan : const [],
        labelKonfirmasi: _label.text.trim(),
      );
      if (mounted) tutupIsian(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sibuk = false;
          _galatKirim = GalatBimbel.dari(e).pesan;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_kotor && !_sibuk,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_sibuk) unawaited(_batal());
    },
    child: _dialog(context),
  );

  Widget _dialog(BuildContext context) {
    final aktif = !_sibuk;
    final galat = _dicoba ? _galat() : const <String>[];
    final tema = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text('Pesan penerimaan ${widget.peran.label.toLowerCase()}'),
      scrollable: true,
      content: SizedBox(
        width: 640,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('judul-penerimaan'),
              controller: _judul,
              enabled: aktif,
              maxLength: Kontrak.batasKabarJudulMaks,
              decoration: const InputDecoration(labelText: 'Judul'),
              onChanged: (_) => _ubah(),
            ),
            const SizedBox(height: Jarak.s2),
            EditorMarkdown(
              key: const ValueKey('isi-penerimaan'),
              controller: _isi,
              label: 'Isi pesan',
              maks: Kontrak.batasKabarIsiMaks,
              aktif: aktif,
              padaUbah: _ubah,
              minBaris: 4,
            ),
            const SizedBox(height: Jarak.s4),
            Text('Cara menanggapi', style: tema.titleSmall),
            const SizedBox(height: Jarak.s2),
            SegmentedButton<_Mode>(
              key: const ValueKey('mode-penerimaan'),
              // Bersusun ke bawah di ponsel sempit atau teks besar: berdampingan, "Pengumuman" terbelah dua baris.
              direction: MediaQuery.sizeOf(context).width < 380 * MediaQuery.textScalerOf(context).scale(1) ? Axis.vertical : Axis.horizontal,
              segments: [
                ButtonSegment(value: _Mode.pengumuman, label: const Text('Pengumuman'), icon: const Icon(Icons.check_circle_outline), enabled: !_pengumumanTerkunci),
                const ButtonSegment(value: _Mode.formulir, label: Text('Formulir'), icon: Icon(Icons.assignment_outlined)),
              ],
              selected: {_mode},
              onSelectionChanged: aktif ? (v) => _ubah(() => _mode = v.single) : null,
            ),
            const SizedBox(height: Jarak.s2),
            Text(
              _mode == _Mode.pengumuman
                  ? 'Penerima cukup menekan satu tombol. Kamu bisa melihat siapa yang sudah dan belum menekannya.'
                  : 'Penerima mengisi pertanyaan, mis. konfirmasi kehadiran atau ukuran kaos.',
              style: tema.bodySmall?.copyWith(color: Warna.teksRedup),
            ),
            if (_pengumumanTerkunci)
              Text('Formulir ini sudah ditanggapi, jadi tidak bisa diubah menjadi pengumuman.', style: tema.bodySmall?.copyWith(color: Warna.teksRedup)),
            const SizedBox(height: Jarak.s3),
            if (_mode == _Mode.pengumuman)
              TextField(
                key: const ValueKey('label-penerimaan'),
                controller: _label,
                enabled: aktif,
                maxLength: Kontrak.batasKabarLabelKonfirmasiMaks,
                decoration: const InputDecoration(labelText: 'Label tombol', helperText: 'Mis. "Sudah bergabung grup"'),
                onChanged: (_) => _ubah(),
              )
            else
              PembangunFormulir(awal: _pertanyaan, terkunci: _terkunci, aktif: aktif, padaUbah: (v) => _ubah(() => _pertanyaan = v)),
            if (galat.isNotEmpty) ...[const SizedBox(height: Jarak.s3), DaftarGalat(galat)],
            if (_galatKirim != null) ...[const SizedBox(height: Jarak.s3), Spanduk(nada: Nada.bahaya, pesan: _galatKirim!, umumkan: true)],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _sibuk ? null : _batal, child: const Text('Batal')),
        FilledButton(key: const ValueKey('simpan-penerimaan'), onPressed: _sibuk ? null : _simpan, child: Text(_sibuk ? 'Menyimpan' : 'Simpan')),
      ],
    );
  }
}
