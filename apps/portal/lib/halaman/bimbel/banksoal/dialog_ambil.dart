import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart' show programAdminProvider;
import '../../../data/model.dart' show Subtes, Ujian;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../widget/kotak_nomor.dart';
import '../../../widget/umum.dart';
import 'dialog_salin.dart';
import 'modul_bank.dart';
import 'panel_bank.dart';
import 'penyedia_bank.dart';
import 'tampilan_bank.dart';

/// "Ambil dari bank soal" di tab Subtes & soal: pilih nomor soal yang sudah disetujui, lalu salin ke [subtes] lewat dialog
/// salin yang sama dengan bank soal.
Future<void> bukaAmbilBank(BuildContext context, {required Ujian ujian, required Subtes subtes}) async {
  // Tab soal berganti susunan saat jendela melebar atau layar diputar, dan [context] pembukanya ikut dilepas. Navigator tetap ada.
  final navigator = Navigator.of(context, rootNavigator: true);
  final soal = await showDialog<List<SoalBernomor>>(
    context: context,
    builder: (_) => _DialogAmbil(ujian: ujian, subtes: subtes),
  );
  if (soal == null || soal.isEmpty || !navigator.mounted) return;
  await bukaDialogSalin(navigator.context, soal, tujuan: (ujian: ujian, subtes: subtes));
}

class _DialogAmbil extends ConsumerStatefulWidget {
  const _DialogAmbil({required this.ujian, required this.subtes});

  final Ujian ujian;
  final Subtes subtes;

  @override
  ConsumerState<_DialogAmbil> createState() => _DialogAmbilState();
}

class _DialogAmbilState extends ConsumerState<_DialogAmbil> {
  String? _mapel;
  bool _hanyaBelum = true;
  final Set<String> _terpilih = {};

  /// Soal yang terakhir diketuk, untuk pratinjau.
  String? _lihat;

  /// Tryout lain yang mencatat pernah memakai [s]. Catatan untuk tryout ini sendiri diabaikan: isinya dibaca langsung.
  int _dipakaiLain(SoalBernomor s) => s.dipakai.where((p) => p.ujianId != widget.ujian.id).length;

  /// Mapel awal: yang subtesnya sama dengan subtes tujuan, selain itu mapel pertama yang punya soal disetujui.
  String? _mapelAwal(SusunanBank susunan, List<ProgramBimbel> program) {
    final berisi = [
      for (final m in susunan.modul)
        if (m.jumlah(JenisSoal.disetujui) > 0) m.mapel,
    ];
    final satu = Ujian(id: '', judul: '', terbit: false, buka: widget.ujian.buka, tutup: widget.ujian.tutup, subtes: [widget.subtes]);
    return berisi.where((m) => subtesUntukMapel(satu, m, namaMapelBank(m, program)) != null).firstOrNull ?? berisi.firstOrNull;
  }

