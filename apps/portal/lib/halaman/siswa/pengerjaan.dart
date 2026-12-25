import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../layanan/fungsi.dart';
import '../../tema.dart';
import '../../util/angka_isian.dart';
import '../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../util/pengawas.dart';
import '../../util/sebut.dart';
import '../../util/waktu.dart';
import '../../widget/jawaban.dart';
import '../../widget/konten.dart';
import '../../widget/spanduk.dart';
import '../../widget/umum.dart';
import 'galat_tryout.dart';

enum _StatusSimpan { tersimpan, menyimpan, terputus, gagal }

/// Halaman pengerjaan satu subtes, mirip tampilan CBT UTBK.
class HalamanPengerjaan extends ConsumerStatefulWidget {
  const HalamanPengerjaan({super.key, required this.ujianId, required this.subtesId});

  final String ujianId;
  final String subtesId;

  @override
  ConsumerState<HalamanPengerjaan> createState() => _HalamanPengerjaanState();
}

class _HalamanPengerjaanState extends ConsumerState<HalamanPengerjaan> {
  /// Untuk menutup laci daftar soal di ponsel. `Navigator.maybePop` tidak bisa: PopScope halaman ini menahan semua pop.
  final GlobalKey<ScaffoldState> _kunciRangka = GlobalKey();
  DataPengerjaan? _data;
  GalatBimbel? _galat;
  int _indeks = 0;
  final Map<String, Object?> _jawaban = {};
  final Map<String, bool> _ragu = {};

  /// Selisih jam server dan jam perangkat, supaya hitung mundur tidak bergantung pada jam HP.
  Duration _selisih = Duration.zero;
  Duration _sisa = Duration.zero;
  Timer? _detik;

  /// Batas waktu terbaru. Bisa berubah saat admin menambah waktu.
  DateTime? _batas;
  StreamSubscription<DateTime?>? _pantauBatas;

  /// Lama satu penyimpanan sebelum koneksi dianggap terputus. Tulisan Firestore tidak pernah gagal saat luring: Future-nya
  /// menunggu sampai tersambung lagi, jadi tanpa batas ini peserta hanya melihat cincin "menyimpan" yang tidak selesai.
  static const Duration _batasSimpan = Duration(seconds: 8);

  final Map<String, Timer> _tunda = {};

  /// Soal yang jawaban terbarunya belum dipastikan tersimpan.
  final Set<String> _antrean = {};

  /// Soal yang penyimpanan terakhirnya ditolak server.
  final Set<String> _gagal = {};

  /// Nomor suntingan per soal: penyimpanan lama yang baru selesai tidak boleh menghapus antrean suntingan yang lebih baru.
  final Map<String, int> _versi = {};
  final Set<Timer> _penjaga = {};
  bool _terputus = false;
  bool _mengumpulkan = false;

  /// Pengumpulan otomatis gagal terkirim dan sedang dicoba lagi berkala.
  bool _kumpulTertunda = false;
  Timer? _ulangKumpul;

  /// Disimpan sejak awal: `ref` tidak boleh dipakai lagi di [dispose].
  late final PenandaSuntingan _penandaPengerjaan;

  _StatusSimpan get _simpan {
    if (_antrean.isEmpty) return _StatusSimpan.tersimpan;
    if (_gagal.isNotEmpty) return _StatusSimpan.gagal;
    return _terputus ? _StatusSimpan.terputus : _StatusSimpan.menyimpan;
  }

  // Pengawasan
  static const String _pesanBatasPelanggaran = 'Subtes dikumpulkan otomatis karena catatan pelanggaran mencapai batas.';
  Pengawas? _pengawas;
  int _pelanggaran = 0;

  /// Catatan yang dihitung menuju batas: tanpa yang terjadi sebelum panitia membuka ulang subtes ini. Tanpa batas, semuanya.
  int get _hitungan => (_data?.batasPelanggaran ?? 0) > 0 ? _pelanggaran - _data!.pelanggaranAwal : _pelanggaran;

  /// Soal ditutup setelah peserta meninggalkan halaman, sampai ia kembali dan menekan Lanjutkan.
  bool _tertutup = false;

  /// Menunggu peserta masuk layar penuh (jika diwajibkan).
  bool _menungguLayarPenuh = false;

  @override
  void initState() {
    super.initState();
    _penandaPengerjaan = ref.read(pengerjaanBerjalanProvider);
    _muat();
  }

