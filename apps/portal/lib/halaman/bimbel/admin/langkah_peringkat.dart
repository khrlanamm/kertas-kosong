import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_presensi.dart';
import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/hasil_fungsi.dart';
import '../../../tema.dart';
import '../../../util/bimbel/peringkat.dart' show labelNama;
import '../../../widget/umum.dart';
import 'pemantauan/penyedia.dart';
import 'peringkat/baris_peringkat.dart';
import 'peringkat/dialog_koreksi.dart';
import 'peringkat/penyedia_peringkat.dart';
import 'peringkat/susunan_peringkat.dart';

/// Langkah "Peringkat" editor program: papan peringkat seluruh peserta, koreksi poin, hitung ulang, dan ekspor CSV.
/// Skor dibaca sekali (maksimal 300 peserta); segarkan dengan tombol "Segarkan".
class LangkahPeringkat extends ConsumerStatefulWidget {
  const LangkahPeringkat({super.key, required this.programId});

  final String programId;

  @override
  ConsumerState<LangkahPeringkat> createState() => _LangkahPeringkatState();
}

class _LangkahPeringkatState extends ConsumerState<LangkahPeringkat> {
  final TextEditingController _cari = TextEditingController();

  /// Null = Semua kelas.
  String? _kelas;

  /// Hitung ulang sedang berjalan.
  bool _sibuk = false;
  ({int halaman, int diperiksa})? _proses;
  HasilHitungUlang? _hasil;
  String? _galatHitung;

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  KunciPeringkat get _kunci => (programId: widget.programId, kelas: _kelas);

  void _segarkan() => ref.invalidate(peringkatAdminProvider);

  Future<void> _koreksi(Skor skor) async {
    final hasil = await tampilkanDialogKoreksi(context, programId: widget.programId, skor: skor);
    if (hasil == null || !mounted) return;
    _segarkan();
    final nama = labelNama(skor.nama);
    tampilkanPesan(
      context,
      hasil.sudah
          ? 'Koreksi ini sudah pernah diterapkan. Poin $nama sekarang ${hasil.poin}.'
          : 'Koreksi disimpan. Poin $nama sekarang ${hasil.poin}.',
    );
  }

  Future<void> _hitungUlang() async {
    if (_sibuk) return;
    final ya = await konfirmasi(
      context,
      judul: 'Hitung ulang peringkat?',
      isi:
          'Server memeriksa ulang poin semua peserta dari catatan absen, koreksi, dan abstrak, memperbaiki yang tidak cocok, '
          'dan menyegarkan nama tampil. Ini bisa memakan waktu beberapa menit; jangan tutup halaman ini.',
      ya: 'Hitung ulang',
    );
    if (!ya || !mounted) return;
    setState(() {
      _sibuk = true;
      _hasil = null;
      _galatHitung = null;
      _proses = (halaman: 0, diperiksa: 0);
    });
    var halaman = 0;
    var diperiksa = 0;
    try {
      final hasil = await ref.read(fungsiBimbelProvider).hitungUlangSkorSemua(
        widget.programId,
        saatHalaman: (h) {
          halaman++;
          diperiksa += h.diperiksa;
          if (mounted) setState(() => _proses = (halaman: halaman, diperiksa: diperiksa));
        },
      );
      if (!mounted) return;
      setState(() {
        _sibuk = false;
        _proses = null;
        _hasil = hasil;
      });
      _segarkan();
      tampilkanPesan(context, 'Selesai: ${hasil.diperiksa} peserta diperiksa, ${hasil.diperbaiki} diperbaiki.');
    } catch (e) {
      if (!mounted) return;
      final pesan = GalatBimbel.dari(e).pesan;
      setState(() {
        _sibuk = false;
        _proses = null;
        _galatHitung = 'Perhitungan berhenti setelah $diperiksa peserta diperiksa. $pesan Peserta yang sudah diperiksa tetap benar; ulangi untuk melanjutkan.';
      });
      _segarkan();
    }
  }

  Future<void> _ekspor(ProgramBimbel program, List<BarisPapan> papan) async {
    if (papan.isEmpty) {
      tampilkanPesan(context, 'Belum ada peringkat untuk diekspor.', galat: true);
      return;
    }
    await unduhCsv(context, ref, 'peringkat-${namaBerkasAman(program.judul)}.csv', csvPeringkat(papan));
  }

  // ---------------------------------------------------------------------------------------------
  // Tampilan

  Widget _bungkus(Widget isi) => ListView(children: [Lebar(maks: 900, child: isi)]);