  Widget _pratinjau(ModulBank modul, SoalBernomor s) {
    final tema = Theme.of(context).textTheme;
    final kelompok = s.butir.kelompok;
    final sebacaan = kelompok.isEmpty
        ? const <int>[]
        : [
            for (final x in modul.soal)
              if (x.id != s.id && x.butir.kelompok == kelompok && x.butir.stimulus?.teks == s.butir.stimulus?.teks) x.nomor,
          ];
    return Card(
      color: Warna.tinta50,
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Nomor ${s.nomor} · ${s.butir.tipe.label}', style: tema.titleSmall),
            const SizedBox(height: Jarak.s1),
            Text(potonganSoal(s.butir.soal.teks, maks: 300), style: tema.bodyMedium),
            if (sebacaan.isNotEmpty) ...[
              const SizedBox(height: Jarak.s1),
              Text('Satu bacaan dengan nomor ${sebacaan.join(', ')}.', style: tema.bodySmall),
            ],
            if (_dipakaiLain(s) case final n when n > 0) ...[
              const SizedBox(height: Jarak.s1),
              Text('Sudah dipakai di $n tryout lain.', style: tema.bodySmall),
            ],
          ],
        ),
      ),
    );
  }

  Widget _isi(SusunanBank susunan, List<ProgramBimbel> program, bool Function(SoalBernomor) sudahDiSini) {
    final tema = Theme.of(context).textTheme;
    final mapel = _mapel ?? _mapelAwal(susunan, program);
    final modul = mapel == null ? null : susunan.modulMapel(mapel);
    if (modul == null) return const Text('Belum ada soal yang disetujui di bank soal.');
    final disetujui = [
      for (final s in modul.soal)
        if (s.jenis == JenisSoal.disetujui) s,
    ];
    final tampil = [
      for (final s in disetujui)
        if (!sudahDiSini(s) && (!_hanyaBelum || _dipakaiLain(s) == 0 || _terpilih.contains(s.id))) s,
    ];
    final diSini = disetujui.where(sudahDiSini).length;
    final lihat = tampil.where((s) => s.id == _lihat).firstOrNull;
    final kini = widget.ujian.jumlahSoal[widget.subtes.id] ?? 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${widget.subtes.nama} berisi $kini${widget.subtes.targetSoal > 0 ? ' dari target ${widget.subtes.targetSoal}' : ''} soal.',
          style: tema.bodyMedium,
        ),
        const SizedBox(height: Jarak.s4),
        DropdownButtonFormField<String>(
          key: const ValueKey('ambil-mapel'),
          style: tema.bodyLarge,
          initialValue: mapel,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Mapel di bank soal'),
          items: [
            for (final m in susunan.modul)
              if (m.jumlah(JenisSoal.disetujui) > 0)
                DropdownMenuItem(
                  value: m.mapel,
                  child: Text('${namaMapelBank(m.mapel, program)} (${m.jumlah(JenisSoal.disetujui)} disetujui)', overflow: TextOverflow.ellipsis),
                ),
          ],
          onChanged: (v) => setState(() => _mapel = v),
        ),
        const SizedBox(height: Jarak.s2),
        Wrap(
          spacing: Jarak.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilterChip(label: const Text('Belum dipakai'), selected: _hanyaBelum, onSelected: (v) => setState(() => _hanyaBelum = v)),
            if (tampil.isNotEmpty)
              TextButton(
                onPressed: () => setState(() => _terpilih.addAll([for (final s in tampil) s.id])),
                child: Text('Pilih semua (${tampil.length})'),
              ),
            if (_terpilih.isNotEmpty) TextButton(onPressed: () => setState(_terpilih.clear), child: const Text('Kosongkan')),
          ],
        ),
        const SizedBox(height: Jarak.s3),
        if (tampil.isEmpty)
          Text(
            _hanyaBelum && disetujui.length > diSini
                ? 'Semua soal mapel ini sudah pernah dipakai. Matikan filter untuk melihatnya.'
                : 'Tidak ada soal lain di mapel ini.',
            style: tema.bodyMedium,
          )
        else
          KisiNomor(
            anak: [
              for (final s in tampil)
                KotakSoalBank(
                  s,
                  key: ValueKey('ambil-${s.id}'),
                  aktif: s.id == _lihat,
                  dicentang: _terpilih.contains(s.id),
                  onTap: () => setState(() {
                    _lihat = s.id;
                    _terpilih.contains(s.id) ? _terpilih.remove(s.id) : _terpilih.add(s.id);
                  }),
                ),
            ],
          ),
        if (diSini > 0) ...[const SizedBox(height: Jarak.s2), Text('$diSini soal mapel ini sudah ada di tryout ini.', style: tema.bodySmall)],
        if (lihat != null) ...[const SizedBox(height: Jarak.s4), _pratinjau(modul, lihat)],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final program = ref.watch(programAdminProvider).value ?? const <ProgramBimbel>[];
    final data = ref.watch(susunanBankProvider);
    final isi = ref.watch(bankDiTryoutProvider(widget.ujian.id));
    bool sudahDiSini(SoalBernomor s) => s.adaDi(widget.ujian.id, isi);
    // Status soal bisa berubah selagi jendela ini terbuka. Server menolak seluruh kiriman bila satu soal belum disetujui.
    final dipilih = [
      for (final s in data.value?.semua ?? const <SoalBernomor>[])
        if (_terpilih.contains(s.id) && s.jenis == JenisSoal.disetujui && !sudahDiSini(s)) s,
    ];
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: Jarak.s6),
      title: const Text('Ambil dari bank soal'),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: data.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(Jarak.s6),
              child: Memuat(pesan: 'Memuat soal'),
            ),
            error: (e, _) => PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(bankSoalSemuaProvider)),
            data: (susunan) => _isi(susunan, program, sudahDiSini),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
          onPressed: dipilih.isEmpty ? null : () => Navigator.pop(context, dipilih),
          child: Text(dipilih.isEmpty ? 'Lanjut' : 'Lanjut (${dipilih.length} soal)'),
        ),
      ],
    );
  }
}
