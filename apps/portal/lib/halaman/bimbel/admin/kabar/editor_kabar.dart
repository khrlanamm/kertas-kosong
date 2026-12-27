import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/bimbel/kontrak.dart';
import '../../../../data/bimbel/model_kabar.dart';
import '../../../../data/bimbel/model_program.dart';
import '../../../../data/bimbel/providers_bimbel.dart';
import '../../../../layanan/bimbel/galat_bimbel.dart';
import '../../../../rute_bimbel/rute_path.dart';
import '../../../../tema.dart';
import '../../../../util/bimbel/kabar.dart';
import '../../../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../../../widget/bilah_aksi.dart';
import '../../../../widget/bimbel/bersama/provider_bersama.dart' show sekarangMenitProvider;
import '../../../../widget/spanduk.dart';
import '../../../../widget/tab_bagian.dart';
import '../../../../widget/umum.dart';
import '../widget_program.dart' show DaftarGalat, EditorMarkdown, LaporBerubah, SaluranBerubah, TombolWaktu, pilihWaktuWib;
import 'dialog_peringkat_tryout.dart';
import 'hasil_kabar.dart';
import 'pembangun_formulir.dart';
import 'susunan_kabar.dart';
import 'templat_survei.dart';

/// Editor satu kabar. [programId] null = kabar umum (hanya info, tanpa sasaran dan formulir). [kabar] = data tersimpan
/// terbaru (null = kabar baru dengan id [idKabar], dibuat pemanggil; dipakai ulang saat menyimpan lagi). [program] memberi
/// daftar kelas (bimbel) untuk sasaran. [padaSelesai] dipanggil saat admin kembali ke daftar.
///
/// Kembali ke daftar, Simpan, dan Terbitkan atau Tarik ada di bilah atas yang tetap terlihat saat isian digulir. Kabar
/// berformulir punya tab Isian dan Hasil (n jawaban). Butuh tinggi terbatas (isi bergulir sendiri).
///
/// [kabar] terus diperbarui selagi editor terbuka. Isi yang diubah admin lain dimuat ke isian bila admin ini belum mengubah
/// apa pun; bila sudah, isiannya dibiarkan, diberi tahu, dan ditanyakan sebelum menimpa (A-217).
class EditorKabar extends ConsumerStatefulWidget {
  const EditorKabar({
    super.key,
    required this.programId,
    required this.idKabar,
    this.kabar,
    this.program,
    this.bacaSaja = false,
    required this.padaSelesai,
  });

  final String? programId;
  final String idKabar;
  final Kabar? kabar;
  final ProgramBimbel? program;
  final bool bacaSaja;
  final VoidCallback padaSelesai;

  @override
  ConsumerState<EditorKabar> createState() => _EditorKabarState();
}

class _EditorKabarState extends ConsumerState<EditorKabar> with LaporBerubah<EditorKabar> {
  /// Lebar isian, dan isi bilah serta tab di atasnya.
  static const double _lebarIsi = 900;

  final TextEditingController _judul = TextEditingController();
  final TextEditingController _isi = TextEditingController();
  JenisKabar _jenis = JenisKabar.info;
  bool _popup = false;
  DateTime? _mulai;
  DateTime? _sampai;
  final Set<String> _peran = {};
  final Set<String> _kelas = {};
  List<PertanyaanKabar> _pertanyaan = const [];
  bool _syaratSertifikat = false;

  /// Diganti setiap [_pertanyaan] diisi dari luar pembangunnya (templat, versi terbaru): pembangun dipasang ulang dengannya.
  GlobalKey<PembangunFormulirState> _pembangun = GlobalKey();

  /// Isi kabar yang menjadi dasar isian di layar: versi yang dimuat, atau yang terakhir disimpan dari sini.
  Kabar? _dasar;

  /// Isi yang terakhir dikirim dari sini. Bila jawaban servernya hilang, simpanan yang ternyata tersimpan dikenali sebagai milik sendiri,
  /// bukan perubahan admin lain.
  Kabar? _dikirim;

  /// Kabarnya diubah admin lain sesudah [_dasar], sedangkan isian di layar belum memuat perubahannya.
  bool _bentrok = false;

  /// Isian baru saja diganti versi terbaru dari admin lain, dan belum disentuh lagi.
  bool _baruDimuat = false;

  /// Kabarnya dihapus selagi editornya terbuka.
  bool _hilang = false;

  /// Tempat bergulir ke bagian isian yang salah, berkunci seperti di [_galat].
  final Map<String, GlobalKey> _jangkar = {};

  /// Kabar sudah ada di server (tersimpan minimal sekali).
  late bool _tersimpan = widget.kabar != null;
  bool _berubah = false;
  bool _dicoba = false;
  bool _sibuk = false;

  /// Tab Hasil terbuka. Hasil baru dimuat saat tab itu pertama dibuka, lalu tetap terpasang.
  bool _tabHasil = false;
  bool _hasilDimuat = false;

