import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_kelas.dart' show Pertemuan;
import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../layanan/batas_tulis.dart' show tungguTulis;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/tulis_pertemuan.dart';
import '../../../tema.dart';
import '../../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../../util/bimbel/tautan.dart';
import '../../../widget/spanduk_tertunda.dart';
import '../../../widget/umum.dart' show konfirmasi, tampilkanPesan;

/// Nama pertemuan di kartu fasilitator dan judul dialognya, mis. "Matematika, kelas A".
String namaPertemuanKelas(ProgramBimbel program, Pertemuan p) => '${program.namaMapel(p.mapel)}, kelas ${p.kelas}';

/// Buka [DialogUbahMeet] untuk [pertemuan], lalu kabarkan hasilnya. Dipakai kartu fasilitator dan halaman pertemuan (admin).
/// [tautanAwal] harus sudah terbaca: tautan kosong berarti belum dipasang, dan menyimpan menimpa yang ada.
Future<void> ubahMeetPertemuan(BuildContext context, {required ProgramBimbel program, required Pertemuan pertemuan, required String uid, required String tautanAwal}) async {
  final hasil = await showDialog<HasilUbahMeet>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        DialogUbahMeet(programId: program.id, pertemuanId: pertemuan.id, uid: uid, judul: namaPertemuanKelas(program, pertemuan), tautanAwal: tautanAwal),
  );
  if (hasil == null || !context.mounted) return;
  tampilkanPesan(context, switch (hasil) {
    HasilUbahMeet.disimpan => 'Tautan Meet disimpan.',
    HasilUbahMeet.dihapus => 'Tautan Meet dihapus.',
  });
}

/// Sama dengan [ubahMeetPertemuan], untuk rekaman dan catatan.
Future<void> ubahRekamanPertemuan(BuildContext context, {required ProgramBimbel program, required Pertemuan pertemuan, required String uid}) async {
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => DialogUbahRekaman(
      programId: program.id,
      pertemuanId: pertemuan.id,
      uid: uid,
      judul: namaPertemuanKelas(program, pertemuan),
      rekamanAwal: pertemuan.linkRekaman,
      catatanAwal: pertemuan.catatan,
    ),
  );
  if (ok == true && context.mounted) tampilkanPesan(context, 'Rekaman dan catatan disimpan.');
}

/// Hasil [DialogUbahMeet]; null berarti tidak ada yang tersimpan.
enum HasilUbahMeet { disimpan, dihapus }

/// Dialog pasang, ubah, atau hapus tautan Meet satu pertemuan. Menutup dengan [HasilUbahMeet] begitu server menerimanya.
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

/// Satu isian pendek, jadi menutupnya tidak bertanya (A-194) dan isiannya tidak dilaporkan; [LaporIsianDialog] hanya dipakai untuk
/// menutup dialog ini dengan benar sesudah menunggu server.
class _DialogUbahMeetState extends ConsumerState<DialogUbahMeet> with LaporIsianDialog {
  late final TextEditingController _tautan = TextEditingController(text: widget.tautanAwal);
  bool _menyimpan = false;

  /// Simpanannya menunggu koneksi: isiannya tetap terkunci ([_menyimpan]), tetapi dialognya boleh ditutup.
  bool _tertunda = false;
  bool _sudahCoba = false;
  String? _galatServer;

  /// Isi kolom seperti yang akan disimpan.
  String get _rapi => rapikanTautan(_tautan.text, sah: tautanMeetValid, tepat: tautanMasukRuang);

  String? get _galat => galatTautanMeet(_rapi) ?? galatSandiMeet(_tautan.text, _rapi);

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
    if (_galat != null) return;
    _tautan.text = _rapi;
    await _kirim(
      (penulis) => penulis.simpanMeet(programId: widget.programId, pertemuanId: widget.pertemuanId, uid: widget.uid, tautan: _tautan.text),
      HasilUbahMeet.disimpan,
    );
  }

  Future<void> _hapus() async {
    final ya = await konfirmasi(
      context,
      judul: 'Hapus tautan Meet?',
      isi: 'Peserta tidak bisa masuk kelas lewat portal sampai tautan baru dipasang.',
      ya: 'Hapus',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    await _kirim((penulis) => penulis.hapusMeet(programId: widget.programId, pertemuanId: widget.pertemuanId), HasilUbahMeet.dihapus);
  }

  Future<void> _kirim(Future<void> Function(PenulisPertemuan penulis) tulis, HasilUbahMeet hasil) async {
    setState(() {
      _menyimpan = true;
      _galatServer = null;
    });
    try {
      await tungguTulis(
        () => tulis(ref.read(penulisPertemuanProvider)),
        tertunda: () {
          if (mounted) setState(() => _tertunda = true);
        },
        disampaikan: () => mounted,
      );
      if (mounted) tutupIsian(hasil);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _galatServer = GalatBimbel.dari(e).pesan;
        _menyimpan = _tertunda = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final galat = _sudahCoba ? _galat : null;
    return PopScope(
      canPop: _tertunda || !_menyimpan,
      child: AlertDialog(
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
                  errorMaxLines: 20,
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _menyimpan ? null : _simpan(),
              ),
              ..._kabarSimpanan(context, tertunda: _tertunda ? 'Perubahan ini' : null, galat: _galatServer),
            ],
          ),
        ),
        actions: _aksi(
          menyimpan: _menyimpan,
          tertunda: _tertunda,
          batal: () => tutupIsian(),
          simpan: _simpan,
          lain: widget.tautanAwal.isEmpty
              ? null
              : TextButton(
                  onPressed: _menyimpan ? null : _hapus,
                  style: TextButton.styleFrom(foregroundColor: Warna.salah),
                  child: const Text('Hapus tautan'),
                ),
        ),
      ),
    );
  }
}