  @override
  void dispose() {
    _detik?.cancel();
    _ulangKumpul?.cancel();
    _pantauBatas?.cancel();
    for (final t in [..._tunda.values, ..._penjaga]) {
      t.cancel();
    }
    _penandaPengerjaan.lepas(this);
    _hentikanPengawasan();
    super.dispose();
  }

  void _hentikanPengawasan() {
    _pengawas?.berhenti();
    _pengawas?.keluarLayarPenuh();
    _pengawas = null;
  }

  void _mulaiPengawasan(DataPengerjaan data) {
    if (!data.pengawasan) return;
    final p = Pengawas(onPelanggaran: _catatPelanggaran, onFokus: _ubahFokus)..mulai(wajibLayarPenuh: data.layarPenuh);
    _pengawas = p;
    _pelanggaran = data.pelanggaran;
    _menungguLayarPenuh = data.layarPenuh && p.didukungLayarPenuh && !p.layarPenuh;
  }

  void _ubahFokus(bool fokus) {
    if (fokus || !mounted || _mengumpulkan) return;
    _kunciRangka.currentState?.closeEndDrawer();
    setState(() => _tertutup = true);
  }

  void _catatPelanggaran(String jenis) {
    final data = _data;
    if (data == null || _mengumpulkan || !mounted) return;
    setState(() => _pelanggaran++);
    ref.read(repoProvider).catatPelanggaran(widget.ujianId, _uid, widget.subtesId, jenis).catchError((_) {});
    final batas = data.batasPelanggaran;
    final label = labelPelanggaran[jenis] ?? jenis;
    if (batas > 0 && _hitungan >= batas) {
      _kumpulkan(otomatis: true, sebab: 'pelanggaran');
      return;
    }
    tampilkanPesan(
      context,
      'Tercatat: $label${batas > 0 ? ' ($_hitungan dari $batas, subtes dikumpulkan otomatis jika mencapai batas)' : ''}.',
      galat: true,
      // Tidak selama pesan galat lain: waktu mengerjakan terus berjalan selama soal tertutup.
      lama: const Duration(seconds: 4),
    );
  }

  Future<void> _lanjutkan() async {
    if (_data?.layarPenuh ?? false) await _pengawas?.masukLayarPenuh();
    if (mounted) setState(() => _tertutup = false);
  }

  Future<void> _masukLayarPenuh() async {
    final ok = await _pengawas?.masukLayarPenuh() ?? false;
    if (!mounted) return;
    if (ok) {
      setState(() => _menungguLayarPenuh = false);
    } else {
      tampilkanPesan(
        context,
        'Browser ini tidak mengizinkan layar penuh. Kamu tetap bisa mengerjakan, tetapi jangan meninggalkan halaman.',
      );
      setState(() => _menungguLayarPenuh = false);
    }
  }

  String get _uid => ref.read(authProvider).value?.uid ?? '';

  Future<void> _muat() async {
    setState(() => _galat = null);
    try {
      final data = await ref.read(fungsiProvider).mulaiSubtes(widget.ujianId, widget.subtesId);
      if (!mounted) return;
      if (data.status == 'waktuHabis') {
        await _selesai(
          pesan: data.sebab == 'pelanggaran' ? _pesanBatasPelanggaran : 'Waktu subtes ini sudah habis. Jawaban yang tersimpan sudah dikumpulkan.',
        );
        return;
      }
      _selisih = data.sekarang.difference(DateTime.now());
      _mulaiPengawasan(data);
      setState(() {
        _data = data;
        _jawaban
          ..clear()
          ..addAll(data.jawaban);
        _ragu
          ..clear()
          ..addAll(data.ragu);
      });
      if (data.soal.isNotEmpty) _penandaPengerjaan.atur(this, true);
      _batas = data.batas;
      _pantauBatas = ref.read(repoProvider).pantauBatas(widget.ujianId, _uid, widget.subtesId).listen(_ubahBatas, onError: (_) {});
      _perbaruiSisa();
      _detik = Timer.periodic(const Duration(seconds: 1), (_) => _perbaruiSisa());
    } catch (e) {
      if (mounted) setState(() => _galat = GalatBimbel.dari(e));
    }
  }

  void _ubahBatas(DateTime? baru) {
    if (!mounted) return;
    if (baru == null) {
      if (_mengumpulkan && !_kumpulTertunda) return;
      _detik?.cancel();
      _ulangKumpul?.cancel();
      _selesai(pesan: 'Panitia mengatur ulang subtes ini. Mulai lagi dari halaman tryout.');
      return;
    }
    final lama = _batas;
    _batas = baru;
    if (lama == null || !baru.isAfter(lama)) return;
    // Waktu ditambah saat pengumpulan otomatis masih menunggu koneksi: kembali mengerjakan, jangan kumpulkan.
    if (_kumpulTertunda && _adaWaktu) {
      _ulangKumpul?.cancel();
      setState(() {
        _kumpulTertunda = false;
        _mengumpulkan = false;
      });
    }
    if (!_mengumpulkan) tampilkanPesan(context, 'Panitia menambah waktu subtes ini.');
  }

