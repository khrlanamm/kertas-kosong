import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart';
import '../../../data/bimbel/model_kelas.dart';
import '../../../layanan/batas_tulis.dart' show tungguTulis;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../layanan/bimbel/tulis_materi.dart';
import '../../../tema.dart';
import '../../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../../util/bimbel/tautan.dart';
import '../../../util/bimbel/validasi.dart' show hitungKarakterTeks;
import '../../../util/waktu.dart' show formatAngka;
import '../../../widget/konten.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/spanduk_tertunda.dart';
import '../../../widget/umum.dart' show IsiDialogBergulir;
import 'providers_tentor.dart';

/// Bentuk isian materi.
enum ModeMateri {
  tautan('Tambah tautan', Icons.link),
  catatan('Tambah catatan', Icons.notes),
  berkas('Unggah berkas', Icons.upload_file_outlined);

  const ModeMateri(this.judul, this.ikon);

  final String judul;
  final IconData ikon;

  static ModeMateri dari(JenisMateri j) => switch (j) {
    JenisMateri.tautan => tautan,
    JenisMateri.catatan => catatan,
    JenisMateri.berkas => berkas,
  };
}

/// Ukuran berkas yang mudah dibaca: "850 KB", "1,2 MB".
String formatUkuranBerkas(int byte) {
  if (byte < 1024) return '$byte B';
  if (byte < 1024 * 1024) return '${formatAngka(byte / 1024)} KB';
  return '${formatAngka(byte / (1024 * 1024), desimal: 1)} MB';
}

/// Buka isian materi sebagai dialog. Mengembalikan true bila tersimpan. [ubah] mengisi ulang materi milik sendiri.
Future<bool> tampilkanFormMateri(
  BuildContext context, {
  required String programId,
  required String pertemuanId,
  required String uid,
  required ModeMateri mode,
  Materi? ubah,
}) async {
  final hasil = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => FormMateri(programId: programId, pertemuanId: pertemuanId, uid: uid, mode: mode, ubah: ubah),
  );
  return hasil ?? false;
}

/// Isian tambah atau ubah satu materi: tautan, catatan Markdown, atau berkas (dengan kemajuan dan tombol batal).
class FormMateri extends ConsumerStatefulWidget {
  const FormMateri({super.key, required this.programId, required this.pertemuanId, required this.uid, required this.mode, this.ubah});

  final String programId;
  final String pertemuanId;
  final String uid;
  final ModeMateri mode;

  /// Materi yang diubah; null untuk materi baru.
  final Materi? ubah;

  @override
  ConsumerState<FormMateri> createState() => _FormMateriState();
}

class _FormMateriState extends ConsumerState<FormMateri> with LaporIsianDialog {
  late final TextEditingController _judul;
  late final TextEditingController _isi;
  BerkasPilihan? _berkas;
  bool _sibuk = false;

  /// Simpanannya menunggu koneksi. Formulirnya tetap terkunci ([_sibuk]), tetapi boleh ditutup.
  bool _tertunda = false;
  bool _dicoba = false;
  bool _pratinjau = false;
  double? _kemajuan;

  /// Unggahan luring dicoba ulang SDK tanpa galat dan tanpa kabar. Habis bila kemajuannya tidak bertambah selama [_batasDiam].
  Timer? _penghitungDiam;
  static const Duration _batasDiam = Duration(seconds: 15);
  bool _diam = false;
  String? _galat;
  TokenBatal? _token;

  /// Judul yang diisi otomatis dari nama berkas; masih boleh diganti saat berkasnya diganti.
  String? _judulOtomatis;

  /// Pesan tentang tautan rapat perlu enam baris di layar 320 dengan teks dua kali; kalimat terakhirnya yang memberi jalan keluar.
  static const int _barisGalat = 6;

  KunciPertemuan get _kunci => (programId: widget.programId, pertemuanId: widget.pertemuanId);
  bool get _mengubah => widget.ubah != null;

