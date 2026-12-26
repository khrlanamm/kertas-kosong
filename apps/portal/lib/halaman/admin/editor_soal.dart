import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/batas_tulis.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../rute_bimbel/buka_halaman.dart' show tungguTeratas;
import '../../rute_bimbel/rute_path.dart';
import '../../tema.dart';
import '../../util/angka_isian.dart';
import '../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../util/teks_soal.dart';
import '../../util/template.dart';
import '../../widget/bilah_nomor.dart';
import '../../widget/editor_konten.dart';
import '../../widget/jawaban.dart';
import '../../widget/kartu_bacaan.dart';
import '../../widget/konten.dart';
import '../../widget/spanduk.dart';
import '../../widget/spanduk_tertunda.dart';
import '../../widget/umum.dart';
import 'dialog_stimulus.dart';
import 'kisi_soal_tryout.dart';
import 'status_tryout.dart';

/// Tambah atau ubah satu soal. [soalId] "baru" untuk soal baru.
class HalamanEditorSoal extends ConsumerStatefulWidget {
  const HalamanEditorSoal({super.key, required this.ujianId, required this.soalId, this.subtesId, this.bacaanId, this.tipe});

  final String ujianId;
  final String soalId;
  final String? subtesId;

  /// Bacaan dan tipe untuk soal baru, terbawa dari soal yang baru disimpan dengan "Simpan & tambah lagi".
  final String? bacaanId;
  final String? tipe;

  @override
  ConsumerState<HalamanEditorSoal> createState() => _HalamanEditorSoalState();
}

/// Satu baris teks berid (pilihan jawaban atau pernyataan) beserta pengendali kolomnya.
class BarisTeks {
  BarisTeks(this.id, String teks) : c = TextEditingController(text: teks);

  final String id;
  final TextEditingController c;
}

/// Keadaan formulir soal yang dipakai bersama editor tryout dan editor bank soal: tipe, pertanyaan, pilihan, kunci,
/// pembahasan. Setiap perubahan memberi tahu pendengar dan menandai [berubah]. Pemilik wajib memanggil [dispose].
class KontrolSoal extends ChangeNotifier {
  TipeSoal tipe = TipeSoal.pg;
  final teks = TextEditingController();
  final pembahasan = TextEditingController();
  final List<BarisTeks> opsi = [];
  final List<BarisTeks> pernyataan = [];
  List<String> labelBs = const ['Benar', 'Salah'];
  String? kunciPg;
  final Set<String> kunciPgk = {};
  final Map<String, bool> kunciBs = {};
  final isian = TextEditingController();
  bool isianAngka = true;
  final toleransi = TextEditingController(text: '0');

  bool _disunting = false;
  int _unggahan = 0;
  bool _dibuang = false;

  /// Ada perubahan sejak dimuat atau terakhir disimpan. Gambar yang masih dikirim ikut dihitung: ia belum ada di isi soal.
  bool get berubah => _disunting || mengunggah;
  set berubah(bool ya) => _disunting = ya;

  /// Masih ada gambar yang dikirim dari salah satu kolomnya. Soal yang disimpan sekarang tidak memuat gambar itu.
  bool get mengunggah => _unggahan > 0;

  /// Untuk [EditorKonten.onUnggah]: satu gambar mulai atau selesai dikirim. Boleh dipanggil sesudah kontrolnya dibuang.
  void catatUnggahan(bool mulai) {
    if (_dibuang) return;
    _unggahan += mulai ? 1 : -1;
    notifyListeners();
  }

  /// Isi kolom kosong untuk soal baru: lima pilihan A-E dan tiga pernyataan.
  void siapkanBaru() {
    for (var i = 0; i < 5; i++) {
      opsi.add(BarisTeks(String.fromCharCode(97 + i), ''));
    }
    pernyataan.addAll([BarisTeks(idAcak('p'), ''), BarisTeks(idAcak('p'), ''), BarisTeks(idAcak('p'), '')]);
  }

  /// Isi dari soal yang sudah ada. Tidak menandai perubahan dan tidak memberi tahu pendengar.
  void isiDari(Soal s) {
    tipe = s.tipe;
    teks.text = s.teks;
    pembahasan.text = s.pembahasan;
    opsi.addAll(s.opsi.map((o) => BarisTeks(o.id, o.teks)));
    if (opsi.isEmpty) {
      for (var i = 0; i < 5; i++) {
        opsi.add(BarisTeks(String.fromCharCode(97 + i), ''));
      }
    }
    pernyataan.addAll(s.pernyataan.map((p) => BarisTeks(p.id, p.teks)));
    if (pernyataan.isEmpty) pernyataan.addAll([BarisTeks(idAcak('p'), ''), BarisTeks(idAcak('p'), '')]);
    labelBs = s.labelBs;
    kunciPg = s.kunciPg;
    kunciPgk.addAll(s.kunciPgk);
    kunciBs.addAll(s.kunciBs);
    isian.text = s.kunciIsian.jawaban.join('\n');
    isianAngka = s.tipe == TipeSoal.isian ? s.kunciIsian.numerik : true;
    toleransi.text = tulisAngkaRingkas(s.kunciIsian.toleransi);
  }