  bool get _adaWaktu {
    final batas = _batas;
    return batas != null && batas.isAfter(DateTime.now().add(_selisih));
  }

  void _perbaruiSisa() {
    final batas = _batas;
    if (batas == null || !mounted) return;
    final sisa = batas.difference(DateTime.now().add(_selisih));
    setState(() => _sisa = sisa);
    if (sisa <= Duration.zero && !_mengumpulkan) _kumpulkan(otomatis: true);
  }

  void _ubahJawaban(SoalPeserta soal, Object? nilai) {
    setState(() {
      if (nilai == null) {
        _jawaban.remove(soal.id);
      } else {
        _jawaban[soal.id] = nilai;
      }
    });
    // Isian disimpan setelah berhenti mengetik; pilihan langsung disimpan.
    _jadwalkanSimpan(soal.id, soal.tipe == TipeSoal.isian ? const Duration(milliseconds: 700) : Duration.zero);
  }

  void _jadwalkanSimpan(String soalId, Duration jeda) {
    _tunda[soalId]?.cancel();
    _versi[soalId] = (_versi[soalId] ?? 0) + 1;
    setState(() {
      _antrean.add(soalId);
      _gagal.remove(soalId);
    });
    _tunda[soalId] = Timer(jeda, () => _simpanSatu(soalId));
  }

  Future<void> _simpanSatu(String soalId) async {
    _tunda.remove(soalId)?.cancel();
    final versi = _versi[soalId];
    final penjaga = Timer(_batasSimpan, () {
      if (mounted) setState(() => _terputus = true);
    });
    _penjaga.add(penjaga);
    var ditolak = false;
    try {
      await ref.read(repoProvider).simpanJawaban(widget.ujianId, _uid, widget.subtesId, soalId, _jawaban[soalId]);
    } catch (_) {
      ditolak = true;
    }
    penjaga.cancel();
    _penjaga.remove(penjaga);
    // Ada jawaban dari server, entah diterima atau ditolak: koneksinya hidup.
    _terputus = false;
    // Sudah disunting lagi selagi disimpan: suntingan baru itu punya penyimpanannya sendiri.
    if (_versi[soalId] == versi) {
      if (ditolak) {
        _gagal.add(soalId);
      } else {
        _antrean.remove(soalId);
        _gagal.remove(soalId);
      }
    }
    if (mounted) setState(() {});
  }

  /// Simpan semua jawaban yang masih tertunda sebelum dikumpulkan. False bila ada yang belum sampai ke server.
  Future<bool> _simpanSemua() async {
    for (final t in _tunda.values) {
      t.cancel();
    }
    _tunda.clear();
    await Future.wait(_antrean.toList().map(_simpanSatu)).timeout(_batasSimpan, onTimeout: () => const []);
    return _antrean.isEmpty;
  }

  Future<void> _ubahRagu(String soalId) async {
    final baru = !(_ragu[soalId] ?? false);
    setState(() => baru ? _ragu[soalId] = true : _ragu.remove(soalId));
    try {
      await ref.read(repoProvider).simpanRagu(widget.ujianId, _uid, widget.subtesId, soalId, baru);
    } catch (_) {
      // Tanda ragu-ragu hanya penanda pribadi; gagal simpan tidak memengaruhi nilai.
    }
  }

  bool _terisi(SoalPeserta s) => jawabanTerisi(s.tipe, _jawaban[s.id], jumlahPernyataan: s.pernyataan.length);

