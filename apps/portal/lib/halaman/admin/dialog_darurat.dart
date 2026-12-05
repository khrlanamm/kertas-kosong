import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/fungsi.dart';
import '../../util/waktu.dart';
import '../../widget/umum.dart';

/// Bantuan untuk peserta yang mengalami kendala saat tryout, misalnya koneksi putus.
Future<void> bukaDialogDarurat(BuildContext context, {required Ujian ujian, required Sesi sesi}) => showDialog<void>(
  context: context,
  builder: (_) => _DialogDarurat(ujian: ujian, sesi: sesi),
);

class _DialogDarurat extends ConsumerStatefulWidget {
  const _DialogDarurat({required this.ujian, required this.sesi});

  final Ujian ujian;
  final Sesi sesi;

  @override
  ConsumerState<_DialogDarurat> createState() => _DialogDaruratState();
}

class _DialogDaruratState extends ConsumerState<_DialogDarurat> {
  static const _pilihanMenit = [5, 10, 15, 30, 60];

  Sesi get _sesi => widget.sesi;

  late final List<Subtes> _dimulai = widget.ujian.subtes
      .where((s) => _sesi.subtesAktif == s.id || _sesi.subtesSelesai.contains(s.id))
      .toList();
  late String? _subtesId = _sesi.subtesAktif ?? _dimulai.lastOrNull?.id;
  late AksiPengerjaan _aksi = _subtesId == _sesi.subtesAktif ? AksiPengerjaan.tambahWaktu : AksiPengerjaan.bukaUlang;
  int _menit = 10;
  bool _sibuk = false;

  String _namaSubtes(String id) => widget.ujian.subtes.where((s) => s.id == id).firstOrNull?.nama ?? id;

  Future<void> _jalankan() async {
    final subtesId = _subtesId;
    if (subtesId == null) return;
    if (_aksi == AksiPengerjaan.ulangAwal) {
      final ya = await konfirmasi(
        context,
        judul: 'Ulang subtes dari awal?',
        isi: 'Jawaban ${_sesi.nama} di ${_namaSubtes(subtesId)} dihapus permanen, lalu peserta mengulang dengan waktu penuh.',
        ya: 'Ulang dari awal',
        bahaya: true,
      );
      if (!ya || !mounted) return;
    }
    setState(() => _sibuk = true);
    try {
      await ref
          .read(fungsiProvider)
          .aturPengerjaan(ujianId: widget.ujian.id, uid: _sesi.uid, subtesId: subtesId, aksi: _aksi, menit: _menit);
      if (!mounted) return;
      tampilkanPesan(context, '${_aksi.label} berhasil untuk ${_sesi.nama}.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _sibuk = false);
        tampilkanPesan(context, pesanGalat(e), galat: true);
      }
    }
  }

  String _riwayat(RiwayatAdmin r) {
    final aksi = AksiPengerjaan.values.where((a) => a.name == r.aksi).firstOrNull?.label ?? r.aksi;
    return [
      '$aksi ${_namaSubtes(r.subtesId)}${r.menit > 0 ? ' (${r.menit} menit)' : ''}',
      r.oleh,
      if (r.waktu != null) formatTanggalSingkat(r.waktu!),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Bantu ${_sesi.nama}'),
    content: SizedBox(
      width: 480,
      child: _dimulai.isEmpty
          ? const Text('Peserta ini belum memulai subtes apa pun.')
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    style: Theme.of(context).textTheme.bodyLarge,
                    initialValue: _subtesId,
                    decoration: const InputDecoration(labelText: 'Subtes'),
                    items: [
                      for (final s in _dimulai) DropdownMenuItem(value: s.id, child: Text(s.nama, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) => setState(() {
                      _subtesId = v;
                      _aksi = v == _sesi.subtesAktif ? AksiPengerjaan.tambahWaktu : AksiPengerjaan.bukaUlang;
                    }),
                  ),
                  const SizedBox(height: 12),
                  RadioGroup<AksiPengerjaan>(
                    groupValue: _aksi,
                    onChanged: (v) => setState(() => _aksi = v ?? _aksi),
                    child: Column(
                      children: [
                        for (final a in AksiPengerjaan.values)
                          RadioListTile(value: a, title: Text(a.label), subtitle: Text(a.keterangan), contentPadding: EdgeInsets.zero),
                      ],
                    ),
                  ),
                  if (_aksi != AksiPengerjaan.ulangAwal) ...[
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int>(
                      style: Theme.of(context).textTheme.bodyLarge,
                      initialValue: _menit,
                      decoration: InputDecoration(labelText: _aksi == AksiPengerjaan.tambahWaktu ? 'Tambahan waktu' : 'Sisa waktu baru'),
                      items: [for (final m in _pilihanMenit) DropdownMenuItem(value: m, child: Text('$m menit'))],
                      onChanged: (v) => setState(() => _menit = v ?? _menit),
                    ),
                    const SizedBox(height: 6),
                    Text('Waktu tidak bisa melewati waktu tutup tryout.', style: Theme.of(context).textTheme.bodySmall),
                  ],
                  if (_sesi.riwayatAdmin.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('Riwayat bantuan', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 4),
                    for (final r in _sesi.riwayatAdmin.reversed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(_riwayat(r), style: Theme.of(context).textTheme.bodySmall),
                      ),
                  ],
                ],
              ),
            ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Tutup')),
      if (_dimulai.isNotEmpty)
        FilledButton(
          onPressed: _sibuk ? null : _jalankan,
          child: _sibuk ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(_aksi.label),
        ),
    ],
  );
}