  static DateTime _menit(DateTime t) => DateTime.fromMillisecondsSinceEpoch(t.millisecondsSinceEpoch ~/ 60000 * 60000);

  bool get _umum => widget.programId == null;
  bool get _dijawab => widget.kabar?.dijawab ?? false;
  StatusKabar get _status => widget.kabar?.status ?? StatusKabar.draf;
  bool get _aktif => !widget.bacaSaja && !_sibuk;

  /// Kabar program seminar: anggotanya hanya peserta, jadi tidak ada sasaran yang dipilih.
  bool get _seminar => !_umum && widget.program != null && !widget.program!.bimbel;

  /// Survei sertifikat. Di seminar hanya untuk peserta yang tercatat hadir.
  bool get _survei => _jenis == JenisKabar.formulir && _syaratSertifikat;

  /// Kabar seminar yang tersimpan untuk peran yang tidak ada di seminar (sebelum A-217): belum sampai ke siapa pun.
  bool get _sasaranTakSampai {
    final peran = widget.kabar?.sasaran.peran ?? const <String>[];
    return _seminar && peran.isNotEmpty && !peran.contains(Kontrak.peranPeserta);
  }

  /// Terbitkan perlu menyimpan isian di layar lebih dulu.
  bool get _perluSimpan => _berubah || !_tersimpan || _bentrok || _sasaranTakSampai || _kelasHilang.isNotEmpty;

  /// Banyak pertanyaan yang terkunci karena formulir sudah dijawab.
  int get _terkunci => _dijawab ? (widget.kabar?.formulir?.pertanyaan.length ?? 0) : 0;

  /// Penjaga rute (`onExit`) untuk halaman Kabar umum. Di dalam editor program perubahan dilaporkan lewat [SaluranBerubah] dan
  /// editor yang menjaga, jadi penanda ini tidak dipakai di sana (supaya tidak ada dua dialog).
  late final PenandaSuntingan _penanda;

  @override
  void initState() {
    super.initState();
    _penanda = ref.read(suntinganBelumDisimpanProvider);
    _muatDari(widget.kabar);
  }

  /// Isi semua isian dari [k]; null = kabar baru, dimulai sekarang (jam server, dibulatkan ke menit).
  void _muatDari(Kabar? k) {
    _judul.text = k?.judul ?? '';
    _isi.text = k?.isi ?? '';
    _jenis = _umum ? JenisKabar.info : (k?.jenis ?? JenisKabar.info);
    _popup = k?.popup ?? false;
    _mulai = k == null ? _menit(ref.read(jamServerProvider).sekarang()) : k.mulai;
    _sampai = k?.sampai;
    _peran
      ..clear()
      ..addAll(k?.sasaran.peran ?? const []);
    _kelas
      ..clear()
      ..addAll(k?.sasaran.kelas ?? const []);
    _pertanyaan = [...?k?.formulir?.pertanyaan];
    _syaratSertifikat = k?.formulir?.syaratSertifikat ?? false;
    _pembangun = GlobalKey();
    _dasar = k;
    _dikirim = null;
    _bentrok = false;
    _berubah = false;
    _dicoba = false;
  }

  @override
  void didUpdateWidget(EditorKabar lama) {
    super.didUpdateWidget(lama);
    final baru = widget.kabar;
    if (baru == null) {
      if (lama.kabar != null) {
        _hilang = true;
        _tersimpan = false;
        _bentrok = false;
        _baruDimuat = false;
      }
      return;
    }
    _hilang = false;
    _tersimpan = true;
    // Editor juga dibangun ulang tanpa kabarnya berubah, mis. sesudah disimpan tetapi sebelum dokumen barunya tiba.
    if (isiKabarSama(lama.kabar, baru)) return;
    if (isiKabarSama(_dasar, baru) || isiKabarSama(_isianKini, baru) || isiKabarSama(_dikirim, baru)) {
      _dasar = baru;
      _bentrok = false;
    } else if (_berubah || _sibuk) {
      _bentrok = true;
    } else {
      _muatDari(baru);
      _baruDimuat = true;
    }
  }

  /// Isian di layar sebagai kabar, untuk [isiKabarSama].
  Kabar get _isianKini => Kabar(
    id: widget.idKabar,
    programId: widget.programId,
    judul: _judul.text,
    isi: _isi.text,
    jenis: _jenis,
    popup: _popup,
    mulai: _mulai,
    sampai: _sampai,
    sasaran: _umum ? const SasaranKabar() : _sasaran,
    formulir: _umum ? null : _formulir,
  );

  void _lapor() {
    laporBerubah(_berubah);
    if (SaluranBerubah.maybeOf(context) == null) _penanda.atur(this, _berubah, lingkup: Rute.adminKabar);
  }

  /// Perubahan sudah dibuang atau kabarnya dihapus: lepas penanda sebelum kembali ke daftar.
  void _lepas() => _penanda.lepas(this);

  @override
  void dispose() {
    _penanda.lepas(this);
    _judul.dispose();
    _isi.dispose();
    super.dispose();
  }