  Future<void> _kumpulkan({bool otomatis = false, String sebab = 'waktu'}) async {
    final data = _data;
    if (data == null || _mengumpulkan) return;
    if (!otomatis) {
      final kosong = data.soal.where((s) => !_terisi(s)).length;
      final ragu = data.soal.where((s) => _ragu[s.id] ?? false).length;
      final takTerbaca = [
        for (final (i, s) in data.soal.indexed)
          if (_jawaban[s.id] case final String isi when s.isianAngka && bukanAngka(isi)) '${i + 1}',
      ];
      final ya = await konfirmasi(
        context,
        judul: 'Kumpulkan ${data.namaSubtes}?',
        isi: [
          'Terjawab: ${data.soal.length - kosong} dari ${data.soal.length} soal.',
          if (kosong > 0) 'Belum dijawab: $kosong soal.',
          if (ragu > 0) 'Ditandai ragu-ragu: $ragu soal.',
          if (takTerbaca.isNotEmpty) 'Belum terbaca sebagai angka: soal nomor ${sebutDaftar(takTerbaca)}. Jawaban itu akan dinilai salah.',
          'Setelah dikumpulkan, jawaban subtes ini tidak bisa diubah lagi.',
        ].join('\n'),
        ya: 'Kumpulkan',
      );
      // Waktu bisa habis selagi dialog terbuka: pengumpulan otomatis sudah mengambil alih.
      if (!ya || !mounted || _mengumpulkan) return;
    }
    setState(() => _mengumpulkan = true);
    final lengkap = await _simpanSemua();
    if (!mounted) return;
    if (!lengkap && !otomatis) {
      // Dikumpulkan sekarang berarti jawaban yang belum terkirim hilang untuk selamanya. Selama masih ada waktu, tahan dulu.
      setState(() => _mengumpulkan = false);
      tampilkanPesan(context, 'Subtes belum dikumpulkan: ${_antrean.length} jawaban belum terkirim. Periksa koneksi, lalu coba lagi.', galat: true);
      return;
    }
    final tertinggal = _antrean.length;
    // Dibaca sebelum menunggu server: `ref` tidak boleh dipakai lagi bila halaman sudah dilepas.
    final skorDiproses = ref.read(ujianProvider(widget.ujianId)).value?.pengaturan.metodeSkor == MetodeSkor.irt;
    try {
      final hasil = await ref.read(fungsiProvider).kumpulkanSubtes(widget.ujianId, widget.subtesId);
      final teksHasil = [
        if (hasil.benar != null) ' Hasil: ${HasilSubtes(benar: hasil.benar!, jumlah: hasil.jumlah ?? 0, kosong: hasil.kosong).rincian}.',
        if (skorDiproses) ' Skor diproses setelah tryout ditutup.',
      ].join();
      final pesan = !otomatis
          ? 'Subtes dikumpulkan.'
          : sebab == 'pelanggaran'
          ? _pesanBatasPelanggaran
          : 'Waktu habis. Jawabanmu sudah dikumpulkan otomatis.';
      final teksTertinggal = tertinggal > 0 ? ' $tertinggal jawaban terakhir tidak sempat terkirim karena koneksi terputus.' : '';
      await _selesai(pesan: '$pesan$teksTertinggal$teksHasil');
    } catch (e) {
      if (!mounted) return;
      if (!otomatis) {
        setState(() => _mengumpulkan = false);
        tampilkanPesan(context, pesanGalat(e), galat: true);
        return;
      }
      // Terus coba kumpulkan sampai berhasil. Soal tetap tertutup selama menunggu.
      setState(() => _kumpulTertunda = true);
      _ulangKumpul = Timer(const Duration(seconds: 3), () {
        if (!mounted) return;
        _mengumpulkan = false;
        // Panitia menambah waktu selagi menunggu: lanjut mengerjakan.
        if (sebab == 'waktu' && _adaWaktu) {
          setState(() => _kumpulTertunda = false);
          return;
        }
        _kumpulkan(otomatis: true, sebab: sebab);
      });
    }
  }

  Future<void> _selesai({required String pesan}) async {
    _detik?.cancel();
    _penandaPengerjaan.lepas(this);
    _hentikanPengawasan();
    if (!mounted) return;
    tampilkanPesan(context, pesan);
    context.go('/ujian/${widget.ujianId}');
  }

  String _tandaAir() {
    final p = ref.read(penggunaProvider).value;
    return '${p?.nama ?? ''} · ${p?.email ?? ''} · ${formatTanggalSingkat(DateTime.now())}';
  }