  /// Isi kolom Toleransi (kosong berarti 0), atau null bila tidak terbaca, bermakna ganda, atau negatif.
  double? get _nilaiToleransi {
    if (toleransi.text.trim().isEmpty) return 0;
    return switch (bacaAngkaIsian(toleransi.text)) {
      [final x] when x >= 0 => x,
      _ => null,
    };
  }

  /// Pesan bila kolom Toleransi tampil dan isinya tidak bisa dipakai. Wajib diperiksa sebelum menyimpan: [bentuk] hanya membawa
  /// angka, jadi `Soal.periksa` tidak bisa membedakan toleransi 0 dari yang gagal dibaca.
  String? get galatToleransi =>
      tipe == TipeSoal.isian && isianAngka && _nilaiToleransi == null ? 'Toleransi harus berupa angka 0 atau lebih.' : null;

  /// Tandai berubah dan beri tahu pendengar (dipanggil setiap kali isian berubah, supaya pratinjau ikut diperbarui).
  void tandai() {
    berubah = true;
    notifyListeners();
  }

  /// Jalankan [ubah] lalu [tandai].
  void ubah(VoidCallback ubah) {
    ubah();
    tandai();
  }

  /// Soal dari isi formulir saat ini; [id], [subtesId], [urutan], dan [stimulusId] ditentukan pemilik formulir.
  Soal bentuk({required String id, required String subtesId, required int urutan, String? stimulusId}) => Soal(
    id: id,
    subtesId: subtesId,
    urutan: urutan,
    tipe: tipe,
    stimulusId: stimulusId,
    teks: teks.text.trim(),
    opsi: opsi.map((o) => Opsi(o.id, o.c.text.trim())).toList(),
    pernyataan: pernyataan.map((p) => Opsi(p.id, p.c.text.trim())).toList(),
    labelBs: labelBs,
    kunciPg: kunciPg,
    kunciPgk: opsi.map((o) => o.id).where(kunciPgk.contains).toList(),
    kunciBs: {
      for (final p in pernyataan)
        if (kunciBs.containsKey(p.id)) p.id: kunciBs[p.id]!,
    },
    kunciIsian: KunciIsian(
      jawaban: isian.text.split('\n').map((j) => j.trim()).where((j) => j.isNotEmpty).toList(),
      numerik: isianAngka,
      toleransi: _nilaiToleransi ?? 0,
    ),
    pembahasan: pembahasan.text.trim(),
  );

  @override
  void dispose() {
    _dibuang = true;
    for (final c in [teks, pembahasan, isian, toleransi, ...opsi.map((o) => o.c), ...pernyataan.map((p) => p.c)]) {
      c.dispose();
    }
    super.dispose();
  }
}

class _HalamanEditorSoalState extends ConsumerState<HalamanEditorSoal> {
  bool _siap = false;
  bool _sibuk = false;

  /// Simpanannya menunggu koneksi. Formulirnya tetap terkunci ([_sibuk]), tetapi halamannya boleh ditinggalkan.
  bool _tertunda = false;
  String? _galat;

  late String _subtesId;
  int _urutan = 0;
  String? _stimulusId;
  final _kontrol = KontrolSoal();
  late final PenandaSuntingan _penanda;

  bool get _baru => widget.soalId == 'baru';

  /// Ada perubahan yang hilang bila halaman ini ditinggalkan. Yang tertunda tidak hilang: terkirim sendiri.
  bool get _berubah => _kontrol.berubah && !_tertunda;

  static const _tidakDitemukan = 'Soal tidak ditemukan.';
  static const _dihapus = 'Soal ini sudah dihapus admin lain. Salin isinya bila masih perlu, lalu tutup.';

  @override
  void initState() {
    super.initState();
    _penanda = ref.read(suntinganBelumDisimpanProvider);
    _kontrol.addListener(_perbarui);
    _muat();
  }