  @override
  void initState() {
    super.initState();
    final m = widget.ubah;
    _judul = TextEditingController(text: m?.judul ?? '');
    _isi = TextEditingController(
      text: switch (widget.mode) {
        ModeMateri.tautan => m?.url ?? '',
        ModeMateri.catatan => m?.teks ?? '',
        ModeMateri.berkas => '',
      },
    );
    for (final c in [_judul, _isi]) {
      c.addListener(_lapor);
    }
  }

  void _lapor() => laporIsian(_berubah);

  @override
  void dispose() {
    _penghitungDiam?.cancel();
    _judul.dispose();
    _isi.dispose();
    super.dispose();
  }

  /// Ada ketikan yang hilang bila dialog ditutup. Yang tertunda tidak hilang: terkirim sendiri.
  bool get _berubah =>
      !_tertunda &&
      (_judul.text != (widget.ubah?.judul ?? '') ||
          _berkas != null ||
          switch (widget.mode) {
            ModeMateri.tautan => _isi.text != (widget.ubah?.url ?? ''),
            ModeMateri.catatan => _isi.text != (widget.ubah?.teks ?? ''),
            ModeMateri.berkas => false,
          });

  Future<void> _batal() async {
    if (_berubah && !await tanyaBuangIsian()) return;
    _tutup(false);
  }

  void _tutup(bool tersimpan) {
    if (mounted) tutupIsian(tersimpan);
  }

  String? get _salahJudul => pesanJudulMateri(_judul.text);

  String? get _salahIsi => switch (widget.mode) {
    ModeMateri.tautan => pesanTautanMateri(_isi.text),
    ModeMateri.catatan => pesanCatatanMateri(_isi.text),
    ModeMateri.berkas => _mengubah ? null : pesanBerkasMateri(_berkas),
  };

  Future<void> _pilih() async {
    setState(() => _galat = null);
    try {
      final b = await ref.read(pemilihBerkasProvider)();
      if (b == null || !mounted) return;
      setState(() {
        _berkas = b;
        if (_judul.text.trim().isEmpty || _judul.text == _judulOtomatis) {
          final i = b.nama.lastIndexOf('.');
          final dasar = i > 0 ? b.nama.substring(0, i) : b.nama;
          _judul.text = _judulOtomatis = dasar.length > Kontrak.batasMateriJudulMaks ? dasar.substring(0, Kontrak.batasMateriJudulMaks) : dasar;
        }
      });
      _lapor();
    } catch (e) {
      if (mounted) setState(() => _galat = 'Berkas tidak bisa dibaca. Coba pilih ulang.');
    }
  }

  void _hitungDiam() {
    _diam = false;
    _penghitungDiam?.cancel();
    _penghitungDiam = Timer(_batasDiam, () {
      if (mounted) setState(() => _diam = true);
    });
  }

  Future<void> _tulis(List<int> terpakai, TokenBatal token) {
    final tulis = ref.read(tulisMateriProvider);
    if (widget.ubah case final lama?) return tulis.ubah(widget.programId, lama, judul: _judul.text, url: _isi.text, teks: _isi.text);
    return switch (widget.mode) {
      ModeMateri.tautan => tulis.tambahTautan(
        programId: widget.programId,
        pertemuanId: widget.pertemuanId,
        uid: widget.uid,
        terpakai: terpakai,
        judul: _judul.text,
        url: _isi.text,
      ),
      ModeMateri.catatan => tulis.tambahCatatan(
        programId: widget.programId,
        pertemuanId: widget.pertemuanId,
        uid: widget.uid,
        terpakai: terpakai,
        judul: _judul.text,
        teks: _isi.text,
      ),
      ModeMateri.berkas => tulis.tambahBerkas(
        programId: widget.programId,
        pertemuanId: widget.pertemuanId,
        uid: widget.uid,
        terpakai: terpakai,
        judul: _judul.text,
        namaBerkas: _berkas!.nama,
        data: _berkas!.data!,
        kemajuan: (p) {
          if (!mounted) return;
          setState(() {
            if (p > (_kemajuan ?? 0)) _hitungDiam();
            _kemajuan = p;
          });
        },
        batal: token,
      ),
    };
  }

