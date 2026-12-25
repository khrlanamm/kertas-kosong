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

  late final TextEditingController _judul = TextEditingController(text: widget.kabar?.judul ?? '');
  late final TextEditingController _isi = TextEditingController(text: widget.kabar?.isi ?? '');
  late JenisKabar _jenis = widget.programId == null ? JenisKabar.info : (widget.kabar?.jenis ?? JenisKabar.info);
  late bool _popup = widget.kabar?.popup ?? false;
  /// Kabar baru dimulai sekarang (jam server, dibulatkan ke menit).
  late DateTime? _mulai = widget.kabar == null ? _menit(ref.read(jamServerProvider).sekarang()) : widget.kabar!.mulai;
  late DateTime? _sampai = widget.kabar?.sampai;
  late final Set<String> _peran = {...?widget.kabar?.sasaran.peran};
  late final Set<String> _kelas = {...?widget.kabar?.sasaran.kelas};
  late List<PertanyaanKabar> _pertanyaan = [...?widget.kabar?.formulir?.pertanyaan];
  late bool _syaratSertifikat = widget.kabar?.formulir?.syaratSertifikat ?? false;

  /// Naik setiap templat dipakai: pembangun formulir dipasang ulang dengan pertanyaan templat.
  int _putaranTemplat = 0;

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

  /// Banyak pertanyaan yang terkunci karena formulir sudah dijawab.
  int get _terkunci => _dijawab ? (widget.kabar?.formulir?.pertanyaan.length ?? 0) : 0;

  /// Penjaga rute (`onExit`) untuk halaman Kabar umum. Di dalam editor program perubahan dilaporkan lewat [SaluranBerubah] dan
  /// editor yang menjaga, jadi penanda ini tidak dipakai di sana (supaya tidak ada dua dialog).
  late final PenandaSuntingan _penanda;

  @override
  void initState() {
    super.initState();
    _penanda = ref.read(suntinganBelumDisimpanProvider);
  }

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
  });

  SasaranKabar get _sasaran => SasaranKabar(
    peran: [
      for (final p in Kontrak.daftarPeran)
        if (_peran.contains(p)) p,
    ],
    kelas: [
      for (final k in widget.program?.kelas ?? const <String>[])
        if (_kelas.contains(k)) k,
    ],
  );

  FormulirKabar? get _formulir => _jenis == JenisKabar.formulir ? formulirKirim(_pertanyaan, syaratSertifikat: _syaratSertifikat) : null;

  /// Templat survei untuk jenis program ini (kosong untuk kabar umum atau bila program belum dimuat).
  List<TemplatSurvei> get _templat {
    final program = widget.program;
    return _umum || program == null ? const [] : templatSurveiUntuk(program.jenis);
  }

  List<String> _galat() {
    final g = <String>[];
    final judul = _judul.text.trim();
    if (judul.length < Kontrak.batasKabarJudulMin) g.add('Judul kabar minimal ${Kontrak.batasKabarJudulMin} karakter.');
    if (judul.length > Kontrak.batasKabarJudulMaks) g.add('Judul kabar paling banyak ${Kontrak.batasKabarJudulMaks} karakter.');
    if (_isi.text.length > Kontrak.batasKabarIsiMaks) g.add('Isi kabar paling banyak ${Kontrak.batasKabarIsiMaks} karakter.');
    final mulai = _mulai;
    final sampai = _sampai;
    if (mulai == null) g.add('Atur waktu mulai.');
    if (mulai != null && sampai != null && !sampai.isAfter(mulai)) g.add('Waktu selesai harus setelah waktu mulai.');
    final formulir = _formulir;
    if (formulir != null) g.addAll(galatFormulirEditor(formulir));
    final sasaran = galatSasaranKabar(_sasaran);
    if (sasaran != null) g.add(sasaran);
    final lama = widget.kabar;
    if (lama != null && mulai != null) g.addAll(galatPerubahanTerkunci(lama, jenis: _jenis, mulai: mulai, formulir: formulir, sasaran: _sasaran));
    return g;
  }

  /// True bila isiannya sah. Bila tidak, galat pertama tampil sebagai pesan: daftar lengkapnya ada di dasar formulir, di luar
  /// layar, sedangkan tombol Simpan dan Terbitkan ada di puncak.
  bool _periksa() {
    final galat = _galat();
    if (galat.isEmpty) return true;
    setState(() {
      _dicoba = true;
      _tabHasil = false;
    });
    tampilkanPesan(context, 'Kabar belum bisa disimpan. ${galat.first}', galat: true);
    return false;
  }

  /// Simpan ke server. True bila berhasil (atau tidak ada yang perlu disimpan).
  Future<bool> _simpan({bool tanpaPesan = false}) async {
    setState(() => _dicoba = true);
    if (!_periksa()) return false;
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
    if (!_periksa()) return;
    if (_status == StatusKabar.terbit) {
      final ya = await konfirmasi(
        context,
        judul: 'Simpan perubahan?',
        isi: 'Kabar ini sudah terbit. Perubahannya langsung terlihat oleh anggota.',
        ya: 'Simpan',
      );
      if (!ya || !mounted) return;
    }
    await _simpan();
  }

  Future<void> _terbitkan() async {
    if ((_berubah || !_tersimpan) && !_periksa()) return;
    final siapa = _umum ? 'semua akun portal' : 'anggota sasaran';
    final popup = _popup ? ', dan muncul sebagai popup' : '';
    final simpan = _berubah || !_tersimpan ? ' Perubahan yang belum disimpan ikut disimpan.' : '';
    final ya = await konfirmasi(
      context,
      judul: 'Terbitkan kabar?',
      isi: 'Kabar ini tampil di lonceng $siapa mulai waktu mulainya$popup.$simpan',
      ya: 'Terbitkan',
    );
    if (!ya || !mounted) return;
    if ((_berubah || !_tersimpan) && !await _simpan(tanpaPesan: true)) return;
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
      _putaranTemplat++;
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

  Widget _bagian(String judul, List<Widget> isi, {String? keterangan}) {
    final tema = Theme.of(context).textTheme;
    return Padding(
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
    final kelasProgram = widget.program?.bimbel ?? false ? widget.program!.kelas : const <String>[];
    return _bagian(
      'Sasaran',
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
        if (kelasProgram.isNotEmpty) ...[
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
    final galat = _dicoba ? _galat() : const <String>[];
    final aktif = _aktif;
    final statusTampil = labelStatusKabar(_status, _mulai, ref.watch(sekarangMenitProvider));
    _lapor();
    final adaHasil = !_umum && k != null && k.berformulir;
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
          const SizedBox(height: Jarak.s3),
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
            controller: _judul,
            enabled: aktif,
            maxLength: Kontrak.batasKabarJudulMaks,
            decoration: const InputDecoration(labelText: 'Judul'),
            onChanged: (_) => _ubah(() {}),
          ),
          const SizedBox(height: Jarak.s2),
          EditorMarkdown(controller: _isi, label: 'Isi kabar', maks: Kontrak.batasKabarIsiMaks, aktif: aktif, padaUbah: () => _ubah(() {})),
          if (!_umum)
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
          Text('Waktu dalam WIB. Tanpa waktu selesai, kabar tampil terus dan formulir tetap dibuka.', style: tema.bodySmall?.copyWith(color: Warna.teksRedup)),
        ]),
        if (!_umum) _sasaranBagian(),
        if (!_umum && _jenis == JenisKabar.formulir)
          _bagian('Formulir', keterangan: 'Paling banyak ${Kontrak.batasKabarPertanyaanMaks} pertanyaan dan ${Kontrak.batasKabarBerkasMaks} unggah berkas.', [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Wajib diisi sebelum sertifikat dibuka'),
              subtitle: Text(
                'Selama kabar ini terbit, anggota sasaran baru bisa membuka sertifikat program setelah mengisi formulir ini. '
                'Cocok untuk survei di akhir program.${_dijawab ? ' Terkunci karena formulir sudah dijawab.' : ''}',
              ),
              value: _syaratSertifikat,
              onChanged: aktif && !_dijawab ? (v) => _ubah(() => _syaratSertifikat = v) : null,
            ),
            const SizedBox(height: Jarak.s2),
            PembangunFormulir(
              key: ValueKey('pembangun-$_putaranTemplat'),
              awal: _pertanyaan,
              terkunci: _terkunci,
              aktif: aktif,
              padaUbah: (p) => _ubah(() => _pertanyaan = p),
            ),
          ]),
        if (galat.isNotEmpty) ...[const SizedBox(height: Jarak.s4), DaftarGalat(galat)],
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        bilah,
        if (adaHasil)
          Lebar(
            maks: _lebarIsi,
            padding: EdgeInsets.symmetric(horizontal: Jarak.tepi(context)),
            child: TabBagian(
              awalanKunci: 'kabar',
              terpilih: _tabHasil ? 1 : 0,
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
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(top: Jarak.s3, bottom: Jarak.s10),
            children: [
              Lebar(
                maks: _lebarIsi,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Isian tetap terpasang saat tab Hasil dibuka: kolom, pembangun formulir, dan perubahannya tidak hilang.
                    Offstage(offstage: _tabHasil, child: TickerMode(enabled: !_tabHasil, child: isian)),
                    if (adaHasil && _hasilDimuat)
                      Offstage(
                        offstage: !_tabHasil,
                        child: TickerMode(enabled: _tabHasil, child: HasilKabarAdmin(programId: widget.programId!, kabar: k)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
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