  @override
  Widget build(BuildContext context) {
    // Dipantau supaya sudah termuat saat subtes dikumpulkan, juga bila halaman ini dibuka langsung dari alamatnya.
    ref.watch(ujianProvider(widget.ujianId).select((u) => u.value?.pengaturan.metodeSkor));
    final data = _data;
    // Galat dan subtes tanpa soal: bilah atas dengan tombol kembali ke detail tryout, bukan layar buntu.
    Widget buntu(Widget isi) => Scaffold(
      appBar: AppBar(leading: BackButton(onPressed: () => context.go('/ujian/${widget.ujianId}'))),
      body: isi,
    );
    if (_galat case final galat?) return buntu(GalatTryout(galat, ujianId: widget.ujianId, ulangi: _muat));
    if (data == null) return const Scaffold(body: Memuat(pesan: 'Menyiapkan soal...'));
    if (data.soal.isEmpty) return buntu(const PesanGalat('Subtes ini belum memiliki soal.'));

    final lebar = MediaQuery.sizeOf(context).width >= 1000;
    final soal = data.soal[_indeks];
    // Soal ditutup pengawasan: tombol pindah soal, daftar soal, dan pembaca layar ikut tertutup.
    final tertutupi = data.pengawasan && (_tertutup || _menungguLayarPenuh);
    final navigasi = _Navigasi(
      soal: data.soal,
      indeks: _indeks,
      terisi: _terisi,
      ragu: (id) => _ragu[id] ?? false,
      onPilih: (i) {
        setState(() => _indeks = i);
        if (!lebar) _kunciRangka.currentState?.closeEndDrawer();
      },
      // Dari daftar soal juga bisa langsung mengumpulkan, dengan konfirmasi yang sama seperti tombol di bilah bawah.
      onKumpulkan: () {
        if (!lebar) _kunciRangka.currentState?.closeEndDrawer();
        unawaited(_kumpulkan());
      },
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) tampilkanPesan(context, 'Gunakan tombol Kumpulkan untuk menyelesaikan subtes.');
      },
      child: Scaffold(
        key: _kunciRangka,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          titleSpacing: 16,
          title: JudulBilah(data.namaSubtes),
          actions: [
            if (data.pengawasan && _pelanggaran > 0)
              Tooltip(
                message: 'Catatan pengawasan: $_hitungan${data.batasPelanggaran > 0 ? ' dari batas ${data.batasPelanggaran}' : ''}',
                child: Label(
                  lebar ? '$_hitungan pelanggaran' : '$_hitungan',
                  nada: _hitungan > 0 ? Nada.bahaya : Nada.info,
                  ikon: Icons.gpp_maybe_outlined,
                ),
              ),
            const SizedBox(width: Jarak.s2),
            _IndikatorSimpan(status: _simpan, ringkas: !lebar, ulangi: () => Future.wait(_antrean.toList().map(_simpanSatu))),
            const SizedBox(width: Jarak.s2),
            _Pewaktu(sisa: _sisa),
            const SizedBox(width: Jarak.s2),
            if (!lebar)
              Builder(
                builder: (context) => IconButton(
                  tooltip: 'Daftar soal',
                  icon: const Icon(Icons.grid_view_rounded),
                  onPressed: tertutupi || _mengumpulkan ? null : () => Scaffold.of(context).openEndDrawer(),
                ),
              ),
            const SizedBox(width: Jarak.s2),
          ],
        ),
        endDrawer: lebar ? null : Drawer(child: SafeArea(child: navigasi)),
        body: _mengumpulkan
            ? Memuat(
                pesan: _kumpulTertunda
                    ? 'Belum tersambung ke server. Pengumpulan dicoba lagi otomatis. Jangan tutup halaman ini.'
                    : 'Mengumpulkan jawaban...',
                lambat: false,
              )
            : _BingkaiPengawasan(
                aktif: data.pengawasan,
                tandaAir: _tandaAir(),
                tertutup: _tertutup,
                menungguLayarPenuh: _menungguLayarPenuh,
                onLanjutkan: _lanjutkan,
                onLayarPenuh: _masukLayarPenuh,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          if (_simpan == _StatusSimpan.terputus)
                            const Padding(
                              padding: EdgeInsets.fromLTRB(Jarak.s3, Jarak.s3, Jarak.s3, 0),
                              child: Spanduk(
                                key: ValueKey('koneksi-terputus'),
                                nada: Nada.peringatan,
                                ikon: Icons.cloud_off,
                                pesan: 'Koneksi terputus. Tetap kerjakan: jawabanmu terkirim sendiri begitu tersambung. Jangan tutup atau muat ulang halaman ini.',
                                umumkan: true,
                              ),
                            ),
                          Expanded(
                            child: _TampilanSoal(
                              key: ValueKey(soal.id),
                              nomor: _indeks + 1,
                              jumlah: data.soal.length,
                              soal: soal,
                              stimulus: soal.stimulusId == null ? null : data.stimulus[soal.stimulusId],
                              jawaban: _jawaban[soal.id],
                              lebar: lebar,
                              onUbah: (v) => _ubahJawaban(soal, v),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (lebar)
                      SizedBox(
                        width: 300,
                        child: Material(color: Colors.white, child: navigasi),
                      ),
                  ],
                ),
              ),
        bottomNavigationBar: _mengumpulkan || tertutupi
            ? null
            : SafeArea(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: Warna.tintaMuda)),
                  ),
                  child: Row(
                    children: [
                      lebar
                          ? OutlinedButton.icon(
                              onPressed: _indeks == 0 ? null : () => setState(() => _indeks--),
                              icon: const Icon(Icons.chevron_left),
                              label: const Text('Sebelumnya'),
                            )
                          : IconButton.outlined(
                              tooltip: 'Soal sebelumnya',
                              onPressed: _indeks == 0 ? null : () => setState(() => _indeks--),
                              icon: const Icon(Icons.chevron_left),
                            ),
                      const SizedBox(width: Jarak.s2),
                      Expanded(
                        child: Center(
                          heightFactor: 1,
                          child: FilterChip(
                            selected: _ragu[soal.id] ?? false,
                            selectedColor: Warna.ragu.withValues(alpha: 0.35),
                            label: const Text('Ragu-ragu'),
                            onSelected: (_) => _ubahRagu(soal.id),
                          ),
                        ),
                      ),
                      const SizedBox(width: Jarak.s2),
                      _indeks == data.soal.length - 1
                          ? FilledButton.icon(onPressed: () => _kumpulkan(), icon: const Icon(Icons.send), label: const Text('Kumpulkan'))
                          : lebar
                          ? FilledButton.icon(
                              onPressed: () => setState(() => _indeks++),
                              iconAlignment: IconAlignment.end,
                              icon: const Icon(Icons.chevron_right),
                              label: const Text('Berikutnya'),
                            )
                          : IconButton.filled(
                              tooltip: 'Soal berikutnya',
                              onPressed: () => setState(() => _indeks++),
                              icon: const Icon(Icons.chevron_right),
                            ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _TampilanSoal extends StatelessWidget {
  const _TampilanSoal({
    super.key,
    required this.nomor,
    required this.jumlah,
    required this.soal,
    required this.stimulus,
    required this.jawaban,
    required this.lebar,
    required this.onUbah,
  });

  final int nomor;
  final int jumlah;
  final SoalPeserta soal;
  final StimulusPeserta? stimulus;
  final Object? jawaban;
  final bool lebar;
  final ValueChanged<Object?> onUbah;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final bagianSoal = ListView(
      padding: const EdgeInsets.all(Jarak.s5),
      children: [
        Row(
          children: [
            Text('Soal $nomor', style: tema.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            Text('  dari $jumlah', style: tema.textTheme.bodyMedium),
          ],
        ),
        const SizedBox(height: Jarak.s1),
        Text(
          soal.tipe.petunjuk,
          style: tema.textTheme.bodySmall?.copyWith(color: Warna.tinta, fontWeight: FontWeight.w600),
        ),
        if (!lebar && stimulus != null) ...[
          const SizedBox(height: Jarak.s3),
          Card(
            child: ExpansionTile(
              // Bacaan pendek rata kiri; bawaannya di tengah.
              expandedAlignment: Alignment.centerLeft,
              initiallyExpanded: true,
              shape: const Border(),
              title: Text(stimulus!.judul.isEmpty ? 'Bacaan' : stimulus!.judul),
              childrenPadding: const EdgeInsets.fromLTRB(Jarak.s4, 0, Jarak.s4, Jarak.s4),
              children: [Konten(stimulus!.teks)],
            ),
          ),
        ],
        const SizedBox(height: Jarak.s4),
        Konten(soal.teks),
        const SizedBox(height: Jarak.s5),
        InputJawaban(soal: soal, jawaban: jawaban, onUbah: onUbah),
        const SizedBox(height: Jarak.s10),
      ],
    );

    if (!lebar || stimulus == null) return bagianSoal;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Container(
            color: Colors.white,
            child: ListView(
              padding: const EdgeInsets.all(Jarak.s5),
              children: [
                Text(
                  stimulus!.judul.isEmpty ? 'Bacaan' : stimulus!.judul,
                  style: tema.textTheme.titleMedium,
                ),
                const SizedBox(height: Jarak.s3),
                Konten(stimulus!.teks),
              ],
            ),
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(child: bagianSoal),
      ],
    );
  }
}

class _Navigasi extends StatelessWidget {
  const _Navigasi({required this.soal, required this.indeks, required this.terisi, required this.ragu, required this.onPilih, required this.onKumpulkan});

  final List<SoalPeserta> soal;
  final int indeks;
  final bool Function(SoalPeserta) terisi;
  final bool Function(String) ragu;
  final ValueChanged<int> onPilih;
  final VoidCallback onKumpulkan;

  @override
  Widget build(BuildContext context) {
    final jumlahTerisi = soal.where(terisi).length;
    return ListView(
      padding: const EdgeInsets.all(Jarak.s4),
      children: [
        Text('Daftar soal', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: Jarak.s1),
        Text('$jumlahTerisi dari ${soal.length} terjawab'),
        const SizedBox(height: Jarak.s3),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < soal.length; i++)
              _KotakNomor(nomor: i + 1, aktif: i == indeks, terisi: terisi(soal[i]), ragu: ragu(soal[i].id), onTap: () => onPilih(i)),
          ],
        ),
        const SizedBox(height: Jarak.s4),
        const Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            _Keterangan(warna: Warna.tinta, teks: 'Terjawab'),
            _Keterangan(warna: Warna.ragu, teks: 'Ragu-ragu'),
            _Keterangan(warna: Colors.white, teks: 'Belum dijawab', tepi: true),
          ],
        ),
        const SizedBox(height: Jarak.s5),
        const Divider(height: 1),
        const SizedBox(height: Jarak.s4),
        FilledButton.icon(
          key: const ValueKey('kumpulkan-dari-daftar'),
          onPressed: onKumpulkan,
          icon: const Icon(Icons.send),
          label: const Text('Kumpulkan subtes'),
        ),
      ],
    );
  }
}

