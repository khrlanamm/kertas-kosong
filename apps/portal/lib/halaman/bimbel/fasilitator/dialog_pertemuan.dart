import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/tulis_pertemuan.dart';
import '../../../tema.dart';
import '../../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../../util/bimbel/tautan.dart';

/// Dialog pasang atau ubah tautan Meet satu pertemuan. Menutup dengan true bila tersimpan.
class DialogUbahMeet extends ConsumerStatefulWidget {
  const DialogUbahMeet({super.key, required this.programId, required this.pertemuanId, required this.uid, required this.judul, this.tautanAwal = ''});

  final String programId;
  final String pertemuanId;
  final String uid;

  /// Nama pertemuan untuk judul dialog, mis. "Matematika, kelas A".
  final String judul;
  final String tautanAwal;

  @override
  ConsumerState<DialogUbahMeet> createState() => _DialogUbahMeetState();
}

class _DialogUbahMeetState extends ConsumerState<DialogUbahMeet> {
  late final TextEditingController _tautan = TextEditingController(text: widget.tautanAwal);
  bool _menyimpan = false;
  bool _sudahCoba = false;
  String? _galatServer;

  /// Isi kolom seperti yang akan disimpan.
  String get _rapi => rapikanTautan(_tautan.text, sah: tautanMeetValid);

  @override
  void dispose() {
    _tautan.dispose();
    super.dispose();
  }