  Widget _kepala(ProgramBimbel program, List<Skor>? skor) {
    final papan = skor == null ? const <BarisPapan>[] : susunPapan(skor);
    final perluHitung = skor != null && namaPerluHitungUlang(program.tampilNama, skor);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Peringkat peserta', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(
          'Nama ditampilkan ${program.tampilNama == TampilNama.lengkap ? 'lengkap' : 'singkat'} sesuai pengaturan program. '
          'Peserta dengan poin sama berbagi peringkat. Setelah mengganti pengaturan nama tampil di langkah Info, '
          'tekan "Hitung ulang peringkat" supaya nama di peringkat ikut berubah.',
        ),
        if (perluHitung) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Warna.stabilo.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(12)),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text('Nama di peringkat sepertinya belum sesuai pengaturan nama tampil. Perlu hitung ulang: tekan "Hitung ulang peringkat".'),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(onPressed: _sibuk ? null : _hitungUlang, icon: const Icon(Icons.calculate_outlined), label: const Text('Hitung ulang peringkat')),
            OutlinedButton.icon(
              onPressed: _sibuk || skor == null ? null : () => _ekspor(program, papan),
              icon: const Icon(Icons.download),
              label: const Text('Ekspor CSV'),
            ),
            OutlinedButton.icon(onPressed: _sibuk ? null : _segarkan, icon: const Icon(Icons.refresh), label: const Text('Segarkan')),
          ],
        ),
        if (_proses case final proses?) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: program.penghitung.peserta > 0 && proses.diperiksa > 0 ? math.min(0.98, proses.diperiksa / program.penghitung.peserta) : null,
                ),
                const SizedBox(height: 4),
                Text('Menghitung ulang: ${proses.diperiksa} peserta diperiksa (halaman ${proses.halaman}).'),
              ],
            ),
          ),
        ],
        if (_hasil case final hasil?) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.check_circle_outline, size: 20, color: Warna.benar),
                const SizedBox(width: 8),
                Expanded(child: Text('Hasil hitung ulang: ${hasil.diperiksa} peserta diperiksa, ${hasil.diperbaiki} diperbaiki.')),
              ],
            ),
          ),
        ],
        if (_galatHitung != null) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline, size: 20, color: Warna.salah),
                const SizedBox(width: 8),
                Expanded(child: Text(_galatHitung!, style: const TextStyle(color: Warna.salah))),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            ChoiceChip(
              label: const Text('Semua kelas'),
              selected: _kelas == null,
              materialTapTargetSize: MaterialTapTargetSize.padded,
              onSelected: (_) => setState(() => _kelas = null),
            ),
            for (final k in program.kelas)
              ChoiceChip(
                label: Text('Kelas $k'),
                selected: _kelas == k,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: (_) => setState(() => _kelas = k),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _cari,
          decoration: InputDecoration(
            labelText: 'Cari nama peserta',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _cari.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Hapus pencarian',
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(_cari.clear),
                  ),
          ),
          onChanged: (_) => setState(() {}),
        ),
      ],
    );
  }

  Widget _daftar(List<Skor> skor) {
    if (skor.isEmpty) {
      return const Kosong(
        ikon: Icons.leaderboard_outlined,
        judul: 'Belum ada skor',
        pesan: 'Skor muncul setelah peserta pertama absen atau mendapat koreksi poin.',
      );
    }
    final papan = susunPapan(skor);
    final tampil = saringPapan(papan, _cari.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Menampilkan ${tampil.length} dari ${papan.length} peserta.'),
        if (skor.length >= Kontrak.batasLimitDaftar300) ...[
          const SizedBox(height: 4),
          const Text('Hanya 300 peringkat teratas yang dibaca; peserta di bawahnya tidak tampil.'),
        ],
        const SizedBox(height: 8),
        if (tampil.isEmpty)
          const Kosong(ikon: Icons.search_off, judul: 'Tidak ada nama yang cocok', pesan: 'Coba kata lain, atau hapus pencarian.')
        else
          for (final b in tampil) BarisPeringkat(key: ValueKey('peringkat-${b.skor.uid}'), baris: b, padaKoreksi: _sibuk ? null : () => _koreksi(b.skor)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final program = ref.watch(programBimbelProvider(widget.programId));
    return program.when(
      loading: () => const Memuat(pesan: 'Memuat peringkat...'),
      error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(programBimbelProvider(widget.programId))),
      data: (p) {
        if (p == null) return _bungkus(const Kosong(ikon: Icons.search_off, judul: 'Program tidak ditemukan', pesan: 'Program ini mungkin sudah dihapus.'));
        final skor = ref.watch(peringkatAdminProvider(_kunci));
        return _bungkus(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _kepala(p, skor.value),
              const SizedBox(height: 16),
              skor.when(
                loading: () => const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Memuat(pesan: 'Memuat peringkat...')),
                error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: _segarkan),
                data: _daftar,
              ),
            ],
          ),
        );
      },
    );
  }
}