  void _ubah(VoidCallback f) => setState(() {
    f();
    _berubah = true;
    _baruDimuat = false;
  });

  SasaranKabar get _sasaran => _seminar
      ? const SasaranKabar()
      : SasaranKabar(
          peran: [
            for (final p in Kontrak.daftarPeran)
              if (_peran.contains(p)) p,
          ],
          kelas: [
            for (final k in widget.program?.kelas ?? _kelas.toList())
              if (_kelas.contains(k)) k,
          ],
        );

  /// Kelas sasaran yang sudah dihapus dari program. Tanpa ditahan, sasarannya diam-diam menjadi semua kelas.
  List<String> get _kelasHilang {
    final program = widget.program;
    return program == null || !program.bimbel
        ? const []
        : [
            for (final k in _kelas)
              if (!program.kelas.contains(k)) k,
          ];
  }

  FormulirKabar? get _formulir => _jenis == JenisKabar.formulir ? formulirKirim(_pertanyaan, syaratSertifikat: _syaratSertifikat) : null;

  /// Templat survei untuk jenis program ini (kosong untuk kabar umum atau bila program belum dimuat).
  List<TemplatSurvei> get _templat {
    final program = widget.program;
    return _umum || program == null ? const [] : templatSurveiUntuk(program.jenis);
  }

  /// Yang perlu diperbaiki, menurut urutannya di halaman. Kuncinya bagian isian tempat galat itu ([_jangkar]), atau
  /// `pertanyaan/{id}` untuk satu pertanyaan.
  List<({String kunci, String pesan})> _galat() {
    final g = <({String kunci, String pesan})>[];
    void tambah(String kunci, String pesan) => g.add((kunci: kunci, pesan: pesan));
    final judul = _judul.text.trim();
    if (judul.length < Kontrak.batasKabarJudulMin) tambah('judul', 'Judul kabar minimal ${Kontrak.batasKabarJudulMin} karakter.');
    if (judul.length > Kontrak.batasKabarJudulMaks) tambah('judul', 'Judul kabar paling banyak ${Kontrak.batasKabarJudulMaks} karakter.');
    if (_isi.text.length > Kontrak.batasKabarIsiMaks) tambah('isi', 'Isi kabar paling banyak ${Kontrak.batasKabarIsiMaks} karakter.');
    final mulai = _mulai;
    final sampai = _sampai;
    if (mulai == null) tambah('waktu', 'Atur waktu mulai.');
    if (mulai != null && sampai != null && !sampai.isAfter(mulai)) tambah('waktu', 'Waktu selesai harus setelah waktu mulai.');
    if (galatSasaranKabar(_sasaran) case final s?) tambah('sasaran', s);
    if (_kelasHilang case final hilang when hilang.isNotEmpty) {
      tambah('sasaran', 'Kelas ${hilang.join(', ')} sudah tidak ada di program ini. Lepas centangnya, lalu pilih sasaran lagi.');
    }
    final formulir = _formulir;
    if (formulir != null) {
      for (final p in periksaFormulirEditor(formulir)) {
        tambah(p.id == null ? 'formulir' : 'pertanyaan/${p.id}', p.pesan);
      }
    }
    final lama = widget.kabar;
    if (lama != null && mulai != null) {
      for (final pesan in galatPerubahanTerkunci(lama, jenis: _jenis, mulai: mulai, formulir: formulir, sasaran: _sasaran)) {
        tambah('terkunci', pesan);
      }
    }
    return g;
  }

  GlobalKey _j(String kunci) => _jangkar.putIfAbsent(kunci, GlobalKey.new);

