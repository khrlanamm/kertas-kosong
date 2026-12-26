import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/batas_tulis.dart';
import '../../tema.dart';
import '../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../util/teks_soal.dart';
import '../../widget/editor_konten.dart';
import '../../widget/spanduk_tertunda.dart';
import '../../widget/umum.dart';

/// Buat atau ubah bacaan (stimulus) yang bisa dipakai beberapa soal. Mengembalikan ID bacaan.
Future<String?> bukaDialogStimulus(
  BuildContext context,
  WidgetRef ref, {
  required String ujianId,
  required String subtesId,
  Stimulus? lama,
}) => showDialog<String>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _DialogStimulus(ujianId: ujianId, subtesId: subtesId, lama: lama),
);

class _DialogStimulus extends ConsumerStatefulWidget {
  const _DialogStimulus({required this.ujianId, required this.subtesId, this.lama});

  final String ujianId;
  final String subtesId;
  final Stimulus? lama;

  @override
  ConsumerState<_DialogStimulus> createState() => _DialogStimulusState();
}

class _DialogStimulusState extends ConsumerState<_DialogStimulus> with LaporIsianDialog {
  late final _judul = TextEditingController(text: widget.lama?.judul ?? '');
  late final _teks = TextEditingController(text: widget.lama?.teks ?? '');
  bool _sibuk = false;

  /// Simpanannya menunggu koneksi. Formulirnya tetap terkunci ([_sibuk]), tetapi boleh ditutup.
  bool _tertunda = false;
  bool _dicoba = false;

  /// Simpanan yang gagal. Tampil di dalam dialog, karena pesan bawah tertutup tirainya.
  String? _galat;

  /// Gambar yang masih dikirim: belum ada di isinya, jadi Simpan menunggu.
  int _unggahan = 0;

  String? get _galatIsi => _teks.text.trim().isEmpty ? 'Isi bacaan wajib diisi.' : masalahGambarLuar([_teks.text]);

  /// Yang tertunda tidak hilang bila dialog ditutup: terkirim sendiri.
  bool get _berubah =>
      !_tertunda && (_unggahan > 0 || _judul.text != (widget.lama?.judul ?? '') || _teks.text != (widget.lama?.teks ?? ''));

  @override
  void initState() {
    super.initState();
    _judul.addListener(_lapor);
    _teks.addListener(_lapor);
  }

  void _lapor() => laporIsian(_berubah);

  void _catatUnggahan(bool mulai) {
    if (!mounted) return;
    setState(() => _unggahan += mulai ? 1 : -1);
    _lapor();
  }

  /// Batal, Esc, atau Back: tanya dulu bila ada ketikan yang belum disimpan.
  Future<void> _tutup() async {
    if (_sibuk && !_tertunda) return;
    if (_berubah && !await tanyaBuangIsian(isi: 'Isian bacaan yang belum disimpan akan hilang.')) return;
    if (mounted) tutupIsian();
  }

  @override
  void dispose() {
    _judul.dispose();
    _teks.dispose();
    super.dispose();
  }

  Future<void> _simpan() async {
    if (_judul.text.trim().isEmpty || _galatIsi != null) {
      setState(() => _dicoba = true);
      return;
    }
    setState(() {
      _sibuk = true;
      _galat = null;
    });
    try {
      final bacaan = Stimulus(id: widget.lama?.id ?? '', subtesId: widget.subtesId, judul: _judul.text.trim(), teks: _teks.text.trim());
      final id = await tungguTulis(
        () => ref.read(repoProvider).simpanStimulus(widget.ujianId, bacaan),
        tertunda: () {
          if (!mounted) return;
          setState(() => _tertunda = true);
          _lapor();
        },
        disampaikan: () => mounted,
      );
      if (mounted) tutupIsian(id);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sibuk = _tertunda = false;
          _galat = pesanGagal('Gagal menyimpan bacaan', e);
        });
        _lapor();
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (sudah, _) {
      if (!sudah) unawaited(_tutup());
    },
    child: _dialog(context),
  );

  Widget _dialog(BuildContext context) => AlertDialog(
    title: Text(widget.lama == null ? 'Tambah bacaan' : 'Ubah bacaan'),
    content: IsiDialogBergulir(
      lebar: 720,
      galat: _galat,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Bacaan, tabel, atau grafik yang dipakai beberapa soal sekaligus, seperti soal literasi UTBK. '
            'Peserta melihatnya di samping soal.',
          ),
          const SizedBox(height: 12),
          IsianTerkunci(
            terkunci: _sibuk,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _judul,
                  decoration: InputDecoration(
                    labelText: 'Judul bacaan',
                    helperText: 'Terlihat oleh peserta.',
                    hintText: 'Contoh: Teks 1 - Sampah Plastik',
                    errorText: _dicoba && _judul.text.trim().isEmpty ? 'Judul bacaan wajib diisi.' : null,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                EditorKonten(
                  controller: _teks,
                  label: 'Isi bacaan',
                  ujianId: widget.ujianId,
                  minBaris: 8,
                  onChanged: () => setState(() {}),
                  onUnggah: _catatUnggahan,
                ),
              ],
            ),
          ),
          if (_galatIsi case final galat? when _dicoba)
            Padding(
              padding: const EdgeInsets.only(top: Jarak.s1),
              child: Semantics(liveRegion: true, child: Text(galat, style: const TextStyle(color: Warna.salah))),
            ),
          if (_unggahan > 0) const Padding(padding: EdgeInsets.only(top: Jarak.s2), child: TungguGambar()),
          if (_tertunda) const Padding(padding: EdgeInsets.only(top: Jarak.s3), child: SpandukTertunda('Bacaan ini')),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: _sibuk && !_tertunda ? null : _tutup, child: Text(_tertunda ? 'Tutup' : 'Batal')),
      FilledButton(onPressed: _sibuk || _unggahan > 0 ? null : _simpan, child: const Text('Simpan')),
    ],
  );
}
