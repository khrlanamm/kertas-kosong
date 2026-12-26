import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/model_kabar.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../tema.dart';
import '../../../../util/waktu.dart' show formatTanggalSingkat;
import '../../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../../widget/saringan.dart';
import '../../../../widget/umum.dart';
import '../pemantauan/penyedia.dart' show pembuatIdKabarProvider;
import 'editor_kabar.dart';
import 'susunan_kabar.dart';

/// Daftar kabar admin (draf, terbit, dan ditarik) dengan tombol buat dan editor satu kabar. Dipakai langkah Kabar editor
/// program ([programId] terisi) dan halaman kabar umum (`/admin/kabar`, [programId] null).
///
/// Daftar bisa disaring menurut status (draf, terbit, ditarik) dan, untuk kabar program, jenis (info atau formulir).
class PengelolaKabar extends ConsumerStatefulWidget {
  const PengelolaKabar({
    super.key,
    required this.programId,
    required this.kabar,
    required this.ulangi,
    required this.kepala,
    this.program,
    this.bacaSaja = false,
  });

  final String? programId;

  /// Semua kabar (dari `kabarProgramAdminProvider` atau `kabarAdminProvider`).
  final AsyncValue<List<Kabar>> kabar;
  final VoidCallback ulangi;

  /// Judul dan keterangan di atas daftar.
  final Widget kepala;
  final ProgramBimbel? program;
  final bool bacaSaja;

  @override
  ConsumerState<PengelolaKabar> createState() => _PengelolaKabarState();
}

class _PengelolaKabarState extends ConsumerState<PengelolaKabar> {
  /// Kabar yang sedang disunting: id dan data tersimpannya (null = kabar baru). Null = tampilkan daftar.
  ({String id, Kabar? kabar})? _buka;

  /// Saringan daftar; null = semua.
  StatusKabar? _status;
  JenisKabar? _jenis;

  void _bukaBaru() => setState(() => _buka = (id: ref.read(pembuatIdKabarProvider)(), kabar: null));

  Widget _bungkus(Widget isi) => ListView(children: [Lebar(maks: 900, child: isi)]);

  Widget _kartu(Kabar k) {
    final tema = Theme.of(context).textTheme;
    final mulai = k.mulai;
    final rincian = [
      k.jenis.label,
      k.labelStatus(ref.watch(sekarangMenitProvider)),
      if (mulai != null) 'Mulai ${formatTanggalSingkat(mulai)}',
      if (k.sampai case final sampai?) 'Selesai ${formatTanggalSingkat(sampai)}',
      if (!k.umum) ringkasPenerima(k, seminar: widget.program?.bimbel == false),
      if (k.berformulir) '${k.jumlahJawaban} jawaban',
      if (k.berformulir && k.formulir!.syaratSertifikat) 'Syarat sertifikat',
      if (k.popup) 'Popup',
      if (k.otomatis) 'Otomatis dari jadwal',
      if (k.penerimaan) 'Pesan penerimaan',
    ].join(' · ');
    final redup = k.status != StatusKabar.terbit;
    return Card(
      key: ValueKey('kabar-admin-${k.id}'),
      margin: const EdgeInsets.only(bottom: Jarak.s2),
      child: ListTile(
        leading: Icon(
          k.jenis == JenisKabar.formulir ? Icons.assignment_outlined : Icons.campaign_outlined,
          color: redup ? Warna.teksRedup : null,
        ),
        title: Text(k.judul.isEmpty ? 'Tanpa judul' : k.judul, style: redup ? tema.titleSmall?.copyWith(color: Warna.teksRedup) : tema.titleSmall),
        subtitle: Text(rincian),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => setState(() => _buka = (id: k.id, kabar: k)),
      ),
    );
  }

  Widget _saringan(List<Kabar> semua) {
    final sesuaiJenis = [for (final k in semua) if (_jenis == null || k.jenis == _jenis) k];
    final sesuaiStatus = [for (final k in semua) if (_status == null || k.status == _status) k];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChipSaring<StatusKabar?>(
          awalanKunci: 'saring-kabar-status',
          terpilih: _status,
          padaPilih: (v) => setState(() => _status = v),
          pilihan: [
            PilihanSaring(null, 'Semua status', jumlah: sesuaiJenis.length, kunci: 'semua'),
            for (final s in StatusKabar.values) PilihanSaring(s, s.label, jumlah: sesuaiJenis.where((k) => k.status == s).length, kunci: s.name),
          ],
        ),
        if (widget.programId != null) ...[
          const SizedBox(height: Jarak.s1),
          ChipSaring<JenisKabar?>(
            awalanKunci: 'saring-kabar-jenis',
            terpilih: _jenis,
            padaPilih: (v) => setState(() => _jenis = v),
            pilihan: [
              PilihanSaring(null, 'Semua jenis', jumlah: sesuaiStatus.length, kunci: 'semua'),
              for (final j in JenisKabar.values) PilihanSaring(j, j.label, jumlah: sesuaiStatus.where((k) => k.jenis == j).length, kunci: j.name),
            ],
          ),
        ],
        const SizedBox(height: Jarak.s3),
      ],
    );
  }

  Widget _daftar(List<Kabar> semua) {
    final tampil = [
      for (final k in semua)
        if ((_status == null || k.status == _status) && (_jenis == null || k.jenis == _jenis)) k,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.kepala,
        if (!widget.bacaSaja)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(onPressed: _bukaBaru, icon: const Icon(Icons.add), label: const Text('Buat kabar')),
          ),
        const SizedBox(height: Jarak.s4),
        if (semua.isEmpty)
          const Kosong(ikon: Icons.campaign_outlined, judul: 'Belum ada kabar', pesan: 'Kabar yang dibuat tampil di sini, terbaru di atas.')
        else ...[
          _saringan(semua),
          if (tampil.isEmpty)
            KosongSaring(
              pesan: 'Tidak ada kabar dengan filter ini.',
              padaReset: () => setState(() {
                _status = null;
                _jenis = null;
              }),
            )
          else ...[
            for (final k in tampil) _kartu(k),
            if (tampil.length < semua.length) RingkasanSaring(tampil: tampil.length, total: semua.length, satuan: 'kabar'),
          ],
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final buka = _buka;
    if (buka != null) {
      // Kabar yang tidak ada lagi di daftarnya sudah dihapus: editor diberi tahu, bukan diberi versi saat kabarnya dibuka.
      final semua = widget.kabar.value;
      final terbaru = semua == null ? buka.kabar : semua.where((k) => k.id == buka.id).firstOrNull;
      // Editor mengatur guliran sendiri: bilah aksinya menempel di atas.
      return EditorKabar(
        // Kunci hanya id: status dan jumlah jawaban yang berubah tidak boleh memasang ulang editor.
        key: ValueKey('editor-kabar-${buka.id}'),
        programId: widget.programId,
        idKabar: buka.id,
        kabar: terbaru,
        program: widget.program,
        // Pesan penerimaan (A-183) diubah dari langkah Pendaftaran; di sini hanya dibaca (termasuk tab Hasil).
        bacaSaja: widget.bacaSaja || ((terbaru ?? buka.kabar)?.penerimaan ?? false),
        padaSelesai: () => setState(() => _buka = null),
      );
    }
    return switch (widget.kabar) {
      AsyncValue(:final value?) => _bungkus(_daftar(value)),
      AsyncValue(:final error?) => PesanGalat(GalatBimbel.dari(error).pesan, ulangi: widget.ulangi),
      _ => const Memuat(pesan: 'Memuat kabar'),
    };
  }
}