/// Di bawah isian kedua dialog: spanduk selama simpanannya menunggu koneksi ([tertunda] = yang sedang dikirim), atau pesan [galat].
List<Widget> _kabarSimpanan(BuildContext context, {required String? tertunda, required String? galat}) => [
  if (tertunda != null) ...[
    const SizedBox(height: Jarak.s3),
    SpandukTertunda(tertunda),
  ] else if (galat != null) ...[
    const SizedBox(height: Jarak.s2),
    Semantics(
      liveRegion: true,
      child: Text(galat, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Nada.bahaya.teks, fontWeight: FontWeight.w600)),
    ),
  ],
];

/// Tombol kedua dialog. Selama simpanannya menunggu koneksi hanya ada **Tutup**: menyimpan lagi tidak perlu, dan "Batal" tidak
/// membatalkan yang sudah dikirim.
List<Widget> _aksi({required bool menyimpan, required bool tertunda, required VoidCallback batal, required VoidCallback simpan, Widget? lain}) => tertunda
    ? [TextButton(onPressed: batal, child: const Text('Tutup'))]
    : [
        ?lain,
        TextButton(onPressed: menyimpan ? null : batal, child: const Text('Batal')),
        FilledButton(
          onPressed: menyimpan ? null : simpan,
          child: menyimpan ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Simpan'),
        ),
      ];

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

  /// Lihat [_DialogUbahMeetState._tertunda].
  bool _tertunda = false;
  bool _sudahCoba = false;
  String? _galatServer;

  /// Tautan seperti yang akan disimpan, atau null bila tidak diubah. Spasi di ujung tidak ikut tersimpan, jadi bukan perubahan.
  String? get _rekamanBaru => _rekaman.text.trim() == widget.rekamanAwal.trim() ? null : rapikanTautan(_rekaman.text, sah: tautanRekamanValid, tepat: rekamanPunyaBerkas);

  /// Sama dengan [_rekamanBaru], untuk catatan.
  String? get _catatanBaru => _catatan.text.trim() == widget.catatanAwal.trim() ? null : _catatan.text.trim();

  /// Yang tertunda tidak hilang bila dialognya ditutup: terkirim sendiri.
  bool get _berubah => !_tertunda && (_rekamanBaru != null || _catatanBaru != null);

  /// Hanya isian yang diubah yang diperiksa: tautan lama yang tidak lengkap tidak menghalangi catatannya disimpan.
  String? get _galatRekaman => switch (_rekamanBaru) {
    final baru? => galatTautanRekaman(baru) ?? galatSandiRekaman(_rekaman.text, baru),
    null => null,
  };
  String? get _galatCatatan => galatCatatan(_catatanBaru ?? '');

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
    if (_galatRekaman != null || _galatCatatan != null) return;
    final rekaman = _rekamanBaru;
    final catatan = _catatanBaru;
    if (rekaman == null && catatan == null) return tutupIsian(false);
    if (rekaman != null) _rekaman.text = rekaman;
    setState(() => _menyimpan = true);
    try {
      await tungguTulis(
        () => ref
            .read(penulisPertemuanProvider)
            .simpanRekamanCatatan(programId: widget.programId, pertemuanId: widget.pertemuanId, uid: widget.uid, linkRekaman: rekaman, catatan: catatan),
        tertunda: () {
          if (!mounted) return;
          setState(() => _tertunda = true);
          _lapor();
        },
        disampaikan: () => mounted,
      );
      if (mounted) tutupIsian(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _galatServer = GalatBimbel.dari(e).pesan;
        _menyimpan = _tertunda = false;
      });
      _lapor();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _tertunda || (!_berubah && !_menyimpan),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_menyimpan) unawaited(_batal());
    },
    child: _dialog(context),
  );

  Widget _dialog(BuildContext context) => AlertDialog(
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
              errorText: _sudahCoba ? _galatRekaman : null,
              errorMaxLines: 20,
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
              errorText: _sudahCoba ? _galatCatatan : null,
              errorMaxLines: 3,
            ),
            onChanged: (_) => setState(() {}),
          ),
          ..._kabarSimpanan(context, tertunda: _tertunda ? 'Rekaman dan catatan ini' : null, galat: _galatServer),
        ],
      ),
    ),
    actions: _aksi(menyimpan: _menyimpan, tertunda: _tertunda, batal: _batal, simpan: _simpan),
  );
}