class _KotakNomor extends StatelessWidget {
  const _KotakNomor({required this.nomor, required this.aktif, required this.terisi, required this.ragu, required this.onTap});

  final int nomor;
  final bool aktif;
  final bool terisi;
  final bool ragu;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final latar = ragu ? Warna.ragu : (terisi ? Warna.tinta : Colors.white);
    // Angka putih di atas kuning ragu-ragu sulit dibaca, jadi memakai tinta gelap.
    final warnaTeks = ragu ? Warna.tinta950 : (terisi ? Colors.white : Warna.tintaTua);
    return Semantics(
      container: true,
      button: true,
      selected: aktif,
      label: 'Soal $nomor, ${terisi ? 'terjawab' : 'belum dijawab'}${ragu ? ', ragu-ragu' : ''}',
      child: Material(
      color: latar,
      shape: RoundedRectangleBorder(
        borderRadius: Sudut.rKecil,
        side: BorderSide(color: aktif ? Warna.tintaTua : Warna.garisTegas, width: aktif ? 3 : 1),
      ),
      child: InkWell(
        borderRadius: Sudut.rKecil,
        onTap: onTap,
        child: ExcludeSemantics(
          child: SizedBox(
            width: 42,
            height: 42,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  '$nomor',
                  style: TextStyle(fontWeight: FontWeight.w700, color: warnaTeks),
                ),
                // Ragu-ragu tetapi sudah dijawab: centang kecil, karena warna kuning menutupi tanda terjawab.
                if (ragu && terisi) const Positioned(top: 2, right: 2, child: Icon(Icons.check, size: 12, color: Warna.tinta950)),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class _Keterangan extends StatelessWidget {
  const _Keterangan({required this.warna, required this.teks, this.tepi = false});

  final Color warna;
  final String teks;
  final bool tepi;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: warna,
          borderRadius: BorderRadius.circular(4),
          border: tepi ? Border.all(color: Warna.garisTegas) : null,
        ),
      ),
      const SizedBox(width: 6),
      Text(teks, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Warna.teks)),
    ],
  );
}

