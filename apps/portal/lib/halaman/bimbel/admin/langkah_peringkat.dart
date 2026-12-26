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
import '../../../util/saring.dart' show cocokCari;
import '../../../widget/saringan.dart' show KolomCari;
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'pemantauan/penyedia.dart';
import 'pendaftar/providers_pendaftar.dart' show identitasPesertaProvider;
import 'peringkat/baris_peringkat.dart';
import 'peringkat/dialog_koreksi.dart';
import 'peringkat/dialog_riwayat.dart';
import 'peringkat/penyedia_peringkat.dart';
import 'peringkat/susunan_peringkat.dart';
import 'widget_program.dart' show KepalaLangkah;

/// Langkah "Peringkat" editor program: papan peringkat seluruh peserta, riwayat dan koreksi poin, hitung ulang, dan ekspor CSV.
/// Skor dibaca sekali (maksimal 300 peserta); segarkan dengan tombol "Segarkan". Nama lengkap dan email berasal dari daftar pendaftar,
/// karena dua peserta bisa punya nama papan yang sama (A-216). Selama daftar itu belum termuat, papannya memakai nama papan. Dari
/// daftar yang sama, peserta yang belum punya skor tampil di bawah papan.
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

  void _segarkan() {
    ref.invalidate(peringkatAdminProvider);
    // Daftar pendaftar mengikuti server sendiri, kecuali setelah gagal dimuat.
    final pendaftar = pendaftarProgramProvider(widget.programId);
    if (ref.read(pendaftar).hasError) ref.invalidate(pendaftar);
  }

  Future<void> _koreksi(Skor skor) async {
    final identitas = ref.read(identitasPesertaProvider(widget.programId))[skor.uid];
    final gagal = <GalatBimbel>[];
    final hasil = await tampilkanDialogKoreksi(context, programId: widget.programId, skor: skor, identitas: identitas, padaGagal: gagal.add);
    if (!mounted) return;
    // Kiriman yang gagal bisa jadi sudah tersimpan: papannya dibaca ulang juga bila dialognya dibatalkan sesudah itu.
    if (hasil != null || gagal.isNotEmpty) _segarkan();
    if (hasil == null) return;
    final sekarang = 'Poin ${namaPeserta(skor, identitas)} sekarang ${teksPoinAdmin(hasil.poin)}.';
    tampilkanPesan(context, hasil.sudah ? 'Koreksi ini sudah pernah diterapkan. $sekarang' : 'Koreksi disimpan. $sekarang');
  }

  Future<void> _hitungUlang() async {
    if (_sibuk) return;
    final ya = await konfirmasi(
      context,
      judul: 'Hitung ulang peringkat?',
      isi:
          'Server memeriksa ulang poin semua peserta dari catatan absen, koreksi, abstrak, dan hadiah, memperbaiki yang tidak cocok, '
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

  Future<void> _ekspor(ProgramBimbel program, List<Skor> skor) async {
    final pendaftar = ref.read(pendaftarProgramProvider(program.id)).value;
    final tanpaSkor = pesertaTanpaSkor(pendaftar ?? const [], skor, kelas: _kelas);
    if (skor.isEmpty && tanpaSkor.isEmpty) {
      tampilkanPesan(context, 'Belum ada peringkat untuk diunduh.', galat: true);
      return;
    }
    final isi = csvPeringkat(susunPapan(skor), identitas: ref.read(identitasPesertaProvider(program.id)), tanpaSkor: tanpaSkor);
    final ok = await unduhCsv(context, ref, 'peringkat-${namaBerkasAman(program.judul)}.csv', isi);
    if (ok && mounted && pendaftar == null) tampilkanPesan(context, pesanNamaBelumDimuat, galat: true);
  }

  // ---------------------------------------------------------------------------------------------
  // Tampilan

  Widget _bungkus(Widget isi) => ListView(children: [Lebar(maks: 900, child: isi)]);

  Widget _kepala(ProgramBimbel program, List<Skor>? skor) {
    final perluHitung = skor != null && namaPerluHitungUlang(program.tampilNama, skor);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KepalaLangkah(
          judul: 'Peringkat peserta',
          keterangan:
              'Di papan peserta, nama ditulis ${program.tampilNama == TampilNama.lengkap ? 'lengkap' : 'singkat'} sesuai pengaturan program. '
              'Peserta dengan poin sama berbagi peringkat. Setelah mengganti pengaturan nama tampil di langkah Info, '
              'tekan "Hitung ulang peringkat" supaya nama di peringkat ikut berubah.',
        ),
        if (perluHitung) ...[
          const Spanduk(
            nada: Nada.sorot,
            ikon: Icons.info_outline,
            umumkan: true,
            pesan: 'Nama di peringkat sepertinya belum sesuai pengaturan nama tampil. Perlu hitung ulang: tekan "Hitung ulang peringkat".',
          ),
          const SizedBox(height: Jarak.s3),
        ],
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s2,
          children: [
            FilledButton.icon(onPressed: _sibuk ? null : _hitungUlang, icon: const Icon(Icons.calculate_outlined), label: const Text('Hitung ulang peringkat')),
            OutlinedButton.icon(
              onPressed: _sibuk || skor == null ? null : () => _ekspor(program, skor),
              icon: const Icon(Icons.download),
              label: const Text('Unduh CSV'),
            ),
            OutlinedButton.icon(onPressed: _sibuk ? null : _segarkan, icon: const Icon(Icons.refresh), label: const Text('Segarkan')),
          ],
        ),
        if (_proses case final proses?) ...[
          const SizedBox(height: Jarak.s3),
          Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: program.penghitung.peserta > 0 && proses.diperiksa > 0 ? math.min(0.98, proses.diperiksa / program.penghitung.peserta) : null,
                ),
                const SizedBox(height: Jarak.s1),
                Text('Menghitung ulang: ${proses.diperiksa} peserta diperiksa (halaman ${proses.halaman}).'),
              ],
            ),
          ),
        ],
        if (_hasil case final hasil?) ...[
          const SizedBox(height: Jarak.s3),
          Spanduk(
            nada: Nada.sukses,
            umumkan: true,
            pesan: 'Hasil hitung ulang: ${hasil.diperiksa} peserta diperiksa, ${hasil.diperbaiki} diperbaiki.',
          ),
        ],
        if (_galatHitung != null) ...[
          const SizedBox(height: Jarak.s3),
          Spanduk(nada: Nada.bahaya, umumkan: true, pesan: _galatHitung!),
        ],
        const SizedBox(height: Jarak.s4),
        Wrap(
          spacing: Jarak.s2,
          runSpacing: Jarak.s1,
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
        const SizedBox(height: Jarak.s3),
        KolomCari(controller: _cari, label: 'Cari nama atau email peserta', padaUbah: () => setState(() {})),
        if (ref.watch(pendaftarProgramProvider(program.id)) case AsyncValue(hasError: true, hasValue: false)) ...[
          const SizedBox(height: Jarak.s2),
          Text(
            'Nama lengkap dan email peserta belum bisa dimuat. Tekan "Segarkan" untuk mencoba lagi.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.raguTeks),
          ),
        ],
      ],
    );
  }

  Widget _daftar(ProgramBimbel program, List<Skor> skor) {
    final identitas = ref.watch(identitasPesertaProvider(widget.programId));
    final papan = susunPapan(skor);
    final tampil = saringPapan(papan, _cari.text, identitas);
    final tanpaSkor = pesertaTanpaSkor(ref.watch(pendaftarProgramProvider(widget.programId)).value ?? const [], skor, kelas: _kelas);
    final tanpaSkorTampil = [
      for (final p in tanpaSkor)
        if (cocokCari([p.nama], _cari.text, kontak: [p.email])) p,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (papan.isNotEmpty) Text('Menampilkan ${tampil.length} dari ${papan.length} peserta.'),
        if (skor.length >= Kontrak.batasLimitDaftar300) ...[
          const SizedBox(height: Jarak.s1),
          const Text('Hanya 300 peringkat teratas yang dibaca; peserta di bawahnya tidak tampil.'),
        ],
        const SizedBox(height: Jarak.s2),
        if (tampil.isEmpty && tanpaSkorTampil.isEmpty && (papan.isNotEmpty || tanpaSkor.isNotEmpty))
          const Kosong(ikon: Icons.search_off, judul: 'Tidak ada nama yang cocok', pesan: 'Coba kata lain, atau hapus pencarian.')
        else if (papan.isEmpty)
          const Kosong(
            ikon: Icons.leaderboard_outlined,
            judul: 'Belum ada peserta yang punya poin',
            pesan: 'Poin muncul setelah peserta absen, abstraknya diterima, mendapat hadiah, atau dikoreksi.',
          )
        else
          for (final b in tampil)
            BarisPeringkat(
              key: ValueKey('peringkat-${b.skor.uid}'),
              baris: b,
              identitas: identitas[b.skor.uid],
              padaRiwayat: () => tampilkanDialogRiwayat(context, program: program, skor: b.skor, identitas: identitas[b.skor.uid]),
              padaKoreksi: _sibuk ? null : () => _koreksi(b.skor),
            ),
        if (tanpaSkorTampil.isNotEmpty) ...[
          const SizedBox(height: Jarak.s4),
          Semantics(header: true, child: Text('Belum punya poin (${tanpaSkorTampil.length})', style: Theme.of(context).textTheme.titleMedium)),
          const SizedBox(height: Jarak.s1),
          const Text('Peserta diterima yang belum pernah absen dan belum mendapat poin lain.'),
          const SizedBox(height: Jarak.s2),
          for (final p in tanpaSkorTampil)
            if (Skor(uid: p.uid, nama: p.nama, kelas: p.kelas) case final skor)
              BarisTanpaPoin(
                key: ValueKey('tanpa-poin-${p.uid}'),
                skor: skor,
                identitas: identitas[p.uid],
                padaKoreksi: _sibuk ? null : () => _koreksi(skor),
              ),
        ],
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
              const SizedBox(height: Jarak.s4),
              skor.when(
                loading: () => const Padding(padding: EdgeInsets.symmetric(vertical: Jarak.s8), child: Memuat(pesan: 'Memuat peringkat...')),
                error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: _segarkan),
                data: (skor) => _daftar(p, skor),
              ),
            ],
          ),
        );
      },
    );
  }
}
