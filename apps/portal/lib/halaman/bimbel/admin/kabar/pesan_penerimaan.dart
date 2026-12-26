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
      builder: (_) => DialogPesanPenerimaan(programId: _pid, peran: widget.peran, lama: lama),
    );
    if (tersimpan == true && mounted) tampilkanPesan(context, 'Pesan penerimaan disimpan.');
  }

  Future<void> _aktifkan(Kabar k) async {
    if (_tanpaIsi(k)) {
      tampilkanPesan(context, 'Isi pesannya masih kosong. Tekan Ubah, lalu tulis isinya dulu.', galat: true);
      return;
    }
    final ya = await konfirmasi(
      context,
      judul: 'Aktifkan pesan penerimaan?',
      isi:
          'Pesan ini langsung tampil sebagai popup untuk semua $_nama yang sudah diterima, dan untuk yang diterima berikutnya, '
          'sampai mereka menanggapinya.',
      ya: 'Aktifkan',
    );
    if (!ya || !mounted) return;
    await _jalankan(() => ref.read(fungsiBimbelProvider).terbitkanKabar(_pid, _id), 'Pesan penerimaan aktif.');
  }

  /// Pengumuman tanpa isi (disimpan sebelum A-217): popupnya hanya berisi judul dan tombol konfirmasi.
  static bool _tanpaIsi(Kabar k) => (k.formulir?.konfirmasiSaja ?? true) && k.isi.trim().isEmpty;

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
      content: SizedBox(
        width: 1040,
        child: Consumer(
          // Dipantau supaya tanggapan yang baru masuk ketahuan.
          builder: (context, ref, _) => HasilKabarAdmin(
            programId: _pid,
            kabar: ref.watch(kabarProgramAdminProvider(_pid)).value?.where((x) => x.id == k.id).firstOrNull ?? k,
          ),
        ),
      ),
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
            if (k.isi.trim().isNotEmpty) Text(k.isi.trim(), maxLines: 3, overflow: TextOverflow.ellipsis, style: tema.bodySmall),
            Text(mode, style: tema.bodySmall?.copyWith(color: Warna.teksRedup)),
            if (_tanpaIsi(k))
              const Padding(
                padding: EdgeInsets.only(top: Jarak.s2),
                child: Spanduk(nada: Nada.peringatan, pesan: 'Isi pesannya masih kosong.'),
              )
            else if (k.status == StatusKabar.draf)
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
                    onPressed: aktif ? () => _aktifkan(k) : null,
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
      keterangan: widget.program.aturan(widget.peran).seleksiManual
          ? 'Muncul sebagai popup untuk $_nama setelah kamu menerimanya, dan terus muncul sampai ditanggapi. Contoh: tautan grup WhatsApp.'
          : 'Muncul sebagai popup untuk $_nama yang diterima, langsung setelah mendaftar karena seleksinya otomatis, dan terus muncul '
                'sampai ditanggapi. Contoh: tautan grup WhatsApp.',
      child: isi,
    );
  }
}

enum _Mode { pengumuman, formulir }