  void _perbarui() {
    // Penjaga rute (onExit di rute.dart) membaca tanda ini untuk Back peramban dan menu admin. Lingkupnya rute soal ini
    // (sama dengan matchedLocation-nya), supaya onExit editor tryout di rute induk tidak ikut bertanya.
    _penanda.atur(this, _berubah, lingkup: Rute.adminUjianSoal(widget.ujianId, widget.soalId));
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _penanda.lepas(this);
    _kontrol
      ..removeListener(_perbarui)
      ..dispose();
    super.dispose();
  }

  Future<void> _muat() async {
    if (_galat != null) setState(() => _galat = null);
    try {
      if (_baru) {
        _subtesId = widget.subtesId ?? '';
        final semua = await ref.read(repoProvider).pantauSoal(widget.ujianId).first;
        final di = semua.where((s) => s.subtesId == _subtesId);
        _urutan = di.isEmpty ? 1 : di.map((s) => s.urutan).reduce((a, b) => a > b ? a : b) + 1;
        final bacaanId = widget.bacaanId;
        if (bacaanId != null) {
          final bacaan = await ref.read(repoProvider).pantauStimulus(widget.ujianId).first;
          if (bacaan.any((b) => b.id == bacaanId && b.subtesId == _subtesId)) _stimulusId = bacaanId;
        }
        _kontrol.siapkanBaru();
        if (widget.tipe case final tipe?) _kontrol.tipe = TipeSoal.dari(tipe);
      } else {
        final s = await ref.read(repoProvider).ambilSoal(widget.ujianId, widget.soalId);
        if (s == null) {
          setState(() => _galat = _tidakDitemukan);
          return;
        }
        _subtesId = s.subtesId;
        _urutan = s.urutan;
        _stimulusId = s.stimulusId;
        _kontrol.isiDari(s);
      }
      setState(() => _siap = true);
    } catch (e) {
      if (mounted) setState(() => _galat = GalatBimbel.dari(e).pesan);
    }
  }

  Soal _bentukSoal() => _kontrol.bentuk(id: _baru ? '' : widget.soalId, subtesId: _subtesId, urutan: _urutan, stimulusId: _stimulusId);

  /// Simpan soal. [lanjut] membuka soal baru berikutnya, [keSoal] membuka soal itu; selain itu kembali ke daftar soal.
  Future<void> _simpan({bool lanjut = false, String? keSoal}) async {
    final soal = _bentukSoal();
    final masalah = soal.periksa() ?? _kontrol.galatToleransi ?? masalahGambarLuar(soal.semuaIsi);
    if (masalah != null) {
      tampilkanPesan(context, masalah, galat: true);
      return;
    }
    setState(() => _sibuk = true);
    try {
      await tungguTulis(
        () => ref.read(repoProvider).simpanSoal(widget.ujianId, soal),
        tertunda: () {
          if (!mounted) return;
          _tertunda = true;
          _perbarui();
        },
        disampaikan: () => mounted,
      );
      if (!mounted) return;
      // Sudah tersimpan: penjaga rute tidak perlu bertanya saat kembali ke daftar soal.
      _kontrol.berubah = false;
      _penanda.lepas(this);
      setState(() => _tertunda = false);
      tampilkanPesan(context, 'Soal tersimpan.');
      if (!await tungguTeratas(context) || !mounted) return;
      if (lanjut) {
        // Tanpa entri riwayat baru: Back dari formulir berikutnya menuju daftar soal, sehingga penjaga rute sempat bertanya. Antara
        // dua alamat `soal/baru`, go_router tidak memanggil onExit dan isian hilang tanpa pertanyaan.
        Router.neglect(
          context,
          () => context.go(
            Uri(
              path: Rute.adminUjianSoal(widget.ujianId, 'baru'),
              queryParameters: {
                'subtes': _subtesId,
                'tipe': soal.tipe.name,
                'bacaan': ?soal.stimulusId,
                'n': '${DateTime.now().millisecondsSinceEpoch}',
              },
            ).toString(),
          ),
        );
      } else if (keSoal != null) {
        context.go(Rute.adminUjianSoal(widget.ujianId, keSoal));
      } else {
        context.go('/admin/ujian/${widget.ujianId}?tab=soal&subtes=$_subtesId');
      }
    } catch (e) {
      if (mounted) {
        final sempatTertunda = _tertunda;
        _sibuk = _tertunda = false;
        _perbarui();
        tampilkanPesan(
          context,
          GalatBimbel.dari(e).kode == 'not-found' ? _dihapus : pesanGagal('Gagal menyimpan', e),
          galat: true,
          // Jawabannya bisa datang saat halaman ini sedang tidak dilihat.
          menetap: sempatTertunda,
        );
      }
    }
  }

  Future<void> _kembali() => _tinggalkan('/admin/ujian/${widget.ujianId}?tab=soal&subtes=$_subtesId');