class _Pewaktu extends StatelessWidget {
  const _Pewaktu({required this.sisa});

  final Duration sisa;

  @override
  Widget build(BuildContext context) {
    final genting = sisa.inSeconds <= 300;
    return Semantics(
      label: 'Sisa waktu ${formatHitungMundur(sisa)}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: genting ? Warna.salah : Warna.tintaMuda, borderRadius: Sudut.rPil),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.timer_outlined, size: 18, color: genting ? Colors.white : Warna.tintaTua),
            const SizedBox(width: 6),
            Text(
              formatHitungMundur(sisa),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: genting ? Colors.white : Warna.tintaTua,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IndikatorSimpan extends StatelessWidget {
  const _IndikatorSimpan({required this.status, required this.ulangi, this.ringkas = false});

  final _StatusSimpan status;
  final VoidCallback ulangi;

  /// Ponsel: gagal simpan berupa tombol ikon bertooltip supaya judul subtes tidak terhimpit.
  final bool ringkas;

  @override
  Widget build(BuildContext context) => switch (status) {
    _StatusSimpan.tersimpan => const Tooltip(
      message: 'Semua jawaban tersimpan',
      child: Icon(Icons.cloud_done_outlined, color: Warna.benar),
    ),
    _StatusSimpan.menyimpan => const Tooltip(
      message: 'Menyimpan jawaban...',
      child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
    ),
    _StatusSimpan.terputus => const Tooltip(
      message: 'Koneksi terputus. Menunggu tersambung lagi.',
      child: Icon(Icons.cloud_off, color: Warna.raguTeks),
    ),
    _StatusSimpan.gagal when ringkas => IconButton(
      key: const ValueKey('gagal-simpan'),
      tooltip: 'Gagal menyimpan. Coba lagi',
      onPressed: ulangi,
      icon: const Icon(Icons.cloud_off, color: Warna.salah),
    ),
    _StatusSimpan.gagal => TextButton.icon(
      key: const ValueKey('gagal-simpan'),
      onPressed: ulangi,
      icon: const Icon(Icons.cloud_off, color: Warna.salah),
      label: const Text('Gagal menyimpan. Coba lagi', style: TextStyle(color: Warna.salah)),
    ),
  };
}

/// Lapisan pengawasan di atas soal: tanda air berisi identitas peserta, penutup saat peserta
/// meninggalkan halaman, dan ajakan masuk layar penuh.
class _BingkaiPengawasan extends StatelessWidget {
  const _BingkaiPengawasan({
    required this.aktif,
    required this.tandaAir,
    required this.tertutup,
    required this.menungguLayarPenuh,
    required this.onLanjutkan,
    required this.onLayarPenuh,
    required this.child,
  });

  final bool aktif;
  final String tandaAir;
  final bool tertutup;
  final bool menungguLayarPenuh;
  final VoidCallback onLanjutkan;
  final VoidCallback onLayarPenuh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!aktif) return child;
    final tema = Theme.of(context);
    Widget penutup({
      required IconData ikon,
      required String judul,
      required String isi,
      required String tombol,
      required VoidCallback aksi,
    }) => Positioned.fill(
      child: ColoredBox(
        color: Warna.kertas,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            // Bisa digulir: di ponsel mendatar tombolnya berada di bawah tepi layar.
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(ikon, size: 48, color: Warna.tinta),
                  const SizedBox(height: Jarak.s3),
                  Text(
                    judul,
                    textAlign: TextAlign.center,
                    style: tema.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: Jarak.s2),
                  Text(isi, textAlign: TextAlign.center),
                  const SizedBox(height: Jarak.s5),
                  FilledButton(onPressed: aksi, child: Text(tombol)),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Stack(
      children: [
        Positioned.fill(
          child: ExcludeFocus(
            excluding: tertutup || menungguLayarPenuh,
            child: ExcludeSemantics(excluding: tertutup || menungguLayarPenuh, child: child),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(child: CustomPaint(painter: _PelukisTandaAir(tandaAir))),
        ),
        if (menungguLayarPenuh)
          penutup(
            ikon: Icons.fullscreen,
            judul: 'Kerjakan dalam layar penuh',
            isi: 'Tryout ini wajib dikerjakan dalam layar penuh. Keluar dari layar penuh atau pindah tab akan tercatat.',
            tombol: 'Masuk layar penuh',
            aksi: onLayarPenuh,
          )
        else if (tertutup)
          penutup(
            ikon: Icons.visibility_off_outlined,
            judul: 'Soal disembunyikan',
            isi: 'Kamu meninggalkan halaman tryout, dan ini sudah tercatat. Waktu tetap berjalan.',
            tombol: 'Lanjutkan mengerjakan',
            aksi: onLanjutkan,
          ),
      ],
    );
  }
}

class _PelukisTandaAir extends CustomPainter {
  _PelukisTandaAir(this.teks);

  final String teks;

  @override
  void paint(Canvas canvas, Size size) {
    final tp = TextPainter(
      text: TextSpan(
        text: teks,
        style: TextStyle(fontFamily: keluargaFont, color: Warna.tinta950.withValues(alpha: 0.08), fontSize: 14, fontWeight: FontWeight.w600),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.rotate(-0.35);
    final langkahX = tp.width + 80;
    const langkahY = 110.0;
    for (var y = -size.width; y < size.height + size.width; y += langkahY) {
      final geser = ((y / langkahY).round() % 2) * langkahX / 2;
      for (var x = -size.width; x < size.width * 2; x += langkahX) {
        tp.paint(canvas, Offset(x + geser, y));
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PelukisTandaAir lama) => lama.teks != teks;
}