  Future<void> _simpan() async {
    setState(() {
      _dicoba = true;
      _galat = null;
    });
    // Pesannya tampil di bawah kolomnya masing-masing, dan di atas tombol.
    if ((_salahJudul ?? _salahIsi) != null) return;
    final terpakai = [for (final m in ref.read(materiTentorProvider(_kunci)).value ?? const <Materi>[]) ?m.nomor];
    final token = TokenBatal();
    setState(() {
      _sibuk = true;
      _galat = null;
      _kemajuan = null;
      _token = token;
      if (widget.mode == ModeMateri.berkas && !_mengubah) _hitungDiam();
    });
    try {
      await tungguTulis(
        () => _tulis(terpakai, token),
        tertunda: () {
          if (!mounted) return;
          _penghitungDiam?.cancel();
          setState(() => _tertunda = true);
          _lapor();
        },
        disampaikan: () => mounted,
      );
      _tutup(true);
    } catch (e) {
      if (!mounted) return;
      final g = GalatBimbel.dari(e);
      _penghitungDiam?.cancel();
      setState(() {
        _sibuk = _tertunda = _diam = false;
        _kemajuan = null;
        _token = null;
        _galat = g.kode == 'canceled' ? 'Unggahan dibatalkan. Kamu bisa mencobanya lagi.' : g.pesan;
      });
      _lapor();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final judulDialog = _mengubah ? 'Ubah ${widget.ubah!.jenis.label.toLowerCase()}' : widget.mode.judul;
    final host = widget.mode == ModeMateri.tautan ? hostDari(_isi.text.trim()) : null;
    final tampilSalah = _dicoba;
    final galat = _galat ?? (tampilSalah && (_salahJudul ?? _salahIsi) != null ? 'Periksa lagi isian yang ditandai.' : null);
    final rapat = widget.mode == ModeMateri.catatan && _isi.text.isNotEmpty && !bukanTautanRapat(_isi.text);
    return PopScope(
      canPop: _tertunda || (!_sibuk && !_berubah),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_sibuk) unawaited(_batal());
      },
      child: AlertDialog(
        insetPadding: const EdgeInsets.all(Jarak.s4),
        title: Text(judulDialog),
        // Lebar tetap: AlertDialog mengikuti lebar isi, sehingga kotak tulis hanya selebar 280 dan melompat mengikuti teks.
        content: IsiDialogBergulir(
          lebar: 520,
          galat: galat,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _judul,
                enabled: !_sibuk,
                maxLength: Kontrak.batasMateriJudulMaks,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(labelText: 'Judul materi', errorText: tampilSalah ? _salahJudul : null, errorMaxLines: _barisGalat),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: Jarak.s2),
              if (widget.mode == ModeMateri.tautan) ...[
                TextField(
                  controller: _isi,
                  enabled: !_sibuk,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: 'Tautan (https://...)',
                    errorText: tampilSalah ? _salahIsi : null,
                    errorMaxLines: _barisGalat,
                    helperText: host == null ? null : 'Tujuan tautan: $host',
                    helperMaxLines: 3,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: Jarak.s2),
                const Spanduk(
                  nada: Nada.peringatan,
                  ikon: Icons.open_in_new,
                  pesan: 'Tautan membuka situs luar. Pastikan tujuannya aman dan memang berisi materi untuk peserta.',
                ),
              ],
              if (widget.mode == ModeMateri.catatan) ...[
                TextField(
                  controller: _isi,
                  enabled: !_sibuk,
                  minLines: 5,
                  maxLines: 10,
                  decoration: InputDecoration(
                    labelText: 'Catatan',
                    alignLabelWithHint: true,
                    errorText: tampilSalah ? _salahIsi : null,
                    errorMaxLines: _barisGalat,
                    helperText: '$bantuanMarkdown\n${hitungKarakterTeks(_isi.text)}/${Kontrak.batasMateriTeksMaks} karakter',
                    helperMaxLines: barisBantuanMarkdown,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                if (rapat) ...[
                  const SizedBox(height: Jarak.s2),
                  const Spanduk(
                    nada: Nada.bahaya,
                    ikon: Icons.warning_amber_rounded,
                    pesan: 'Catatan tidak boleh memuat tautan rapat (Meet atau Zoom). Tautan rapat dibagikan fasilitator.',
                  ),
                ],
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: _sibuk ? null : () => setState(() => _pratinjau = !_pratinjau),
                    icon: Icon(_pratinjau ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                    label: Text(_pratinjau ? 'Tutup pratinjau' : 'Pratinjau'),
                  ),
                ),
                if (_pratinjau)
                  Container(
                    padding: const EdgeInsets.all(Jarak.s3),
                    decoration: BoxDecoration(color: Warna.tinta50, borderRadius: Sudut.rSedang, border: Border.all(color: Warna.garis)),
                    child: _isi.text.trim().isEmpty ? const Text('(kosong)') : Konten(_isi.text),
                  ),
              ],
              if (widget.mode == ModeMateri.berkas && !_mengubah) ...[
                OutlinedButton.icon(
                  onPressed: _sibuk ? null : _pilih,
                  icon: const Icon(Icons.attach_file),
                  label: Text(_berkas == null ? 'Pilih berkas' : 'Ganti berkas'),
                ),
                const SizedBox(height: Jarak.s2),
                if (_berkas != null) Text('${_berkas!.nama} (${formatUkuranBerkas(_berkas!.ukuran)})', style: tema.bodyMedium),
                Text('PDF, gambar (JPG, PNG, WEBP), TXT, Word, PowerPoint, atau Excel. Maksimal 20 MB.', style: tema.bodySmall),
                // Berkas yang salah langsung ditandai saat dipilih, tidak menunggu tombol Unggah.
                if (_salahIsi != null && (tampilSalah || _berkas != null))
                  Semantics(liveRegion: true, child: Text(_salahIsi!, style: tema.bodySmall?.copyWith(color: Warna.salah))),
                if (_sibuk && !_tertunda) ...[
                  const SizedBox(height: Jarak.s3),
                  Semantics(
                    label: 'Kemajuan unggahan',
                    value: _kemajuan == null ? null : '${(_kemajuan! * 100).round()} persen',
                    child: LinearProgressIndicator(value: _kemajuan),
                  ),
                  const SizedBox(height: Jarak.s1),
                  Text(_kemajuan == null ? 'Mengunggah...' : 'Mengunggah ${(_kemajuan! * 100).round()}%', style: tema.bodySmall),
                  if (_diam)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        'Unggahan belum bergerak. Periksa koneksimu. Unggahan lanjut sendiri setelah tersambung, atau tekan Batalkan unggahan.',
                        style: tema.bodySmall?.copyWith(color: Nada.peringatan.teks),
                      ),
                    ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(onPressed: () => _token?.batalkan(), icon: const Icon(Icons.cancel_outlined), label: const Text('Batalkan unggahan')),
                  ),
                ],
              ],
              if (_mengubah && widget.mode == ModeMateri.berkas) Text('Berkas tidak bisa diganti. Hapus materi ini lalu unggah berkas baru bila perlu.', style: tema.bodySmall),
              if (_tertunda) ...[
                const SizedBox(height: Jarak.s3),
                const SpandukTertunda('Materi ini'),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: _sibuk && !_tertunda ? null : _batal, child: Text(_tertunda ? 'Tutup' : 'Batal')),
          if (_sibuk && !_tertunda && widget.mode != ModeMateri.berkas)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: Jarak.s2),
              child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2, semanticsLabel: 'Menyimpan')),
            ),
          FilledButton(onPressed: _sibuk ? null : _simpan, child: Text(_mengubah ? 'Simpan perubahan' : (widget.mode == ModeMateri.berkas ? 'Unggah' : 'Simpan'))),
        ],
      ),
    );
  }
}