  /// Pindah ke [alamat]. Perubahan yang belum disimpan ditanyakan dulu.
  Future<void> _tinggalkan(String alamat) async {
    if (_berubah) {
      final ya = await _penanda.tanya(
        () => konfirmasi(
          context,
          judul: 'Buang perubahan?',
          isi: 'Perubahan pada soal ini belum disimpan.',
          ya: 'Buang',
          bahaya: true,
        ),
      );
      if (!ya || !mounted) return;
      // Sudah dikonfirmasi di sini: penjaga rute tidak perlu bertanya lagi.
      _kontrol.berubah = false;
      _penanda.lepas(this);
    }
    if (!mounted) return;
    context.go(alamat);
  }

  Future<void> _bukaNomor(List<Soal> soal, String judul) async {
    final s = await showModalBottomSheet<Soal>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (konteks) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Jarak.s4, 0, Jarak.s4, Jarak.s6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(judul, style: Theme.of(konteks).textTheme.titleMedium),
            const SizedBox(height: Jarak.s3),
            KisiSoalTryout(soal: soal, aktifId: widget.soalId, padaPilih: (s) => Navigator.pop(konteks, s)),
          ],
        ),
      ),
    );
    if (s != null && s.id != widget.soalId && mounted) await _tinggalkan(Rute.adminUjianSoal(widget.ujianId, s.id));
  }

  @override
  Widget build(BuildContext context) {
    if (_galat != null) {
      return Scaffold(
        appBar: AppBar(leading: BackButton(onPressed: () => context.go(Rute.adminUjianDetail(widget.ujianId, tab: 'soal')))),
        // "Soal tidak ditemukan" tidak berubah bila dimuat ulang; galat lain (jaringan, izin) bisa dicoba lagi.
        body: PesanGalat(_galat!, ulangi: _galat == _tidakDitemukan ? null : _muat),
      );
    }
    if (!_siap) return const Scaffold(body: Memuat(pesan: 'Memuat soal'));

    final ujian = ref.watch(ujianProvider(widget.ujianId)).value;
    final stimulus = (ref.watch(stimulusProvider(widget.ujianId)).value ?? const <Stimulus>[])
        .where((s) => s.subtesId == _subtesId)
        .toList();
    final subtes = ujian?.subtes.where((s) => s.id == _subtesId).firstOrNull;
    final lebar = MediaQuery.sizeOf(context).width >= 1200;
    // Teks besar membuat bilah atas lebih cepat penuh, jadi batasnya ikut membesar.
    final ponsel = MediaQuery.sizeOf(context).width < 600 * MediaQuery.textScalerOf(context).scale(14) / 14;

    // Soal lain di subtes yang sama, untuk berpindah tanpa kembali ke daftar.
    final sesubtes = [
      for (final s in ref.watch(soalProvider(widget.ujianId)).value ?? const <Soal>[])
        if (s.subtesId == _subtesId) s,
    ];
    final letak = _baru ? -1 : sesubtes.indexWhere((s) => s.id == widget.soalId);
    final sebelum = letak > 0 ? sesubtes[letak - 1].id : null;
    final sesudah = letak >= 0 && letak + 1 < sesubtes.length ? sesubtes[letak + 1].id : null;
    final namaSubtes = subtes?.nama ?? 'Soal';
    final singkatan = subtes == null || subtes.singkatan.isEmpty ? namaSubtes : subtes.singkatan;
    void ke(String id) => _tinggalkan(Rute.adminUjianSoal(widget.ujianId, id));

    final mati = _sibuk || _kontrol.mengunggah;
    // Selama tertunda halaman ini boleh ditinggalkan, juga lewat tombol nomor.
    final terkunci = _sibuk && !_tertunda;
    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._keterangan(ujian),
        IsianTerkunci(
          terkunci: _sibuk,
          child: FormulirSoal(kontrol: _kontrol, ujianId: widget.ujianId, bagianBacaan: _bagianBacaan(context, stimulus)),
        ),
      ],
    );
    final pratinjau = PratinjauSoal(soal: _bentukSoal(), stimulus: stimulus.where((s) => s.id == _stimulusId).firstOrNull);

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _kembali),
        title: Text(
          '${_baru ? 'Soal baru' : 'Ubah soal'}${subtes == null ? '' : ' · ${subtes.singkatan.isEmpty ? subtes.nama : subtes.singkatan}'}',
        ),
        actions: [
          if (_baru && !ponsel) TextButton(onPressed: mati ? null : () => _simpan(lanjut: true), child: const Text('Simpan & tambah lagi')),
          if (sesudah != null && !ponsel)
            TextButton(onPressed: mati ? null : () => _simpan(keSoal: sesudah), child: const Text('Simpan & berikutnya')),
          const SizedBox(width: 8),
          FilledButton(onPressed: mati ? null : _simpan, child: const Text('Simpan')),
          const SizedBox(width: 16),
        ],
      ),
      body: Column(
        children: [
          if (letak >= 0)
            BilahNomor(
              letak: '$namaSubtes, nomor ${letak + 1} dari ${sesubtes.length}',
              letakPendek: '$singkatan ${letak + 1} dari ${sesubtes.length}',
              sebelumnya: terkunci || sebelum == null ? null : () => ke(sebelum),
              berikutnya: terkunci || sesudah == null ? null : () => ke(sesudah),
              bukaPanel: terkunci ? null : () => _bukaNomor(sesubtes, namaSubtes),
            ),
          if (_kontrol.mengunggah)
            const Padding(padding: EdgeInsets.fromLTRB(Jarak.s4, Jarak.s2, Jarak.s4, 0), child: TungguGambar()),
          Expanded(
            child: HalamanTertunda(
              tertunda: _tertunda,
              isian: 'Soal ini',
              child: _badan(
                form,
                pratinjau,
                lebar: lebar,
                // Bilah atas ponsel hanya muat satu tombol, jadi tombol simpan yang lain ada di akhir halaman.
                akhir: !ponsel
                    ? null
                    : _baru
                    ? OutlinedButton(onPressed: mati ? null : () => _simpan(lanjut: true), child: const Text('Simpan & tambah lagi'))
                    : sesudah != null
                    ? OutlinedButton(onPressed: mati ? null : () => _simpan(keSoal: sesudah), child: const Text('Simpan & berikutnya'))
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Yang perlu diketahui sebelum menyunting: tryoutnya sudah terbit, atau soalnya salinan dari bank soal.
  List<Widget> _keterangan(Ujian? ujian) {
    final sekarang = ujian != null && ujian.terbit ? ref.watch(detakProvider).value ?? DateTime.now() : null;
    return [
      if (ujian != null && sekarang != null) ...[
        Spanduk(
          nada: Nada.peringatan,
          judul: judulSudahTerbit(ujian, sekarang),
          pesan: akibatUbahSoal(ujian, sekarang, tambah: _baru, ubah: !_baru),
        ),
        const SizedBox(height: Jarak.s4),
      ],
      if (widget.soalId.startsWith(awalanSoalBank)) ...[
        Spanduk(
          pesan: 'Salinan dari bank soal. Perubahan di sini tidak mengubah soal di bank.',
          aksi: TextButton(
            onPressed: _sibuk && !_tertunda ? null : () => _tinggalkan(Rute.adminBankSoalDetail(widget.soalId.substring(awalanSoalBank.length))),
            child: const Text('Buka soal di bank'),
          ),
        ),
        const SizedBox(height: Jarak.s4),
      ],
    ];
  }

  /// Formulir dan pratinjau: berdampingan bila [lebar], selain itu bertumpuk dengan [akhir] di bawahnya. Yang memuat isian memakai
  /// [GulirIsian], bukan ListView.
  Widget _badan(Widget form, Widget pratinjau, {required bool lebar, required Widget? akhir}) => lebar
      ? Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: GulirIsian(padding: const EdgeInsets.all(20), children: [form]),
            ),
            const VerticalDivider(width: 1),
            SizedBox(
              width: 480,
              child: ListView(padding: const EdgeInsets.all(20), children: [pratinjau]),
            ),
          ],
        )
      : GulirIsian(
          padding: const EdgeInsets.all(16),
          children: [
            form,
            const SizedBox(height: 24),
            RepaintBoundary(child: pratinjau),
            if (akhir != null) ...[const SizedBox(height: 24), akhir],
            const SizedBox(height: 40),
          ],
        );

  /// Pilihan bacaan (stimulus) tryout; bagian yang hanya ada di editor tryout.
  Widget _bagianBacaan(BuildContext context, List<Stimulus> stimulus) {
    final judulBagian = Theme.of(context).textTheme.titleSmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Bacaan / stimulus (opsional)', style: judulBagian),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String?>(
                isExpanded: true,
                style: Theme.of(context).textTheme.bodyLarge,
                initialValue: stimulus.any((s) => s.id == _stimulusId) ? _stimulusId : null,
                decoration: InputDecoration(
                  labelText: 'Bacaan yang dipakai soal ini',
                  helperText: _baru && _stimulusId != null && _stimulusId == widget.bacaanId
                      ? 'Sama dengan soal sebelumnya. Ganti bila perlu.'
                      : null,
                  helperMaxLines: 3,
                ),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Tanpa bacaan')),
                  for (final s in stimulus)
                    DropdownMenuItem<String?>(
                      value: s.id,
                      child: Text(s.judulTampil, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) {
                  _stimulusId = v;
                  _kontrol.tandai();
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              tooltip: 'Bacaan baru',
              icon: const Icon(Icons.add),
              onPressed: () async {
                final id = await bukaDialogStimulus(context, ref, ujianId: widget.ujianId, subtesId: _subtesId);
                if (id != null) {
                  _stimulusId = id;
                  _kontrol.tandai();
                }
              },
            ),
          ],
        ),
      ],
    );
  }
}