  /// Buka tab Isian lalu gulir ke bagian [kunci].
  void _tunjukkan(String kunci) {
    setState(() => _tabHasil = false);
    if (kunci.startsWith('pertanyaan/')) {
      _pembangun.currentState?.tunjukkan(kunci.substring('pertanyaan/'.length));
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(tunjukkanDiLayar(_jangkar[kunci]?.currentContext)));
    }
  }

  /// True bila isiannya sah. Bila tidak, galat pertama tampil sebagai pesan dan isiannya digulir ke layar: tombol Simpan dan
  /// Terbitkan ada di puncak, sedangkan daftar lengkapnya ada di dasar formulir.
  bool _periksa() {
    final galat = _galat();
    if (galat.isEmpty) return true;
    setState(() => _dicoba = true);
    _tunjukkan(galat.first.kunci);
    tampilkanPesan(context, 'Kabar belum bisa disimpan. ${galat.first.pesan}', galat: true);
    return false;
  }

  /// Kabarnya baru diubah admin lain: tanya sebelum isian di layar menggantikannya. True bila boleh dilanjutkan.
  Future<bool> _bolehMenimpa() async {
    if (!_bentrok) return true;
    final ya = await konfirmasi(
      context,
      judul: 'Timpa perubahan admin lain?',
      isi: 'Kabar ini baru diubah admin lain. Isianmu menggantikan seluruh isinya.',
      ya: 'Timpa',
      bahaya: true,
    );
    return ya && mounted;
  }

  Future<void> _muatTerbaru() async {
    final ya = await _penanda.tanya(
      () => konfirmasi(
        context,
        judul: 'Buang perubahan?',
        isi: 'Isianmu diganti dengan versi terbaru kabar ini.',
        ya: 'Buang',
        bahaya: true,
      ),
    );
    final terbaru = widget.kabar;
    if (ya && mounted && terbaru != null) setState(() => _muatDari(terbaru));
  }

  /// Simpan ke server. True bila berhasil (atau tidak ada yang perlu disimpan).
  Future<bool> _simpan({bool tanpaPesan = false}) async {
    if (!_periksa()) return false;
    final dikirim = _isianKini;
    final sebelum = widget.kabar;
    _dikirim = dikirim;
    setState(() => _sibuk = true);
    try {
      await ref.read(fungsiBimbelProvider).simpanKabar(
        programId: widget.programId,
        id: widget.idKabar,
        judul: _judul.text.trim(),
        isi: _isi.text,
        jenis: _jenis,
        popup: _popup,
        mulai: _mulai!,
        sampai: _sampai,
        sasaran: _umum ? const SasaranKabar() : _sasaran,
        formulir: _umum ? null : _formulir,
      );
      if (!mounted) return false;
      setState(() {
        _tersimpan = true;
        _berubah = false;
        _dicoba = false;
        _hilang = false;
        _dasar = dikirim;
        // Yang datang selagi menyimpan belum tentu tertimpa, jadi pemberitahuannya tetap sampai simpanan ini terlihat.
        if (isiKabarSama(sebelum, widget.kabar)) _bentrok = false;
      });
      if (!tanpaPesan) tampilkanPesan(context, 'Kabar disimpan.');
      return true;
    } catch (e) {
      if (mounted) tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
      return false;
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _tekanSimpan() async {
    if (!_periksa() || !await _bolehMenimpa()) return;
    if (!mounted) return;
    if (_status == StatusKabar.terbit) {
      final ya = await konfirmasi(
        context,
        judul: 'Simpan perubahan?',
        isi:
            'Kabar ini sudah terbit. Perubahannya langsung terlihat oleh anggota, tetapi yang sudah membacanya tidak diberi tahu lagi. '
            'Untuk koreksi penting: Tarik, ubah, lalu Terbitkan lagi.',
        ya: 'Simpan',
      );
      if (!ya || !mounted) return;
    }
    await _simpan();
  }

  Future<void> _terbitkan() async {
    if (_perluSimpan && !_periksa()) return;
    if (_sampai case final sampai? when !sampai.isAfter(ref.read(jamServerProvider).sekarang())) {
      _tunjukkan('waktu');
      tampilkanPesan(context, 'Waktu selesai kabar ini sudah lewat. Ubah atau hapus waktu selesainya dulu.', galat: true);
      return;
    }
    if (!await _bolehMenimpa() || !mounted) return;
    final siapa = _umum
        ? 'semua akun portal'
        : _seminar
        ? (_survei ? 'peserta yang sudah tercatat hadir' : 'semua peserta yang diterima')
        : 'anggota sasaran';
    final popup = _popup ? ', dan muncul sebagai popup' : '';
    final simpan = _perluSimpan ? ' Perubahan yang belum disimpan ikut disimpan.' : '';
    final ya = await konfirmasi(
      context,
      judul: 'Terbitkan kabar?',
      isi: 'Kabar ini tampil di lonceng $siapa mulai waktu mulainya$popup.$simpan',
      ya: 'Terbitkan',
    );
    if (!ya || !mounted) return;
    if (_perluSimpan && !await _simpan(tanpaPesan: true)) return;
    if (!mounted) return;
    await _jalankan(() => ref.read(fungsiBimbelProvider).terbitkanKabar(widget.programId, widget.idKabar), 'Kabar diterbitkan.');
  }

  Future<void> _tarik() async {
    final ya = await konfirmasi(
      context,
      judul: 'Tarik kabar?',
      isi: 'Kabar tidak tampil lagi untuk anggota${_jenis == JenisKabar.formulir ? ' dan formulirnya tidak bisa diisi' : ''}. Jawaban yang sudah masuk tetap tersimpan, dan kabar bisa diterbitkan lagi.',
      ya: 'Tarik',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    await _jalankan(() => ref.read(fungsiBimbelProvider).tarikKabar(widget.programId, widget.idKabar), 'Kabar ditarik.');
  }

  Future<void> _hapus() async {
    final ya = await konfirmasi(context, judul: 'Hapus kabar?', isi: 'Kabar ini dihapus dan tidak bisa dikembalikan.', ya: 'Hapus', bahaya: true);
    if (!ya || !mounted) return;
    final ok = await _jalankan(() => ref.read(fungsiBimbelProvider).hapusKabar(widget.programId, widget.idKabar), 'Kabar dihapus.');
    if (ok && mounted) {
      _lepas();
      widget.padaSelesai();
    }
  }

  Future<bool> _jalankan(Future<Object?> Function() aksi, String berhasil) async {
    setState(() => _sibuk = true);
    try {
      await aksi();
      if (mounted) tampilkanPesan(context, berhasil);
      return true;
    } catch (e) {
      if (mounted) tampilkanPesan(context, GalatBimbel.dari(e).pesan, galat: true);
      return false;
    } finally {
      if (mounted) setState(() => _sibuk = false);
    }
  }

  Future<void> _kembali() async {
    if (_berubah) {
      final ya = await _penanda.tanya(
        () => konfirmasi(context, judul: 'Buang perubahan?', isi: 'Perubahan kabar ini belum disimpan.', ya: 'Buang', bahaya: true),
      );
      if (!ya || !mounted) return;
    }
    _lepas();
    widget.padaSelesai();
  }

  Future<void> _sisipkanPeringkat() async {
    final pid = widget.programId;
    if (pid == null) return;
    final tabel = await tampilkanDialogPeringkatTryout(context, programId: pid);
    if (tabel == null || !mounted) return;
    final hasil = sisipkanBlok(_isi.text, _isi.selection.baseOffset, tabel);
    if (hasil.teks.length > Kontrak.batasKabarIsiMaks) {
      tampilkanPesan(context, 'Isi kabar akan melebihi ${Kontrak.batasKabarIsiMaks} karakter. Kurangi jumlah peringkat atau isi lainnya.', galat: true);
      return;
    }
    _ubah(() => _isi.value = TextEditingValue(text: hasil.teks, selection: TextSelection.collapsed(offset: hasil.kursor)));
  }

  /// Pilih templat survei lalu ganti judul, isi, tampil, sasaran, dan formulir dengannya (belum disimpan).
  Future<void> _pakaiTemplat() async {
    final adaIsi = _judul.text.trim().isNotEmpty || _isi.text.trim().isNotEmpty || _pertanyaan.isNotEmpty;
    final t = await showDialog<TemplatSurvei>(
      context: context,
      builder: (context) => _DialogTemplatSurvei(templat: _templat, menimpa: adaIsi),
    );
    if (t == null || !mounted) return;
    _ubah(() {
      _judul.text = t.judul;
      _isi.text = t.isi;
      _jenis = JenisKabar.formulir;
      _popup = t.popup;
      _peran
        ..clear()
        ..addAll(t.peran);
      _kelas.clear();
      _pertanyaan = [...t.pertanyaan];
      _syaratSertifikat = t.syaratSertifikat;
      _pembangun = GlobalKey();
      _dicoba = false;
    });
    tampilkanPesan(context, 'Templat dipakai. Periksa isinya, lalu tekan Simpan.');
  }

  Future<void> _pilihMulai() async {
    final awal = _mulai ?? ref.read(jamServerProvider).sekarang();
    final t = await pilihWaktuWib(context, awal);
    if (t != null && mounted) _ubah(() => _mulai = t);
  }

  Future<void> _pilihSampai() async {
    final t = await pilihWaktuWib(context, _sampai ?? _mulai);
    if (t != null && mounted) _ubah(() => _sampai = t);
  }

  Widget _bagian(String judul, List<Widget> isi, {String? keterangan, String? kunci}) {
    final tema = Theme.of(context).textTheme;
    return Padding(
      key: kunci == null ? null : _j(kunci),
      padding: const EdgeInsets.only(top: Jarak.s5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(judul, style: tema.titleMedium),
          if (keterangan != null) ...[
            const SizedBox(height: Jarak.s1),
            Text(keterangan, style: tema.bodySmall?.copyWith(color: Warna.teksRedup)),
          ],
          const SizedBox(height: Jarak.s2),
          ...isi,
        ],
      ),
    );
  }

  static void _centang(Set<String> himpunan, String nilai, bool pilih) {
    if (pilih) {
      himpunan.add(nilai);
    } else {
      himpunan.remove(nilai);
    }
  }

  Widget _sasaranBagian() {
    if (_seminar) {
      return _bagian(
        'Sasaran',
        keterangan: _survei ? 'Formulir ini untuk peserta yang sudah tercatat hadir.' : 'Kabar ini untuk semua peserta yang diterima.',
        [
          if (_sasaranTakSampai)
            Spanduk(
              nada: Nada.peringatan,
              pesan:
                  'Kabar ini tersimpan untuk ${ringkasSasaran(widget.kabar!.sasaran)}, yang tidak ada di seminar. Tekan Simpan supaya '
                  'untuk semua peserta yang diterima.',
            ),
        ],
      );
    }
    final kelasProgram = widget.program?.bimbel ?? false ? widget.program!.kelas : const <String>[];
    final kelasHilang = _kelasHilang;
    return _bagian(
      'Sasaran',
      kunci: 'sasaran',
      keterangan: 'Kosongkan semua centang untuk semua anggota diterima. Filter kelas hanya berlaku untuk peserta.',
      [
        Wrap(
          spacing: Jarak.s2,
          children: [
            for (final p in PeranProgram.values)
              FilterChip(
                label: Text(p.label),
                selected: _peran.contains(p.nilai),
                onSelected: _aktif ? (v) => _ubah(() => _centang(_peran, p.nilai, v)) : null,
              ),
          ],
        ),
        if (kelasProgram.isNotEmpty || kelasHilang.isNotEmpty) ...[
          const SizedBox(height: Jarak.s2),
          Wrap(
            spacing: Jarak.s2,
            children: [
              for (final k in kelasProgram)
                FilterChip(
                  label: Text('Kelas $k'),
                  selected: _kelas.contains(k),
                  onSelected: _aktif ? (v) => _ubah(() => _centang(_kelas, k, v)) : null,
                ),
              for (final k in kelasHilang)
                FilterChip(
                  label: Text('Kelas $k (sudah dihapus)'),
                  selected: true,
                  onSelected: _aktif ? (_) => _ubah(() => _kelas.remove(k)) : null,
                ),
            ],
          ),
        ],
        const SizedBox(height: Jarak.s2),
        const Spanduk(
          nada: Nada.info,
          pesan:
              'Sasaran mengatur siapa yang mendapat lonceng, popup, dan formulir. Semua anggota diterima program ini tetap bisa '
              'membaca setiap kabar yang sudah terbit, jadi jangan tulis hal rahasia untuk sebagian orang saja.',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final k = widget.kabar;
    final galat = _dicoba ? _galat() : const <({String kunci, String pesan})>[];
    String? galatDi(String kunci) => galat.where((g) => g.kunci == kunci).firstOrNull?.pesan;
    final galatWaktu = galatDi('waktu');
    final aktif = _aktif;
    final statusTampil = labelStatusKabar(_status, _mulai, ref.watch(sekarangMenitProvider), sampai: _sampai);
    _lapor();
    final adaHasil = !_umum && k != null && k.berformulir;
    // Kabar yang dihapus atau diganti menjadi info selagi tab Hasil terbuka: tabnya hilang, jadi isiannya yang tampil.
    final tabHasil = adaHasil && _tabHasil;
    final bilah = BilahAksi(
      atas: true,
      maks: _lebarIsi,
      sibuk: _sibuk,
      keterangan: Wrap(
        spacing: Jarak.s2,
        runSpacing: Jarak.s1,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton.icon(onPressed: _sibuk ? null : () => unawaited(_kembali()), icon: const Icon(Icons.arrow_back), label: const Text('Daftar kabar')),
          Label(_tersimpan ? statusTampil : 'Belum disimpan', nada: statusTampil == StatusKabar.terbit.label ? Nada.sukses : null),
        ],
      ),
      aksi: [
        FilledButton.icon(onPressed: aktif ? () => unawaited(_tekanSimpan()) : null, icon: const Icon(Icons.save_outlined), label: const Text('Simpan')),
        if (_status != StatusKabar.terbit)
          OutlinedButton.icon(onPressed: aktif ? () => unawaited(_terbitkan()) : null, icon: const Icon(Icons.campaign_outlined), label: const Text('Terbitkan')),
        if (_tersimpan && _status == StatusKabar.terbit)
          OutlinedButton.icon(onPressed: aktif ? () => unawaited(_tarik()) : null, icon: const Icon(Icons.unpublished_outlined), label: const Text('Tarik')),
      ],
    );
    final isian = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_hilang && !_sibuk) ...[
          Spanduk(
            nada: Nada.peringatan,
            umumkan: true,
            pesan: widget.bacaSaja
                ? 'Kabar ini sudah dihapus admin lain.'
                : 'Kabar ini sudah dihapus admin lain. Kalau kamu menekan Simpan, kabar ini dibuat lagi sebagai draf.',
          ),
          const SizedBox(height: Jarak.s3),
        ],
        if (_bentrok) ...[
          Spanduk(
            nada: Nada.peringatan,
            umumkan: true,
            pesan: 'Kabar ini baru diubah admin lain. Kalau kamu menyimpan, perubahannya tertimpa.',
            aksi: OutlinedButton(onPressed: aktif ? () => unawaited(_muatTerbaru()) : null, child: const Text('Muat versi terbaru')),
          ),
          const SizedBox(height: Jarak.s3),
        ],
        if (_baruDimuat) ...[
          const Spanduk(nada: Nada.info, umumkan: true, pesan: 'Kabar ini baru diperbarui admin lain. Isian di bawah sudah versi terbarunya.'),
          const SizedBox(height: Jarak.s3),
        ],
        if (k != null && k.penerimaan) ...[
          const Spanduk(
            nada: Nada.info,
            pesan: 'Ini pesan penerimaan. Ubah, aktifkan, atau nonaktifkan dari langkah Pendaftaran, tab peran yang sama. Tanggapan bisa dilihat di tab Hasil.',
          ),
          const SizedBox(height: Jarak.s3),
        ],
        if (k != null && (k.otomatis || k.berformulir))
          Padding(
            padding: const EdgeInsets.only(bottom: Jarak.s1),
            child: Wrap(
              spacing: Jarak.s2,
              runSpacing: Jarak.s2,
              children: [
                if (k.otomatis) const Label('Otomatis dari jadwal', ikon: Icons.event_repeat),
                if (k.berformulir) Label('${k.jumlahJawaban} jawaban', ikon: Icons.assignment_turned_in_outlined),
              ],
            ),
          ),
        if (!_umum && !_dijawab && _templat.isNotEmpty) ...[
          const SizedBox(height: Jarak.s3),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: aktif ? () => unawaited(_pakaiTemplat()) : null,
              icon: const Icon(Icons.poll_outlined),
              label: const Text('Pakai templat survei'),
            ),
          ),
        ],
        if (_dijawab) ...[
          SizedBox(key: _j('terkunci'), height: Jarak.s3),
          const Spanduk(
            nada: Nada.peringatan,
            pesan:
                'Formulir ini sudah dijawab. Jenis, waktu mulai, syarat sertifikat, dan pertanyaan lama terkunci; teks pertanyaan, keterangan, dan '
                'label opsinya masih bisa diubah. Pertanyaan baru hanya bisa ditambahkan di akhir dan tidak wajib. Sasaran hanya '
                'bisa diperluas. Kabar yang sudah dijawab tidak bisa dihapus; tarik saja.',
          ),
        ],
        if (_umum) ...[
          const SizedBox(height: Jarak.s3),
          const Spanduk(nada: Nada.info, pesan: 'Kabar umum tampil untuk semua akun portal yang sudah berprofil. Kabar umum hanya berupa info, tanpa formulir.'),
        ],
        _bagian('Isi', [
          TextField(
            key: _j('judul'),
            controller: _judul,
            enabled: aktif,
            maxLength: Kontrak.batasKabarJudulMaks,
            decoration: InputDecoration(labelText: 'Judul', errorText: galatDi('judul'), errorMaxLines: 3),
            onChanged: (_) => _ubah(() {}),
          ),
          const SizedBox(height: Jarak.s2),
          EditorMarkdown(key: _j('isi'), controller: _isi, label: 'Isi kabar', maks: Kontrak.batasKabarIsiMaks, aktif: aktif, padaUbah: () => _ubah(() {})),
          // Seminar tidak punya tryout.
          if (widget.program?.bimbel ?? false)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: aktif ? () => unawaited(_sisipkanPeringkat()) : null,
                icon: const Icon(Icons.leaderboard_outlined),
                label: const Text('Sisipkan peringkat tryout'),
              ),
            ),
        ]),
        _bagian('Tampil', [
          if (!_umum)
            SegmentedButton<JenisKabar>(
              segments: [for (final j in JenisKabar.values) ButtonSegment(value: j, label: Text(j.label))],
              selected: {_jenis},
              onSelectionChanged: aktif && !_dijawab ? (s) => _ubah(() => _jenis = s.first) : null,
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tampilkan sebagai popup'),
            subtitle: Text(
              _jenis == JenisKabar.formulir
                  ? 'Formulir muncul setiap anggota membuka portal sampai diisi. Anggota bisa menekan Nanti.'
                  : 'Muncul sekali sampai anggota menekan Mengerti.',
            ),
            value: _popup,
            onChanged: aktif ? (v) => _ubah(() => _popup = v) : null,
          ),
          Wrap(
            key: _j('waktu'),
            spacing: Jarak.s3,
            runSpacing: Jarak.s2,
            children: [
              TombolWaktu(label: 'Mulai', nilai: _mulai, aktif: aktif && !_dijawab, padaPilih: () => unawaited(_pilihMulai())),
              TombolWaktu(
                label: 'Selesai',
                nilai: _sampai,
                aktif: aktif,
                padaPilih: () => unawaited(_pilihSampai()),
                padaHapus: _sampai == null ? null : () => _ubah(() => _sampai = null),
              ),
            ],
          ),
          const SizedBox(height: Jarak.s1),
          if (galatWaktu != null) Text(galatWaktu, style: tema.bodySmall?.copyWith(color: Warna.salah)),
          Text('Waktu dalam WIB. Tanpa waktu selesai, kabar tampil terus dan formulir tetap dibuka.', style: tema.bodySmall?.copyWith(color: Warna.teksRedup)),
          if (!_umum && _survei && _sampai != null) ...[
            const SizedBox(height: Jarak.s2),
            const Spanduk(
              nada: Nada.peringatan,
              pesan:
                  'Orang yang belum mengisi sampai waktu selesai tidak bisa membuka sertifikatnya sampai waktu ini diperpanjang. '
                  'Sebaiknya kosongkan waktu selesai untuk survei sertifikat.',
            ),
          ],
        ]),
        if (!_umum) _sasaranBagian(),
        if (!_umum && _jenis == JenisKabar.formulir)
          _bagian('Formulir', kunci: 'formulir', keterangan: 'Paling banyak ${Kontrak.batasKabarPertanyaanMaks} pertanyaan dan ${Kontrak.batasKabarBerkasMaks} unggah berkas.', [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Wajib diisi sebelum sertifikat dibuka'),
              subtitle: Text(
                (_seminar
                        ? 'Hanya tampil untuk peserta yang sudah tercatat hadir, dan wajib diisi sebelum sertifikatnya dibuka.'
                        : 'Selama kabar ini terbit, anggota sasaran baru bisa membuka sertifikat program setelah mengisi formulir ini. '
                              'Cocok untuk survei di akhir program.') +
                    (_dijawab ? ' Terkunci karena formulir sudah dijawab.' : ''),
              ),
              value: _syaratSertifikat,
              onChanged: aktif && !_dijawab ? (v) => _ubah(() => _syaratSertifikat = v) : null,
            ),
            if (_syaratSertifikat && (widget.program?.sertifikat?.terbuka ?? false) && _status != StatusKabar.terbit) ...[
              const SizedBox(height: Jarak.s1),
              const Spanduk(
                nada: Nada.info,
                pesan: 'Sertifikat program ini sudah bisa dibuka. Orang yang sudah membukanya tidak akan diminta mengisi survei ini.',
              ),
            ],
            const SizedBox(height: Jarak.s2),
            PembangunFormulir(
              key: _pembangun,
              awal: _pertanyaan,
              terkunci: _terkunci,
              sudahDijawab: _dijawab,
              tampilkanGalat: _dicoba,
              aktif: aktif,
              padaUbah: (p) => _ubah(() => _pertanyaan = p),
            ),
          ]),
        if (galat.isNotEmpty) ...[const SizedBox(height: Jarak.s4), DaftarGalat([for (final g in galat) g.pesan])],
        if (_tersimpan) ...[
          const SizedBox(height: Jarak.s5),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: aktif && !_dijawab ? () => unawaited(_hapus()) : null,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Hapus'),
            ),
          ),
        ],
      ],
    );
    return IsiBerbilah(
      kepala: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          bilah,
          if (adaHasil)
            Lebar(
              maks: _lebarIsi,
              padding: EdgeInsets.symmetric(horizontal: Jarak.tepi(context)),
              child: TabBagian(
                awalanKunci: 'kabar',
                terpilih: tabHasil ? 1 : 0,
                padaPilih: (i) => setState(() {
                  _tabHasil = i == 1;
                  if (_tabHasil) _hasilDimuat = true;
                }),
                tab: [
                  const ItemTabBagian(id: 'isian', label: 'Isian'),
                  ItemTabBagian(id: 'hasil', label: 'Hasil (${k.jumlahJawaban} jawaban)'),
                ],
              ),
            ),
        ],
      ),
      isi: Padding(
        padding: const EdgeInsets.only(top: Jarak.s3),
        child: Lebar(
          maks: _lebarIsi,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Isian tetap terpasang saat tab Hasil dibuka: kolom, pembangun formulir, dan perubahannya tidak hilang.
              Offstage(offstage: tabHasil, child: TickerMode(enabled: !tabHasil, child: isian)),
              if (adaHasil && _hasilDimuat)
                Offstage(
                  offstage: !tabHasil,
                  child: TickerMode(enabled: tabHasil, child: HasilKabarAdmin(programId: widget.programId!, kabar: k)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pilihan templat survei. Mengembalikan templat yang dipilih, atau null bila batal.
class _DialogTemplatSurvei extends StatelessWidget {
  const _DialogTemplatSurvei({required this.templat, required this.menimpa});

  final List<TemplatSurvei> templat;

  /// Editor sudah berisi: beri tahu bahwa isinya akan diganti.
  final bool menimpa;

  static String _sasaran(TemplatSurvei t) =>
      t.peran.isEmpty ? 'semua anggota' : t.peran.map((p) => PeranProgram.dari(p).label.toLowerCase()).join(' dan ');

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return AlertDialog(
      title: const Text('Pilih templat survei'),
      scrollable: true,
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Templat mengisi judul, isi, popup, sasaran, dan pertanyaan formulir. Semuanya masih bisa diubah sebelum disimpan.',
              style: tema.bodyMedium,
            ),
            if (menimpa) ...[
              const SizedBox(height: Jarak.s2),
              const Spanduk(nada: Nada.peringatan, pesan: 'Judul, isi, sasaran, dan pertanyaan yang sudah diisi akan diganti.'),
            ],
            const SizedBox(height: Jarak.s2),
            for (final t in templat)
              ListTile(
                key: ValueKey('templat-${t.nama}'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.poll_outlined),
                title: Text(t.nama),
                subtitle: Text('${t.ringkas} ${t.pertanyaan.length} pertanyaan, untuk ${_sasaran(t)}.'),
                onTap: () => Navigator.of(context).pop(t),
              ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal'))],
    );
  }
}