/// Editor pesan penerimaan: judul, isi Markdown, lalu Pengumuman (label tombol konfirmasi) atau Formulir (pertanyaan).
/// Setelah ada tanggapan, formulir tidak bisa kembali menjadi pengumuman dan pertanyaan lama terkunci (sama dengan kabar).
///
/// [lama] = pesan yang isiannya dimuat (null = pesan baru). Pesannya tetap dipantau selagi dialog terbuka: tanggapan pertama
/// mengunci isiannya, dan perubahan admin lain diberitahukan sebelum tertimpa (A-217).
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

  final GlobalKey<PembangunFormulirState> _pembangun = GlobalKey();

  /// Tempat bergulir ke isian yang salah, berkunci seperti di [_galat].
  final Map<String, GlobalKey> _jangkar = {for (final k in ['judul', 'isi', 'label', 'formulir']) k: GlobalKey()};

  /// Isian yang terakhir dikirim: bisa saja tersimpan walau jawaban servernya tidak tiba.
  Kabar? _dikirim;

  /// Pesan yang tersimpan sekarang: [DialogPesanPenerimaan.lama] selama daftarnya belum termuat, null bila tidak ada.
  Kabar? get _terkini {
    final semua = ref.read(kabarProgramAdminProvider(widget.programId)).value;
    return semua == null ? widget.lama : semua.where((k) => k.id == idKabarPenerimaan(widget.peran)).firstOrNull;
  }

  bool get _dijawab => _terkini?.dijawab ?? false;

  /// Banyak pertanyaan yang terkunci karena sudah ada tanggapan.
  int get _terkunci => _dijawab ? (widget.lama?.formulir?.pertanyaan.length ?? 0) : 0;

  /// Formulir yang sudah ditanggapi tidak bisa kembali menjadi pengumuman.
  bool get _pengumumanTerkunci => _dijawab && (_terkini?.formulir?.pertanyaan.isNotEmpty ?? false);

  /// Isian di layar sebagai kabar, untuk [isiKabarSama]. Yang tidak ada di dialog ini mengikuti pesan yang tersimpan.
  Kabar get _isianKini {
    final t = _terkini;
    return Kabar(
      id: idKabarPenerimaan(widget.peran),
      programId: widget.programId,
      judul: _judul.text,
      isi: _isi.text,
      jenis: JenisKabar.formulir,
      popup: t?.popup ?? true,
      mulai: t?.mulai,
      sampai: t?.sampai,
      sasaran: t?.sasaran ?? const SasaranKabar(),
      formulir: _mode == _Mode.formulir ? formulirKirim(_pertanyaan) : FormulirKabar(labelKonfirmasi: _label.text),
    );
  }

  /// Pesannya diubah atau dibuat admin lain sejak isian di layar dimuat.
  bool get _bentrok {
    final t = _terkini;
    return t != null && !isiKabarSama(widget.lama, t) && !isiKabarSama(_isianKini, t) && !isiKabarSama(_dikirim, t);
  }

  /// Pesannya dihapus admin lain sejak dialog dibuka.
  bool get _hilang => widget.lama != null && _terkini == null;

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

  /// Yang perlu diperbaiki, menurut urutannya di dialog. Kuncinya isian tempat galat itu ([_jangkar]), atau `pertanyaan/{id}`
  /// untuk satu pertanyaan.
  List<({String kunci, String pesan})> _galat() {
    final g = <({String kunci, String pesan})>[];
    void tambah(String kunci, String pesan) => g.add((kunci: kunci, pesan: pesan));
    final judul = _judul.text.trim();
    if (judul.length < Kontrak.batasKabarJudulMin) tambah('judul', 'Judul minimal ${Kontrak.batasKabarJudulMin} karakter.');
    if (judul.length > Kontrak.batasKabarJudulMaks) tambah('judul', 'Judul paling banyak ${Kontrak.batasKabarJudulMaks} karakter.');
    if (_isi.text.length > Kontrak.batasKabarIsiMaks) tambah('isi', 'Isi paling banyak ${Kontrak.batasKabarIsiMaks} karakter.');
    final formulir = formulirKirim(_mode == _Mode.formulir ? _pertanyaan : const []);
    if (_mode == _Mode.pengumuman) {
      if (_isi.text.trim().isEmpty) tambah('isi', 'Tulis isi pesannya, misalnya tautan grup WhatsApp.');
      final label = _label.text.trim();
      if (label.isEmpty) tambah('label', 'Tulis label tombol konfirmasi.');
      if (label.length > Kontrak.batasKabarLabelKonfirmasiMaks) {
        tambah('label', 'Label tombol paling banyak ${Kontrak.batasKabarLabelKonfirmasiMaks} karakter.');
      }
    } else {
      for (final p in periksaFormulirEditor(formulir)) {
        tambah(p.id == null ? 'formulir' : 'pertanyaan/${p.id}', p.pesan);
      }
    }
    final lama = _terkini;
    if (lama?.mulai case final mulai?) {
      for (final pesan in galatPerubahanTerkunci(lama!, jenis: JenisKabar.formulir, mulai: mulai, formulir: formulir, sasaran: lama.sasaran)) {
        tambah('formulir', pesan);
      }
    }
    return g;
  }

  /// Gulir ke isian [kunci]; pertanyaan yang diciutkan dibuka dulu.
  void _tunjukkan(String kunci) {
    if (kunci.startsWith('pertanyaan/')) {
      _pembangun.currentState?.tunjukkan(kunci.substring('pertanyaan/'.length));
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(tunjukkanDiLayar(_jangkar[kunci]?.currentContext)));
    }
  }

  Future<void> _simpan() async {
    setState(() {
      _dicoba = true;
      _galatKirim = null;
    });
    final galat = _galat();
    if (galat.isNotEmpty) {
      _tunjukkan(galat.first.kunci);
      return;
    }
    if (_bentrok) {
      final ya = await konfirmasi(
        context,
        judul: 'Timpa perubahan admin lain?',
        isi: 'Pesan ini baru diubah admin lain. Isianmu menggantikan seluruh isinya.',
        ya: 'Timpa',
        bahaya: true,
      );
      if (!ya || !mounted) return;
    }
    setState(() {
      _sibuk = true;
      _dikirim = _isianKini;
    });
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
    ref.watch(kabarProgramAdminProvider(widget.programId)); // dibaca _terkini
    final aktif = !_sibuk;
    final galat = _dicoba ? _galat() : const <({String kunci, String pesan})>[];
    String? galatDi(String kunci) => galat.where((g) => g.kunci == kunci).firstOrNull?.pesan;
    final tema = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text('Pesan penerimaan ${widget.peran.label.toLowerCase()}'),
      content: IsiDialogBergulir(
        lebar: 640,
        galat: _galatKirim ?? (galat.isEmpty ? null : 'Ada ${galat.length} hal yang perlu diperbaiki: ${galat.first.pesan}'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_sibuk && (_hilang || _bentrok)) ...[
              Spanduk(
                nada: Nada.peringatan,
                umumkan: true,
                pesan: _hilang
                    ? 'Pesan ini sudah dihapus admin lain. Kalau kamu menekan Simpan, pesan ini dibuat lagi dan belum aktif.'
                    : 'Pesan ini baru diubah admin lain. Kalau kamu menyimpan, tulisannya tertimpa. Untuk melihat versi terbarunya, tutup '
                          'lalu buka lagi.',
              ),
              const SizedBox(height: Jarak.s3),
            ],
            SizedBox(key: _jangkar['judul']),
            TextField(
              key: const ValueKey('judul-penerimaan'),
              controller: _judul,
              enabled: aktif,
              maxLength: Kontrak.batasKabarJudulMaks,
              decoration: InputDecoration(labelText: 'Judul', errorText: galatDi('judul'), errorMaxLines: 3),
              onChanged: (_) => _ubah(),
            ),
            SizedBox(key: _jangkar['isi'], height: Jarak.s2),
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
            if (_mode == _Mode.formulir && _dijawab && _pertanyaan.length > _terkunci)
              Padding(
                padding: const EdgeInsets.only(top: Jarak.s3),
                child: Spanduk(
                  nada: Nada.peringatan,
                  umumkan: true,
                  pesan:
                      '${_terkini?.jumlahJawaban ?? 0} orang sudah menanggapi pesan ini. Popup tidak muncul lagi untuk mereka, jadi pertanyaan '
                      'baru hanya terlihat bila mereka membuka pesan ini sendiri. Bila semua orang harus menjawab, buat kabar formulir di '
                      'langkah Kabar.',
                ),
              ),
            SizedBox(key: _jangkar[_mode == _Mode.pengumuman ? 'label' : 'formulir'], height: Jarak.s3),
            if (_mode == _Mode.pengumuman)
              TextField(
                key: const ValueKey('label-penerimaan'),
                controller: _label,
                enabled: aktif,
                maxLength: Kontrak.batasKabarLabelKonfirmasiMaks,
                decoration: InputDecoration(
                  labelText: 'Label tombol',
                  helperText: 'Mis. "Sudah bergabung grup"',
                  errorText: galatDi('label'),
                  errorMaxLines: 3,
                ),
                onChanged: (_) => _ubah(),
              )
            else
              PembangunFormulir(
                key: _pembangun,
                awal: _pertanyaan,
                terkunci: _terkunci,
                sudahDijawab: _dijawab,
                tampilkanGalat: _dicoba,
                aktif: aktif,
                padaUbah: (v) => _ubah(() => _pertanyaan = v),
              ),
            if (galat.isNotEmpty) ...[const SizedBox(height: Jarak.s3), DaftarGalat([for (final g in galat) g.pesan])],
          ],
        ),
      ),
      actions: [
        // Fokus awal supaya Escape langsung sampai ke dialog.
        TextButton(autofocus: true, onPressed: _sibuk ? null : _batal, child: const Text('Batal')),
        FilledButton(key: const ValueKey('simpan-penerimaan'), onPressed: _sibuk ? null : _simpan, child: Text(_sibuk ? 'Menyimpan' : 'Simpan')),
      ],
    );
  }
}