/// Bagian formulir soal yang dipakai ulang: tipe, [bagianBacaan] (opsional, ditentukan pemilik), pertanyaan, pilihan dan
/// kunci menurut tipe, pembahasan, lalu [bagianTambahan]. Gambar diunggah lewat [unggah] bila diberikan, selain itu ke
/// `soal/{ujianId}/`.
class FormulirSoal extends StatelessWidget {
  const FormulirSoal({
    super.key,
    required this.kontrol,
    this.ujianId = '',
    this.bagianBacaan,
    this.bagianTambahan,
    this.labelPembahasan = 'Pembahasan (tampil setelah dirilis)',
    this.unggah,
    this.periksaGambar,
    this.pemilihGambar,
    this.sasaranBesar = false,
  });

  final KontrolSoal kontrol;
  final String ujianId;
  final Widget? bagianBacaan;
  final Widget? bagianTambahan;
  final String labelPembahasan;
  final UnggahGambar? unggah;
  final PeriksaGambar? periksaGambar;
  final PemilihGambar? pemilihGambar;
  final bool sasaranBesar;

  EditorKonten _editor(TextEditingController c, String label, int minBaris, {bool ringkas = false}) => EditorKonten(
    controller: c,
    label: label,
    ujianId: ujianId,
    minBaris: minBaris,
    ringkas: ringkas,
    onChanged: kontrol.tandai,
    onUnggah: kontrol.catatUnggahan,
    unggah: unggah,
    periksa: periksaGambar,
    pemilih: pemilihGambar,
    sasaranBesar: sasaranBesar,
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: kontrol, builder: (context, _) => _isi(context));