  Future<void> _simpan() async {
    setState(() {
      _sudahCoba = true;
      _galatServer = null;
    });
    if (galatTautanMeet(_rapi) != null) return;
    _tautan.text = _rapi;
    setState(() => _menyimpan = true);
    try {
      await ref.read(penulisPertemuanProvider).simpanMeet(
        programId: widget.programId,
        pertemuanId: widget.pertemuanId,
        uid: widget.uid,
        tautan: _tautan.text,
      );
      if (mounted) Navigator.pop(context, true);
    } on GalatBimbel catch (e) {
      if (!mounted) return;
      setState(() {
        _galatServer = e.pesan;
        _menyimpan = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final galat = _sudahCoba ? galatTautanMeet(_rapi) : null;
    return AlertDialog(
      title: Text('Tautan Meet: ${widget.judul}'),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Tautan ini hanya terlihat oleh peserta, tentor, dan fasilitator yang sudah diterima.'),
            const SizedBox(height: Jarak.s3),
            TextField(
              controller: _tautan,
              enabled: !_menyimpan,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Tautan Meet',
                hintText: 'https://meet.google.com/abc-defg-hij',
                helperText: 'Boleh Google Meet (meet.google.com) atau Zoom (zoom.us).',
                helperMaxLines: 4,
                errorText: galat,
                errorMaxLines: 6,
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _menyimpan ? null : _simpan(),
            ),
            if (_galatServer != null) ...[
              const SizedBox(height: Jarak.s2),
              Semantics(liveRegion: true, child: Text(_galatServer!, style: tema.textTheme.bodyMedium?.copyWith(color: Nada.bahaya.teks, fontWeight: FontWeight.w600))),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _menyimpan ? null : () => Navigator.pop(context, false), child: const Text('Batal')),
        FilledButton(
          onPressed: _menyimpan ? null : _simpan,
          child: _menyimpan ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Simpan'),
        ),
      ],
    );
  }
}

/// Dialog ubah tautan rekaman dan catatan satu pertemuan. Menutup dengan true bila tersimpan.
class DialogUbahRekaman extends ConsumerStatefulWidget {
  const DialogUbahRekaman({
    super.key,
    required this.programId,
    required this.pertemuanId,
    required this.uid,
    required this.judul,
    this.rekamanAwal = '',
    this.catatanAwal = '',
  });

  final String programId;
  final String pertemuanId;
  final String uid;
  final String judul;
  final String rekamanAwal;
  final String catatanAwal;

  @override
  ConsumerState<DialogUbahRekaman> createState() => _DialogUbahRekamanState();
}

class _DialogUbahRekamanState extends ConsumerState<DialogUbahRekaman> with LaporIsianDialog {
  late final TextEditingController _rekaman = TextEditingController(text: widget.rekamanAwal);
  late final TextEditingController _catatan = TextEditingController(text: widget.catatanAwal);
  bool _menyimpan = false;
  bool _sudahCoba = false;
  String? _galatServer;

  /// Tautan seperti yang akan disimpan.
  String get _rekamanRapi => rapikanTautan(_rekaman.text, sah: tautanRekamanValid);

  /// Spasi di ujung tidak ikut tersimpan, jadi bukan perubahan.
  bool get _berubah => _rekaman.text.trim() != widget.rekamanAwal.trim() || _catatan.text.trim() != widget.catatanAwal.trim();

  @override
  void initState() {
    super.initState();
    _rekaman.addListener(_lapor);
    _catatan.addListener(_lapor);
  }

  void _lapor() => laporIsian(_berubah);

  /// Batal dan tombol mundur: isian yang belum tersimpan ditanyakan dulu.
  Future<void> _batal() async {
    if (_berubah && !await tanyaBuangIsian()) return;
    if (mounted) tutupIsian(false);
  }

  @override
  void dispose() {
    _rekaman.dispose();
    _catatan.dispose();
    super.dispose();
  }

  Future<void> _simpan() async {
    setState(() {
      _sudahCoba = true;
      _galatServer = null;
    });
    if (galatTautanRekaman(_rekamanRapi) != null || galatCatatan(_catatan.text) != null) return;
    _rekaman.text = _rekamanRapi;
    setState(() => _menyimpan = true);
    try {
      await ref.read(penulisPertemuanProvider).simpanRekamanCatatan(
        programId: widget.programId,
        pertemuanId: widget.pertemuanId,
        uid: widget.uid,
        linkRekaman: _rekaman.text,
        catatan: _catatan.text,
      );
      if (mounted) tutupIsian(true);
    } on GalatBimbel catch (e) {
      if (!mounted) return;
      setState(() {
        _galatServer = e.pesan;
        _menyimpan = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_berubah && !_menyimpan,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_menyimpan) unawaited(_batal());
    },
    child: _dialog(context),
  );

  Widget _dialog(BuildContext context) {
    final tema = Theme.of(context);
    return AlertDialog(
      title: Text('Rekaman dan catatan: ${widget.judul}'),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Rekaman terlihat oleh semua akun portal yang sudah masuk. Pastikan peserta di rekaman sudah setuju.'),
            const SizedBox(height: Jarak.s3),
            TextField(
              controller: _rekaman,
              enabled: !_menyimpan,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Tautan rekaman',
                hintText: 'https://drive.google.com/...',
                helperText: 'Google Drive, YouTube, atau rekaman Zoom. Kosongkan untuk menghapus.',
                helperMaxLines: 3,
                errorText: _sudahCoba ? galatTautanRekaman(_rekamanRapi) : null,
                errorMaxLines: 4,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: Jarak.s3),
            TextField(
              controller: _catatan,
              enabled: !_menyimpan,
              minLines: 3,
              maxLines: 6,
              maxLength: Kontrak.batasCatatanPertemuanMaks,
              decoration: InputDecoration(
                labelText: 'Catatan pertemuan',
                helperText: 'Ringkasan untuk peserta. Jangan tempel tautan rapat di sini.',
                helperMaxLines: 3,
                errorText: _sudahCoba ? galatCatatan(_catatan.text) : null,
                errorMaxLines: 3,
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (_galatServer != null) ...[
              const SizedBox(height: Jarak.s2),
              Semantics(liveRegion: true, child: Text(_galatServer!, style: tema.textTheme.bodyMedium?.copyWith(color: Nada.bahaya.teks, fontWeight: FontWeight.w600))),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _menyimpan ? null : _batal, child: const Text('Batal')),
        FilledButton(
          onPressed: _menyimpan ? null : _simpan,
          child: _menyimpan ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Simpan'),
        ),
      ],
    );
  }
}