  Widget _isi(BuildContext context) {
    final tema = Theme.of(context);
    final judulBagian = tema.textTheme.titleSmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Tipe soal', style: judulBagian),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in TipeSoal.values)
              ChoiceChip(
                label: Text(t.label),
                selected: kontrol.tipe == t,
                onSelected: (_) => kontrol.ubah(() => kontrol.tipe = t),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(_keteranganTipe(kontrol.tipe), style: tema.textTheme.bodySmall),
        const SizedBox(height: 20),
        if (bagianBacaan != null) ...[bagianBacaan!, const SizedBox(height: 20)],
        _editor(kontrol.teks, 'Pertanyaan', 4),
        const SizedBox(height: 20),
        ..._bagianJawaban(context, judulBagian),
        const SizedBox(height: 20),
        _editor(kontrol.pembahasan, labelPembahasan, 3),
        if (bagianTambahan != null) ...[const SizedBox(height: 20), bagianTambahan!],
      ],
    );
  }

  String _keteranganTipe(TipeSoal t) => switch (t) {
    TipeSoal.pg => 'Lima pilihan A-E dengan satu jawaban benar. Bentuk paling umum di UTBK.',
    TipeSoal.pgk => 'Peserta mencentang semua pilihan yang benar. Dinilai benar hanya jika semua pilihannya tepat.',
    TipeSoal.bs =>
      'Bentuk tabel pilihan majemuk kompleks UTBK: setiap pernyataan dijawab dengan salah satu dari dua kolom. '
          'Dinilai benar hanya jika semua baris tepat.',
    TipeSoal.isian => 'Jawaban singkat berupa angka, kata, atau frasa, biasanya di PK dan Penalaran Matematika.',
  };

  /// Cara server membaca tiap baris kunci angka, supaya salah tulis terlihat sebelum disimpan.
  String? _bacaanKunci(String teks) {
    final baris = [
      for (final j in teks.split('\n'))
        if (j.trim().isNotEmpty) bukanAngka(j) ? '"${j.trim()}" bukan angka' : tulisBacaan(j),
    ];
    return baris.isEmpty ? null : 'Terbaca sebagai: ${baris.join('; ')}';
  }

  /// Satu baris pernyataan tabel benar/salah. Di layar sempit kunci dan tombol hapus turun ke baris di bawah kolom teks,
  /// supaya kolom teks tidak terjepit.
  Widget _barisPernyataan(KontrolSoal k, int i) {
    final nomor = Padding(
      padding: const EdgeInsets.only(top: 18, right: 8),
      child: Text('${i + 1}.', style: const TextStyle(fontWeight: FontWeight.w700)),
    );
    final kunci = SegmentedButton<bool>(
      emptySelectionAllowed: true,
      showSelectedIcon: false,
      segments: [
        ButtonSegment(value: true, label: Text(k.labelBs[0])),
        ButtonSegment(value: false, label: Text(k.labelBs[1])),
      ],
      selected: {if (k.kunciBs.containsKey(k.pernyataan[i].id)) k.kunciBs[k.pernyataan[i].id]!},
      onSelectionChanged: (v) => k.ubah(() {
        v.isEmpty ? k.kunciBs.remove(k.pernyataan[i].id) : k.kunciBs[k.pernyataan[i].id] = v.first;
      }),
    );
    final hapus = IconButton(
      tooltip: 'Hapus pernyataan ${i + 1}',
      icon: const Icon(Icons.close),
      onPressed: k.pernyataan.length <= 1
          ? null
          : () => k.ubah(() {
              final p = k.pernyataan.removeAt(i);
              k.kunciBs.remove(p.id);
            }),
    );
    final editor = _editor(k.pernyataan[i].c, 'Pernyataan ${i + 1}', 1, ringkas: true);
    return Padding(
      // Baris lain bisa dihapus selagi gambarnya dikirim: editornya ikut pindah bersama isinya.
      key: ObjectKey(k.pernyataan[i]),
      padding: const EdgeInsets.only(bottom: 10),
      child: LayoutBuilder(
        builder: (context, c) {
          // Ambang melebar bersama skala teks, karena tombol kunci ikut membesar.
          if (c.maxWidth >= 600 * MediaQuery.textScalerOf(context).scale(1)) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                nomor,
                Expanded(child: editor),
                const SizedBox(width: 8),
                Padding(padding: const EdgeInsets.only(top: 6), child: kunci),
                hapus,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  nomor,
                  Expanded(child: editor),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: kunci),
                  ),
                  hapus,
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _bagianJawaban(BuildContext context, TextStyle? judulBagian) {
    final k = kontrol;
    switch (k.tipe) {
      case TipeSoal.pg:
      case TipeSoal.pgk:
        final jamak = k.tipe == TipeSoal.pgk;
        return [
          Text(jamak ? 'Pilihan jawaban (centang semua yang benar)' : 'Pilihan jawaban (pilih satu kunci)', style: judulBagian),
          const SizedBox(height: 8),
          for (var i = 0; i < k.opsi.length; i++)
            Padding(
              key: ObjectKey(k.opsi[i]),
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: jamak
                        ? Checkbox(
                            semanticLabel: 'Pilihan ${hurufOpsi(i)} benar',
                            value: k.kunciPgk.contains(k.opsi[i].id),
                            onChanged: (v) => k.ubah(() => v == true ? k.kunciPgk.add(k.opsi[i].id) : k.kunciPgk.remove(k.opsi[i].id)),
                          )
                        : IconButton(
                            // Keadaan terpilih ikut di namanya, supaya terbaca sama di semua pembaca layar.
                            tooltip: k.kunciPg == k.opsi[i].id ? 'Pilihan ${hurufOpsi(i)} adalah kunci' : 'Jadikan pilihan ${hurufOpsi(i)} kunci',
                            icon: Icon(
                              k.kunciPg == k.opsi[i].id ? Icons.radio_button_checked : Icons.radio_button_off,
                              color: k.kunciPg == k.opsi[i].id ? Warna.benar : null,
                            ),
                            onPressed: () => k.ubah(() => k.kunciPg = k.opsi[i].id),
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 18, right: 8),
                    child: Text(hurufOpsi(i), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  Expanded(child: _editor(k.opsi[i].c, 'Pilihan ${hurufOpsi(i)}', 1, ringkas: true)),
                  IconButton(
                    tooltip: 'Hapus pilihan ${hurufOpsi(i)}',
                    icon: const Icon(Icons.close),
                    onPressed: k.opsi.length <= 2
                        ? null
                        : () => k.ubah(() {
                            final o = k.opsi.removeAt(i);
                            k.kunciPgk.remove(o.id);
                            if (k.kunciPg == o.id) k.kunciPg = null;
                          }),
                  ),
                ],
              ),
            ),
          if (k.opsi.length < 8)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => k.ubah(() => k.opsi.add(BarisTeks(idAcak('o'), ''))),
                icon: const Icon(Icons.add),
                label: const Text('Tambah pilihan'),
              ),
            ),
        ];
      case TipeSoal.bs:
        return [
          Text('Pernyataan dan kunci', style: judulBagian),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            style: Theme.of(context).textTheme.bodyLarge,
            initialValue: k.labelBs.join('|'),
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Label kolom'),
            items: [
              for (final l in {...pilihanLabelBs.map((p) => p.join('|')), k.labelBs.join('|')})
                DropdownMenuItem(
                  value: l,
                  child: Text(l.replaceAll('|', ' / '), overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => k.ubah(() => k.labelBs = v!.split('|')),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < k.pernyataan.length; i++) _barisPernyataan(k, i),
          if (k.pernyataan.length < 8)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => k.ubah(() => k.pernyataan.add(BarisTeks(idAcak('p'), ''))),
                icon: const Icon(Icons.add),
                label: const Text('Tambah pernyataan'),
              ),
            ),
        ];
      case TipeSoal.isian:
        return [
          Text('Kunci jawaban isian', style: judulBagian),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Jawaban berupa angka'),
            subtitle: const Text('Dinilai sebagai bilangan: "2,5", "2.5", dan "5/2" dianggap sama.'),
            value: k.isianAngka,
            onChanged: (v) => k.ubah(() => k.isianAngka = v),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: k.isian,
            minLines: 2,
            maxLines: 6,
            decoration: InputDecoration(
              labelText: 'Jawaban yang diterima (satu per baris)',
              hintText: k.isianAngka ? '12\n12,0' : 'fotosintesis\nfoto sintesis',
              alignLabelWithHint: true,
              helperText: k.isianAngka
                  ? _bacaanKunci(k.isian.text)
                  : 'Tidak membedakan huruf besar atau kecil, spasi berlebih, bentuk petik, dan titik di akhir.',
              // Satu bacaan per baris kunci, jadi bisa jauh lebih panjang daripada tiga baris bawaan tema.
              helperMaxLines: 12,
            ),
            onChanged: (_) => k.tandai(),
          ),
          if (k.isianAngka) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: 220,
              child: TextField(
                controller: k.toleransi,
                decoration: InputDecoration(labelText: 'Toleransi (±)', helperText: 'Isi 0 jika harus persis.', errorText: k.galatToleransi),
                onChanged: (_) => k.tandai(),
              ),
            ),
          ],
        ];
    }
  }
}

/// Pratinjau soal seperti dilihat peserta, lengkap dengan bacaan, kunci, dan pembahasan.
class PratinjauSoal extends StatelessWidget {
  /// Di editor: selebar ponsel, supaya penulisnya melihat lipatan rumus dan tabel yang sama dengan peserta.
  const PratinjauSoal({super.key, required this.soal, required this.stimulus}) : _judul = 'Pratinjau selebar ponsel (dengan kunci)', _lebar = 320;

  /// Di halaman baca: selebar halamannya.
  const PratinjauSoal.selebarHalaman({super.key, required this.soal, required this.stimulus})
    : _judul = 'Tampilan peserta (dengan kunci dan pembahasan)',
      _lebar = double.infinity;

  final Soal soal;
  final Stimulus? stimulus;
  final String _judul;
  final double _lebar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final peserta = soalUntukPratinjau(soal);
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _lebar),
        // Urutannya sama dengan layar pengerjaan di ponsel: petunjuk, bacaan, lalu pertanyaan.
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_judul, style: tema.textTheme.titleSmall),
            const SizedBox(height: Jarak.s3),
            Text(
              soal.tipe.petunjuk,
              style: tema.textTheme.bodySmall?.copyWith(color: Warna.tinta, fontWeight: FontWeight.w600),
            ),
            if (stimulus != null) ...[
              const SizedBox(height: Jarak.s3),
              KartuBacaan(judul: stimulus!.judul, teks: stimulus!.teks),
            ],
            const SizedBox(height: Jarak.s4),
            soal.teks.isEmpty ? const Text('(pertanyaan masih kosong)') : Konten(soal.teks, soal: true),
            const SizedBox(height: Jarak.s4),
            InputJawaban(soal: peserta, jawaban: null, kunci: soal.kunci),
            if (soal.pembahasan.isNotEmpty) ...[
              const SizedBox(height: Jarak.s4),
              Text('Pembahasan', style: tema.textTheme.titleSmall),
              const SizedBox(height: Jarak.s2),
              Konten(soal.pembahasan, soal: true),
            ],
          ],
        ),
      ),
    );
  }
}
