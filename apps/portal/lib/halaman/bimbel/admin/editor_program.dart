import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_program.dart';
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/sebutan_id.dart';
import '../../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../../util/judul_tab.dart' show ulangJudulTab;
import '../../../util/tutup_popup.dart' show tutupPopup;
import '../../../widget/bilah_aksi.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import '../../admin/admin_shell.dart' show AdminShell;
import 'jadwal/kesiapan_provider.dart' show kesiapanLengkap, kesiapanProgramProvider, kesiapanTerbukaProvider;
import 'jadwal/pindah_langkah.dart';
import 'langkah_absen_seminar.dart';
import 'langkah_info.dart';
import 'langkah_jadwal.dart';
import 'langkah_kabar.dart';
import 'langkah_lanjutan.dart';
import 'langkah_pemantauan.dart';
import 'langkah_pendaftar.dart';
import 'langkah_pendaftaran.dart';
import 'langkah_penempatan.dart';
import 'langkah_hadiah.dart';
import 'langkah_peringkat.dart';
import 'langkah_poin.dart';
import 'langkah_sertifikat.dart';
import 'langkah_struktur.dart';
import 'panel_kesiapan.dart';
import 'widget_program.dart';

class _DefLangkah {
  const _DefLangkah(this.id, this.label, this.ikon, [this.keterangan = '']);

  final String id;
  final String label;
  final IconData ikon;

  /// Keterangan singkat di kepala langkah. Kosong untuk langkah yang menulis kepalanya sendiri (Pendaftar, Penempatan,
  /// Peringkat).
  final String keterangan;
}

const _info = _DefLangkah('info', 'Info', Icons.info_outline, 'Judul, deskripsi, cara nama tampil di papan peringkat, dan tanggal program berakhir.');
const _struktur = _DefLangkah('struktur', 'Struktur', Icons.account_tree_outlined, 'Kelas, mata pelajaran, dan fase. Setelah disimpan, pertemuannya dibuat dari sini.');
const _pendaftaran = _DefLangkah('pendaftaran', 'Pendaftaran', Icons.how_to_reg_outlined, 'Waktu buka dan tutup, kuota, info, dan pertanyaan tambahan untuk setiap peran.');
const _pendaftar = _DefLangkah('pendaftar', 'Pendaftar', Icons.groups_outlined);
const _absen = _DefLangkah('absen', 'Absen', Icons.qr_code_2, 'Di hari acara: buka absen, tampilkan layar QR, dan pantau siapa yang sudah hadir.');
const _penempatan = _DefLangkah('penempatan', 'Penempatan', Icons.grid_view);
const _jadwal = _DefLangkah('jadwal', 'Jadwal', Icons.calendar_month_outlined, 'Tanggal dan jam tiap pertemuan, per fase. Jadwal yang bertabrakan diberi tanda.');
const _poin = _DefLangkah('poin', 'Poin', Icons.emoji_events_outlined, 'Poin hadir, lintas kelas, bonus, dan abstrak, serta pergantian kode QR, lama absen, dan masa abstrak.');
const _pemantauan = _DefLangkah('pemantauan', 'Pemantauan', Icons.monitor_heart_outlined, 'Kesiapan operasional dan kehadiran tiap pertemuan selama kelas berjalan.');
const _peringkat = _DefLangkah('peringkat', 'Peringkat', Icons.leaderboard_outlined);
const _hadiah = _DefLangkah('hadiah', 'Hadiah', Icons.redeem_outlined);
const _kabar = _DefLangkah('kabar', 'Kabar', Icons.campaign_outlined);
const _sertifikat = _DefLangkah(
  'sertifikat',
  'Sertifikat',
  Icons.workspace_premium_outlined,
  'Templat nomor, penerima, berkas dari Canva, dan kapan sertifikat bisa dibuka. Tetap bisa diatur setelah program selesai.',
);
const _lanjutan = _DefLangkah('lanjutan', 'Lanjutan', Icons.tune, 'Status program, salin ke angkatan baru, data contoh, rekaman, dan hapus program.');

/// Lebar kolom halaman editor: header, isi semua langkah, dan tombol Simpan mulai di tepi kiri yang sama. Langkah yang lebih
/// sempit rata kiri di dalamnya.
const double _lebarKolom = 1100;

/// Keterangan langkah untuk seminar, bila berbeda: tanpa papan peringkat, fase, peran selain peserta, salinan, dan rekaman.
const Map<String, String> _keteranganSeminar = {
  'info': 'Judul, deskripsi, waktu, dan tempat acara.',
  'pendaftaran': 'Waktu buka dan tutup, kuota, info, dan pertanyaan tambahan.',
  'lanjutan': 'Status program dan hapus program.',
};

const List<_DefLangkah> _langkahBimbel = [_info, _struktur, _pendaftaran, _pendaftar, _penempatan, _jadwal, _poin, _pemantauan, _peringkat, _hadiah, _kabar, _sertifikat, _lanjutan];
const List<_DefLangkah> _langkahSeminar = [_info, _pendaftaran, _pendaftar, _absen, _kabar, _sertifikat, _lanjutan];

/// Langkah persiapan, diatur sebelum pendaftaran berjalan. Langkah sesudahnya menjalankan program: memilih pendaftar,
/// menempatkan, menjadwalkan, memantau, dan menutup program. Urutan langkah tetap seperti di panduan admin.
const Set<String> _langkahSiapkan = {'info', 'struktur', 'pendaftaran'};

String _kelompok(String id) => _langkahSiapkan.contains(id) ? 'Siapkan' : 'Jalankan';

/// Editor satu program (rute `/admin/program/:id?tab=<langkah>&bagian=<bagian>`): kerangka dengan navigasi langkah, panel
/// kesiapan, penyimpanan per langkah, dan penjagaan perubahan yang belum disimpan.
class HalamanEditorProgram extends ConsumerStatefulWidget {
  const HalamanEditorProgram({super.key, required this.programId, this.tab, this.bagian});

  final String programId;

  /// Nama langkah dari query `tab`; tidak dikenal atau kosong berarti `info`.
  final String? tab;

  /// Bagian langkah dari query `bagian` (mis. tab peran `tentor` di Pendaftaran); null bila tidak ada.
  final String? bagian;

  @override
  ConsumerState<HalamanEditorProgram> createState() => _HalamanEditorProgramState();
}

class _HalamanEditorProgramState extends ConsumerState<HalamanEditorProgram> with WidgetsBindingObserver {
  late String _langkah;
  late final PenandaSuntingan _penanda;
  late final LapisanTerbuka _lapisan;
  bool _nilaiBerubah = false;

  bool get _berubah => _nilaiBerubah;

  /// Setiap perubahan tanda diteruskan ke penjaga rute (onExit di rute.dart), yang menahan Back peramban dan navigasi lain
  /// di luar tombol kembali halaman ini.
  set _berubah(bool nilai) {
    _nilaiBerubah = nilai;
    _penanda.atur(this, nilai, lingkup: _alamat);
  }

  String get _alamat => Rute.adminProgramEditor(widget.programId);

  /// Dinaikkan saat "Muat ulang" supaya langkah dibangun ulang dari data terbaru.
  int _versi = 0;

  /// Naik setiap kali langkahnya dibangun baru dari data program: dibuka, atau dimuat ulang. Menunjukkan apakah langkah di layar
  /// masih langkah yang sama dengan saat simpanannya dikirim.
  int _nomorLangkah = 0;
  String? _langkahTerpasang;

  /// Bagian langkah yang terakhir diminta (tautan panel kesiapan atau query `bagian`), diteruskan ke langkah lewat
  /// [KonteksLangkah.bagian]. [_nomorBagian] membuat setiap permintaan unik.
  PermintaanBagian? _bagian;
  int _nomorBagian = 0;

  PermintaanBagian? _mintaBagian(String? bagian) => bagian == null || bagian.isEmpty ? null : PermintaanBagian(bagian, ++_nomorBagian);

  /// Token konkurensi `simpan`: `diperbarui` program saat dimuat atau setelah simpanan sendiri. Berbeda dengan `diperbarui`
  /// terkini berarti orang lain mengubah program.
  int? _token;
  bool _tokenSiap = false;

  /// Simpanan langkah sedang dikirim. Dokumen hasilnya biasanya sampai sebelum jawaban server.
  bool _mengirim = false;

  /// Baru menyimpan: ambil token dari kemunculan data berikutnya (itu hasil simpanan kita sendiri).
  bool _adopsi = false;

  /// Simpanan yang jawabannya hilang (koneksi putus atau batas waktu): program sebelum simpanan itu, dan nama langkahnya (bisa
  /// lebih dari satu bila beberapa simpanan berturut-turut hilang) dengan [_nomorLangkah] saat pertama dikirim; null = tidak ada.
  /// Dokumen program berikutnya yang menunjukkan apakah simpanan itu masuk.
  ({ProgramBimbel program, Map<String, int> langkah})? _putus;

  /// Langkah di layar dibuka lagi sebelum simpanan yang jawabannya hilang tampak di dokumen, dan sudah ditulisi: isian lainnya dari
  /// program lama, jadi menyimpannya akan mengembalikan simpanan itu. Tokennya sengaja dibiarkan basi sampai dimuat ulang.
  bool _isianLama = false;
  bool _konflik = false;
  List<String> _peringatan = const [];

  /// Tombol Simpan langkah yang sedang dibuka (lewat [BarisSimpan] langkahnya), ditampilkan di bilah yang menempel di bawah.
  final PengendaliBilahSimpan _bilahSimpan = PengendaliBilahSimpan();

  /// Bilah Simpan itu di layar. Pesan tampil di atasnya, supaya sesudah satu simpanan tombolnya langsung bisa ditekan lagi.
  final GlobalKey _kunciBilah = GlobalKey(debugLabel: 'bilah-simpan');

  double _tinggiBilah() => _kunciBilah.currentContext?.size?.height ?? 0;

  /// Pesan dari editor sendiri; pesan dari langkahnya memakai [PijakanPesan] di [_isi].
  void _pesan(String teks, {bool galat = false}) => tampilkanPesan(context, teks, galat: galat, diAtas: _tinggiBilah());

  /// Kunci chip langkah di ponsel, dan butir daftar langkah di layar lebar (awalan `rel-`), supaya langkah aktif bisa digulir ke
  /// tengah.
  final Map<String, GlobalKey> _kunciChip = {};

  final ScrollController _gulirRel = ScrollController();

  /// Isi langkah berpindah tempat di pohon widget saat lebar layar melewati 900 (tablet diputar, jendela diubah ukurannya).
  /// Kunci ini memindahkan State-nya ikut serta, jadi isian yang belum disimpan tidak hilang.
  final GlobalKey _kunciIsi = GlobalKey(debugLabel: 'isi-langkah');

  /// Langkah (dengan program, susunan, dan ukuran layarnya) yang terakhir digulir ke tengah; null = belum.
  String? _chipTengah;

  /// Ponsel: isi langkah sudah digulir turun, jadi panel kesiapan di header disembunyikan. Kembali false begitu isi digulir ke
  /// paling atas atau langkah berganti.
  bool _isiDigulir = false;
  String? _langkahDigulir;

  /// Langkah yang ditunjuk alamat. Alamat pertama editor tidak memuat `tab`; Back browser ke sana berarti kembali ke Info.
  static String _tabAlamat(HalamanEditorProgram w) => w.tab ?? 'info';

  @override
  void initState() {
    super.initState();
    _penanda = ref.read(suntinganBelumDisimpanProvider);
    _lapisan = ref.read(lapisanTerbukaProvider);
    _langkah = _tabAlamat(widget);
    _bagian = _mintaBagian(widget.bagian);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _penanda.lepas(this);
    _bilahSimpan.dispose();
    _gulirRel.dispose();
    super.dispose();
  }

  /// Keyboard layar muncul atau hilang. Di `AdminShell` editor ini berada di dalam body Scaffold lain, yang membuang
  /// `viewInsets` dari MediaQuery anaknya, jadi perubahan keyboard tidak sampai lewat MediaQuery: bangun ulang dari sini.
  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final k = _keyboardView(context);
    if (k != _keyboardTerakhir) setState(() => _keyboardTerakhir = k);
  }

  double _keyboardTerakhir = 0;

  double _keyboardView(BuildContext context) => MediaQueryData.fromView(View.of(context)).viewInsets.bottom;

  /// Tinggi keyboard layar (dp). Dibaca juga dari View karena MediaQuery di bawah Scaffold induk selalu 0 (lihat
  /// [didChangeMetrics]).
  double _tinggiKeyboard(BuildContext context) => math.max(MediaQuery.viewInsetsOf(context).bottom, _keyboardView(context));

  /// Ciutkan header saat isi digulir turun cukup jauh, dan buka lagi di paling atas. Hanya bila isinya cukup panjang
  /// ([ruangBebas] = batas tinggi header, paling banyak yang dibebaskan saat menciut): kalau tidak, menciutkan header membuat
  /// isi muat satu layar, posisi gulir kembali ke 0, header membuka lagi, dan seterusnya.
  bool _pantauGulir(ScrollUpdateNotification n, double ruangBebas) {
    if (n.metrics.axis != Axis.vertical) return false;
    final px = n.metrics.pixels;
    if (!_isiDigulir && px > 24 && n.metrics.maxScrollExtent > ruangBebas) {
      setState(() => _isiDigulir = true);
    } else if (_isiDigulir && px <= 0) {
      setState(() => _isiDigulir = false);
    }
    return false;
  }

  @override
  void didUpdateWidget(HalamanEditorProgram lama) {
    super.didUpdateWidget(lama);
    final tab = _tabAlamat(widget);
    if (lama.programId != widget.programId) {
      _berubah = false;
      _versi = 0;
      _tokenSiap = false;
      _mengirim = false;
      _adopsi = false;
      _putus = null;
      _isianLama = false;
      _langkahTerpasang = null;
      _konflik = false;
      _peringatan = const [];
      _langkah = tab;
      _bagian = _mintaBagian(widget.bagian);
    } else if (_tabAlamat(lama) != tab && tab != _langkah) {
      // Alamat berganti langkah (Back peramban, tautan). Rutenya tetap sama, jadi penjaga rute dan penutup popup tidak ikut
      // bekerja: detail yang menutupi langkah ini, tulisan yang belum disimpan, dan dialog yang terbuka diurus di sini.
      if (_lapisan.adaDi(_alamat) || _penanda.adaDi(_alamat)) {
        final bagian = widget.bagian;
        final bagianLama = lama.bagian;
        WidgetsBinding.instance.addPostFrameCallback((_) => _pindahDariAlamat(tab, bagian, bagianLama));
      } else {
        _langkah = tab;
        _bagian = _mintaBagian(widget.bagian);
        WidgetsBinding.instance.addPostFrameCallback((_) => _tutupPopup());
      }
    } else if (lama.bagian != widget.bagian && widget.bagian != null && widget.bagian != _bagian?.bagian) {
      // Alamat berganti bagian di langkah yang sama (Back peramban, tautan): buka bagian itu.
      _bagian = _mintaBagian(widget.bagian);
    }
  }

  List<_DefLangkah> _daftar(ProgramBimbel p) => p.bimbel ? _langkahBimbel : _langkahSeminar;

  String _langkahAktif(ProgramBimbel p) {
    final daftar = _daftar(p);
    return daftar.any((d) => d.id == _langkah) ? _langkah : 'info';
  }

  _DefLangkah _defAktif(ProgramBimbel p) => _daftar(p).firstWhere((d) => d.id == _langkahAktif(p));

  void _ke(String path) {
    final router = GoRouter.maybeOf(context);
    if (router != null) router.go(path);
  }

  void _tutupPopup() {
    if (mounted) tutupPopup(Navigator.maybeOf(context, rootNavigator: true));
  }

  Future<bool> _bolehBuang(String judul, String ya) async {
    if (!_penanda.adaDi(_alamat)) return true;
    return _penanda.tanya(
      () => konfirmasi(context, judul: judul, isi: 'Perubahan di langkah ini belum disimpan dan akan hilang.', ya: ya, bahaya: true),
    );
  }

  /// Buka langkah [id], dan bila ada, [bagian] di dalamnya. Langkah yang sudah terbuka hanya diberi permintaan bagian baru
  /// (perubahannya tidak hilang); pindah ke langkah lain meminta konfirmasi bila ada perubahan yang belum disimpan.
  Future<void> _pilih(ProgramBimbel p, String id, {String? bagian}) async {
    if (!_daftar(p).any((d) => d.id == id)) return;
    if (id == _langkahAktif(p)) {
      if (bagian == null) return;
      setState(() => _bagian = _mintaBagian(bagian));
      _ke(Rute.adminProgramEditor(widget.programId, langkah: id, bagian: bagian));
      return;
    }
    if (!await _bolehBuang('Pindah langkah?', 'Buang dan pindah') || !mounted) return;
    setState(() {
      _langkah = id;
      _bagian = _mintaBagian(bagian);
      _berubah = false;
      _peringatan = const [];
    });
    _ke(Rute.adminProgramEditor(widget.programId, langkah: id, bagian: bagian));
  }

  /// Alamat menunjuk langkah [tujuan] saat langkah ini punya perubahan, atau tertutup detail yang memenuhi layar ponsel. Detail
  /// itu saja yang ditutup. Selain itu bertanya: Batal mengembalikan alamat ke langkah yang sedang dibuka (dengan [bagianLama]),
  /// buang pindah ke [tujuan] dan menutup dialog yang tulisannya dibuang.
  Future<void> _pindahDariAlamat(String tujuan, String? bagian, String? bagianLama) async {
    if (!mounted || tujuan == _langkah) return;
    final lapisan = _lapisan.adaDi(_alamat);
    if (lapisan) _lapisan.tutupDi(_alamat);
    final ya = !lapisan && await _bolehBuang('Pindah langkah?', 'Buang dan pindah');
    if (!mounted) return;
    if (!ya) {
      _ke(Rute.adminProgramEditor(widget.programId, langkah: _langkah, bagian: bagianLama));
      // Browser sudah memakai judul langkah yang dituju Kembali.
      final router = GoRouter.maybeOf(context);
      if (router != null) ulangJudulTab(router);
      return;
    }
    _tutupPopup();
    setState(() {
      _langkah = tujuan;
      _bagian = _mintaBagian(bagian);
      _berubah = false;
      _peringatan = const [];
    });
  }

  Future<void> _kembali() async {
    if (!await _bolehBuang('Tinggalkan halaman?', 'Buang dan keluar') || !mounted) return;
    setState(() => _berubah = false);
    _ke('/admin/program');
  }

  Future<void> _muatUlang() async {
    if (!await _bolehBuang('Muat ulang program?', 'Buang dan muat ulang') || !mounted) return;
    setState(() {
      _versi++;
      // Langkahnya dibangun ulang: panel pendaftar yang ditunjuk alamat sudah pernah dibuka.
      if (_langkah == 'pendaftar') _bagian = null;
      _berubah = false;
      _konflik = false;
      _tokenSiap = false;
      _adopsi = false;
      _putus = null;
      _isianLama = false;
      _peringatan = const [];
    });
  }

  /// Kirim satu langkah ke `kelolaProgram.simpan` dengan token konkurensi. Null bila berhasil, selain itu pesan galat.
  Future<String?> _simpan(Map<String, Object?> perubahan, {String? konfirmasi, bool diam = false}) async {
    final program = ref.read(programBimbelProvider(widget.programId)).value;
    // Diambil sebelum menunggu: admin bisa sudah pindah langkah saat jawabannya hilang.
    final langkah = program == null ? '' : _defAktif(program).label;
    final nomor = _nomorLangkah;
    setState(() => _mengirim = true);
    try {
      final hasil = await ref
          .read(fungsiBimbelProvider)
          .simpanProgram(programId: widget.programId, perubahan: perubahan, diperbaruiMs: _token, konfirmasi: konfirmasi);
      if (!mounted) return null;
      setState(() {
        _mengirim = false;
        _adopsi = true;
        _putus = null;
        _konflik = false;
        _peringatan = hasil.peringatan;
      });
      if (!diam) _pesan('Perubahan disimpan.');
      if (hasil.perluHitungUlang) _hitungUlang();
      return null;
    } catch (e) {
      final galat = GalatBimbel.dari(e);
      final basi = galat.pesan == pesanKonflikSimpan;
      // Simpanan sebelumnya belum tampak di dokumen: tokennya basi karena simpanan itu sendiri, bukan karena orang lain.
      final olehSendiri = basi && (_adopsi || _putus != null);
      final pesan = olehSendiri
          ? pesanTungguSimpanan
          : basi && _isianLama
          ? _pesanIsianLama
          : galat.pesan;
      if (mounted) {
        setState(() {
          _mengirim = false;
          if (galat.jawabanHilang && program != null) _putus = (program: _putus?.program ?? program, langkah: {...?_putus?.langkah, langkah: _putus?.langkah[langkah] ?? nomor});
          if (basi && !olehSendiri) _konflik = true;
        });
        if (!diam) _pesan(pesan, galat: true);
      }
      return pesan;
    }
  }

  /// Simpanan yang jawabannya hilang ternyata sudah masuk ke dokumen program. Isian di layar tetap, jadi admin masih bisa menekan
  /// Simpan lagi. [langkah] disebut karena admin bisa sudah pindah ke langkah lain yang isiannya belum disimpan. Nama tampil yang
  /// ikut berganti dihitung ulang seperti sesudah simpanan yang jawabannya sampai.
  void _ternyataTersimpan(Iterable<String> langkah, {required bool namaBerganti}) {
    if (!mounted) return;
    final teks = 'Perubahan di langkah ${langkah.join(' atau ')} ternyata sudah tersimpan.';
    if (namaBerganti) {
      _hitungUlang(teks);
    } else {
      _pesan(teks);
    }
  }

  /// Nama tampil berubah: hitung ulang skor sampai selesai (kontrak bagian 8.3).
  Future<void> _hitungUlang([String tersimpan = 'Perubahan disimpan.']) async {
    if (mounted) _pesan('$tersimpan Menghitung ulang nama di peringkat.');
    try {
      await ref.read(fungsiBimbelProvider).hitungUlangSkorSemua(widget.programId);
      if (mounted) _pesan('Nama di peringkat sudah diperbarui.');
    } catch (e) {
      if (mounted) _pesan('Perubahan tersimpan, tetapi peringkat belum dihitung ulang: ${GalatBimbel.dari(e).pesan}', galat: true);
    }
  }

  // ---------------------------------------------------------------------------------------------
  // Tampilan

  /// Jumlah butir kesiapan per peran, untuk lencana tab langkah Pendaftaran bimbel. Hanya dibaca saat langkah itu terbuka dan
  /// panel kesiapan tampil (program belum selesai): panel sudah memuat datanya, jadi tidak ada panggilan tambahan.
  Map<String, int> _peringatanBagian(ProgramBimbel p, String langkah) {
    if (langkah != 'pendaftaran' || !p.bimbel || programBacaSaja(p)) return const {};
    final t = ref.watch(kesiapanProgramProvider(p.id)).value;
    if (t == null) return const {};
    final hitung = <String, int>{};
    for (final b in kesiapanLengkap(ref, p, t).tombol) {
      final g = b.bagian;
      if (g != null) hitung[g] = (hitung[g] ?? 0) + 1;
    }
    return hitung;
  }

  Widget _isi(ProgramBimbel p, String id) {
    final konteks = KonteksLangkah(
      peringatanBagian: _peringatanBagian(p, id),
      program: p,
      bacaSaja: programBacaSaja(p),
      simpan: _simpan,
      padaBerubah: (b) {
        if (mounted && _berubah != b) setState(() => _berubah = b);
      },
      padaTulisSendiri: (akan) {
        if (mounted) setState(() => _adopsi = akan);
      },
      // Awal kalimat PESAN_SINKRON di functions/src/bimbel/program/simpan.ts. Catatan lain tetap tampil.
      padaPertemuanSelaras: () {
        if (mounted) setState(() => _peringatan = [for (final p in _peringatan) if (!p.startsWith('Struktur berubah setelah pertemuan dibuat.')) p]);
      },
      bagian: _bagian,
    );
    final kunci = ValueKey('$id-$_versi');
    final langkah = switch (id) {
      'struktur' => LangkahStruktur(key: kunci, konteks: konteks),
      'pendaftaran' => LangkahPendaftaran(key: kunci, konteks: konteks),
      'jadwal' => LangkahJadwal(key: kunci, programId: p.id, tepi: true),
      'poin' => LangkahPoin(key: kunci, konteks: konteks),
      'lanjutan' => LangkahLanjutan(key: kunci, konteks: konteks),
      'pendaftar' => LangkahPendaftar(key: kunci, programId: p.id, bagian: _bagian),
      'absen' => LangkahAbsenSeminar(key: kunci, programId: p.id),
      'penempatan' => LangkahPenempatan(key: kunci, programId: p.id),
      'pemantauan' => LangkahPemantauan(key: kunci, programId: p.id),
      'peringkat' => LangkahPeringkat(key: kunci, programId: p.id),
      'hadiah' => LangkahHadiah(key: kunci, programId: p.id),
      'kabar' => LangkahKabar(key: kunci, program: p),
      'sertifikat' => LangkahSertifikat(key: kunci, konteks: konteks),
      _ => LangkahInfo(key: kunci, konteks: konteks),
    };
    final def = _daftar(p).firstWhere((d) => d.id == id, orElse: () => _info);
    return InfoLangkah(
      judul: def.label,
      keterangan: p.bimbel ? def.keterangan : (_keteranganSeminar[def.id] ?? def.keterangan),
      kelompok: _kelompok(def.id),
      // Langkah tanpa KonteksLangkah (Jadwal, Penempatan, Hadiah, Kabar) melapor perubahannya lewat saluran ini, dan meminta
      // pindah langkah (mis. "Ke langkah Struktur") lewat PindahLangkahNotification.
      child: NotificationListener<PindahLangkahNotification>(
        onNotification: (n) {
          _pilih(p, n.langkah, bagian: n.bagian);
          return true;
        },
        child: SaluranBerubah(
          padaBerubah: konteks.padaBerubah,
          child: PijakanPesan(
            tinggi: _tinggiBilah,
            child: WadahBilahSimpan(pengendali: _bilahSimpan, child: langkah),
          ),
        ),
      ),
    );
  }

  /// Gulir langkah berkunci [kunci] di [_kunciChip] ke tengah daftarnya. Tanpa animasi saat editor baru dibuka.
  void _tengahkanChip(String kunci, {required bool animasi}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _kunciChip[kunci]?.currentContext;
      if (!mounted || c == null) return;
      animasi ? tunjukkanDiLayar(c, posisi: 0.5) : Scrollable.ensureVisible(c, alignment: 0.5);
    });
  }

  /// Daftar langkah di layar lebar: ListTile berikon dengan subjudul kelompok ("Siapkan", "Jalankan").
  Widget _rail(ProgramBimbel p, String aktif) {
    final daftar = _daftar(p);
    final tema = Theme.of(context).textTheme;
    final isi = <Widget>[];
    for (var i = 0; i < daftar.length; i++) {
      final d = daftar[i];
      final dipilih = d.id == aktif;
      if (i == 0 || _kelompok(d.id) != _kelompok(daftar[i - 1].id)) {
        isi.add(
          Padding(
            padding: EdgeInsets.fromLTRB(Jarak.s3, i == 0 ? Jarak.s2 : Jarak.s5, Jarak.s3, Jarak.s2),
            child: Semantics(header: true, child: Text(_kelompok(d.id).toUpperCase(), style: tema.eyebrow)),
          ),
        );
      }
      isi.add(
        Padding(
          key: _kunciChip.putIfAbsent('rel-${d.id}', GlobalKey.new),
          padding: const EdgeInsets.only(bottom: 2),
          child: ListTile(
            key: ValueKey('langkah-${d.id}'),
            selected: dipilih,
            leading: Icon(d.ikon),
            title: Text(d.label),
            titleTextStyle: tema.titleSmall?.copyWith(fontWeight: dipilih ? FontWeight.w700 : FontWeight.w500, color: dipilih ? Warna.tinta900 : Warna.teks),
            iconColor: Warna.teksRedup,
            contentPadding: const EdgeInsets.symmetric(horizontal: Jarak.s3),
            horizontalTitleGap: Jarak.s3,
            // Ketiga belas langkah bimbel muat tanpa menggulir di layar 1440 x 900.
            minTileHeight: 48,
            onTap: () => _pilih(p, d.id),
          ),
        ),
      );
    }
    return SizedBox(
      width: 232,
      child: Material(
        color: Colors.white,
        // Batang gulir selalu tampak bila daftarnya tidak muat (laptop): tanda bahwa masih ada langkah di luar layar. Semua butir
        // dibangun, supaya langkah aktif yang jauh di bawah bisa digulir ke tengah.
        child: Scrollbar(
          controller: _gulirRel,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _gulirRel,
            padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s3, Jarak.s3, Jarak.s6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: isi),
          ),
        ),
      ),
    );
  }

  /// Daftar langkah di ponsel: deretan chip bergulir di antara tombol langkah sebelumnya dan berikutnya. Tepi deretan memudar
  /// supaya jelas masih ada chip di luar layar, dan chip aktif selalu digulir ke tengah. Garis tipis memisahkan kelompok.
  Widget _deretChip(ProgramBimbel p, String aktif) {
    final daftar = _daftar(p);
    final i = daftar.indexWhere((d) => d.id == aktif);
    const pudar = 20.0;
    final chip = <Widget>[];
    for (var j = 0; j < daftar.length; j++) {
      final d = daftar[j];
      if (j > 0 && _kelompok(d.id) != _kelompok(daftar[j - 1].id)) {
        chip.add(
          const Padding(
            padding: EdgeInsets.only(right: Jarak.s2),
            child: SizedBox(height: 28, child: VerticalDivider(width: 1, thickness: 1, color: Warna.tinta200)),
          ),
        );
      }
      chip.add(
        KeyedSubtree(
          key: _kunciChip.putIfAbsent(d.id, GlobalKey.new),
          child: Padding(
            padding: const EdgeInsets.only(right: Jarak.s2),
            child: ChoiceChip(
              key: ValueKey('langkah-${d.id}'),
              label: Text(d.label),
              avatar: Icon(d.ikon, size: 18),
              selected: d.id == aktif,
              showCheckmark: false,
              materialTapTargetSize: MaterialTapTargetSize.padded,
              onSelected: (_) => _pilih(p, d.id),
            ),
          ),
        ),
      );
    }
    return Row(
      children: [
        IconButton(
          tooltip: 'Langkah sebelumnya',
          onPressed: i > 0 ? () => _pilih(p, daftar[i - 1].id) : null,
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) {
              final t = r.width <= 0 ? 0.0 : (pudar / r.width).clamp(0.0, 0.5);
              return LinearGradient(colors: const [Colors.transparent, Colors.white, Colors.white, Colors.transparent], stops: [0, t, 1 - t, 1]).createShader(r);
            },
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Jarak.s3, vertical: Jarak.s1),
              child: Row(children: chip),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Langkah berikutnya',
          onPressed: i >= 0 && i < daftar.length - 1 ? () => _pilih(p, daftar[i + 1].id) : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }

  /// Tombol panel kesiapan di bilah atas, untuk layar pendek yang sempit: di atas isiannya tidak ada tempat untuk panel itu. Null
  /// bila tidak ada yang bisa ditampilkan (seminar yang lengkap, program yang tidak bisa diubah lagi).
  Widget? _tombolKesiapan(ProgramBimbel p, String aktif) {
    if (programBacaSaja(p)) return null;
    final hasil = p.bimbel ? ref.watch(kesiapanProgramProvider(p.id)).value : null;
    final butir = !p.bimbel
        ? p.peranTanpaJenjang.length
        : hasil == null
        ? 0
        : kesiapanLengkap(ref, p, hasil).tombol.length;
    if (!p.bimbel && butir == 0) return null;
    return IconButton(
      key: const Key('buka-kesiapan'),
      tooltip: butir == 0 ? 'Kesiapan program' : 'Kesiapan program, $butir butir',
      onPressed: () => _bukaKesiapan(p, aktif),
      icon: Badge(isLabelVisible: butir > 0, label: Text('$butir'), child: const Icon(Icons.fact_check_outlined)),
    );
  }

  /// Panel kesiapan di jendela sendiri. Sama dengan membuka panel yang terlipat: hasilnya diperiksa ulang, dan panelnya tetap
  /// terbuka bila layarnya diputar.
  Future<void> _bukaKesiapan(ProgramBimbel p, String aktif) {
    if (p.bimbel) {
      ref.read(kesiapanTerbukaProvider(p.id).notifier).atur(true);
      ref.invalidate(kesiapanProgramProvider(p.id));
    }
    return showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(Jarak.s3),
        child: NamaDialog(
          judul: 'Kesiapan program',
          child: Padding(
            padding: const EdgeInsets.all(Jarak.s2),
            // Tombol Tutup di samping, bukan di bawah: tinggi layarnya sudah habis untuk daftar butirnya.
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: PanelKesiapan(
                    programId: p.id,
                    langkahAktif: aktif,
                    gulirSemua: true,
                    padaLangkah: (l, {bagian}) {
                      Navigator.of(context).pop();
                      _pilih(p, l, bagian: bagian);
                    },
                  ),
                ),
                IconButton(tooltip: 'Tutup', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Header editor: status dan penanda "Belum disimpan", lalu spanduk dan panel kesiapan, setinggi paling banyak [tinggiMaks].
  /// [ringkas] (ruang sempit: sedang mengetik di ponsel, atau layar pendek) menaruh tombol Simpan di baris status.
  /// [mengetik] hanya menampilkan baris status itu. [tanpaKesiapan] (ponsel saat isi sudah digulir turun, atau mendatar) hanya
  /// menyembunyikan panel kesiapan (di layar pendek dibuka dari [_tombolKesiapan]): spanduk (catatan server sesudah Simpan,
  /// konflik) tetap terlihat.
  ///
  /// Tiap bagian punya ruang gulirnya sendiri: baris status paling banyak setengah tinggi header, lalu spanduk dan panel
  /// berbagi sisanya (panel dua kali bagian spanduk). Kepala panel kesiapan dengan tombol lipatnya jadi selalu terlihat, tidak
  /// ikut tergulir bersama spanduk. Susunan widgetnya selalu sama (yang disembunyikan hanya Offstage dengan flex 0), jadi panel
  /// kesiapan tetap hidup: datanya tidak dimuat ulang saat disembunyikan lalu ditampilkan lagi.
  Widget _bagianAtas(
    ProgramBimbel p, {
    required String aktif,
    required bool diubahLain,
    required bool mengetik,
    required bool ringkas,
    required bool tanpaKesiapan,
    required double tinggiMaks,
  }) {
    final selesai = p.status == StatusProgram.selesai;
    final dihapus = p.status == StatusProgram.dihapus;
    final bentrok = _konflik || diubahLain;
    final tepi = Jarak.tepi(context);
    final statusBaris = Wrap(
      spacing: Jarak.s2,
      runSpacing: Jarak.s2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        LabelStatusProgram(p.status),
        Label(p.jenis.label, warna: Warna.tintaTua),
        if (p.uji) const Label('Uji', nada: Nada.peringatan),
        if (_berubah)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.edit_note, size: 20, color: Warna.raguTeks),
              const SizedBox(width: Jarak.s1),
              Flexible(child: Text('Belum disimpan', style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Warna.raguTeks, fontWeight: FontWeight.w700))),
            ],
          ),
      ],
    );
    // Ruang isian sempit: tidak ada bilah bawah, tombol Simpan pindah ke kanan baris status, di luar ruang gulirnya supaya
    // selalu terlihat.
    final simpanRingkas = ListenableBuilder(
      listenable: _bilahSimpan,
      builder: (context, _) => !_bilahSimpan.aktif
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(left: Jarak.s2),
              child: FilledButton.tonal(
                key: const Key('simpan-langkah'),
                onPressed: _bilahSimpan.bisaSimpan ? _bilahSimpan.simpan : null,
                child: Text(_bilahSimpan.keadaan.sibuk ? 'Menyimpan...' : 'Simpan'),
              ),
            ),
    );
    final spanduk = <Widget>[
      if (selesai || dihapus) ...[
        const SizedBox(height: Jarak.s3),
        Spanduk(
          ikon: Icons.lock_outline,
          pesan: dihapus
              ? 'Program sedang dihapus. Isian tidak bisa diubah.'
              : p.bimbel
              ? 'Program ini sudah selesai dan tidak bisa diubah lagi. Yang masih bisa: kabar dan formulir, sertifikat, Konsultasi Jurusan, koreksi dan '
                    'hadiah poin, hitung ulang peringkat, dan menurunkan rekaman.'
              : 'Program ini sudah selesai dan tidak bisa diubah lagi. Yang masih bisa: kabar dan formulir, sertifikat, Konsultasi Jurusan, dan '
                    'daftar hadir.',
        ),
      ],
      // Selama dihapus, dokumennya berubah oleh penghapusan itu sendiri.
      if (bentrok && !dihapus) ...[
        const SizedBox(height: Jarak.s3),
        Spanduk(
          ikon: Icons.sync_problem,
          nada: Nada.bahaya,
          umumkan: true,
          pesan: _isianLama
              ? _pesanIsianLama
              : _konflik
              ? pesanKonflikSimpan
              : 'Program ini baru saja diubah orang lain. Muat ulang untuk melihat versi terbaru.',
          aksi: OutlinedButton.icon(onPressed: _muatUlang, icon: const Icon(Icons.refresh), label: const Text('Muat ulang')),
        ),
      ],
      if (_peringatan.isNotEmpty) ...[
        const SizedBox(height: Jarak.s3),
        Spanduk(
          nada: Nada.peringatan,
          pesan: 'Tersimpan, dengan catatan:\n${_peringatan.map((e) => '• ${pesanRamah(e, p)}').join('\n')}',
          aksi: TextButton(onPressed: () => setState(() => _peringatan = const []), child: const Text('Tutup catatan')),
        ),
      ],
    ];
    final spandukTerlihat = spanduk.isNotEmpty && !mengetik;
    final adaPanel = !selesai && !dihapus;
    final panelTerlihat = adaPanel && !tanpaKesiapan;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: math.max(0, tinggiMaks)),
      // heightFactor 1: setinggi isinya, tidak memenuhi batas tinggi seperti Align di [Lebar].
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _lebarKolom),
          child: Padding(
            padding: ringkas || tanpaKesiapan ? EdgeInsets.fromLTRB(tepi, Jarak.s1, tepi, Jarak.s1) : EdgeInsets.fromLTRB(tepi, Jarak.s3, tepi, Jarak.s3),
            child: LayoutBuilder(
              builder: (context, c) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: mengetik ? c.maxHeight : c.maxHeight / 2),
                    child: Row(
                      children: [
                        Expanded(child: SingleChildScrollView(primary: false, child: statusBaris)),
                        if (ringkas) simpanRingkas,
                      ],
                    ),
                  ),
                  Flexible(
                    flex: spandukTerlihat ? 1 : 0,
                    child: Offstage(
                      offstage: !spandukTerlihat,
                      child: SingleChildScrollView(primary: false, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: spanduk)),
                    ),
                  ),
                  Flexible(
                    flex: panelTerlihat ? 2 : 0,
                    child: Offstage(
                      offstage: !panelTerlihat,
                      child: adaPanel
                          ? Padding(
                              padding: EdgeInsets.only(top: p.bimbel ? Jarak.s3 : 0),
                              child: PanelKesiapan(
                                programId: p.id,
                                langkahAktif: aktif,
                                padaLangkah: (l, {bagian}) => _pilih(p, l, bagian: bagian),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Bilah Simpan yang menempel di bawah isi langkah: penanda "Belum disimpan"/"Tersimpan" dan tombol Simpan langkah yang
  /// sedang dibuka. Hanya untuk langkah berisian yang bisa diubah (yang memasang [BarisSimpan]); tidak tampil saat ruangnya
  /// sempit ([ringkas]): tombolnya ada di baris status.
  Widget _bilahBawah({required String aktif, required bool ringkas}) => ListenableBuilder(
    listenable: _bilahSimpan,
    builder: (context, _) {
      if (!_bilahSimpan.aktif || ringkas) return const SizedBox.shrink();
      final (:berubah, :sibuk) = _bilahSimpan.keadaan;
      return BilahAksi(
        key: _kunciBilah,
        // Selebar isian langkahnya, supaya tombolnya di ujung kanan formulir.
        maks: switch (aktif) {
          'info' || 'pendaftaran' || 'poin' => 760,
          'struktur' || 'sertifikat' => 900,
          _ => _lebarKolom,
        },
        keterangan: PenandaSimpan(berubah: berubah),
        aksi: [
          FilledButton(
            key: const Key('simpan-langkah'),
            onPressed: _bilahSimpan.bisaSimpan ? _bilahSimpan.simpan : null,
            child: sibuk
                ? const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 10), Flexible(child: Text('Menyimpan...'))],
                  )
                : const Text('Simpan'),
          ),
        ],
      );
    },
  );

  static const String _pesanIsianLama =
      'Langkah ini dibuka sebelum simpananmu masuk, jadi sebagian isiannya masih yang lama dan belum bisa disimpan. '
      'Salin dulu tulisan barumu, lalu muat ulang.';

  Widget _kerangka(ProgramBimbel p) {
    final aktif = _langkahAktif(p);
    // Langkah yang baru dibangun sekarang sudah memakai [p].
    final baruDibangun = _langkahTerpasang != '$aktif-$_versi';
    if (baruDibangun) _nomorLangkah++;
    // Token: diambil saat pertama dimuat, dan setelah simpanan sendiri bila data berikutnya sudah masuk. Setiap tulisan ke
    // dokumen program mencatat penulisnya, jadi perubahan orang lain tidak pernah dikira simpanan sendiri.
    final token = p.tokenKonkurensi;
    if (!_tokenSiap) {
      _token = token;
      _tokenSiap = true;
    }
    final ditulisSendiri = p.diperbaruiOleh == ref.watch(uidAktifProvider);
    if (token != _token && !_mengirim && (_adopsi || _putus != null)) {
      if (ditulisSendiri) {
        // Dengan _adopsi, dokumen ini hasil simpanan yang sudah dijawab, bukan bukti untuk simpanan yang jawabannya hilang.
        final putus = _adopsi ? null : _putus;
        if (putus != null) {
          final namaBerganti = putus.program.tampilNama != p.tampilNama;
          WidgetsBinding.instance.addPostFrameCallback((_) => _ternyataTersimpan(putus.langkah.keys, namaBerganti: namaBerganti));
        }
        // Langkah yang disimpan itu sudah dibuka lagi dari program lama: dibangun ulang dari dokumen ini, kecuali sudah ditulisi.
        final nomor = putus?.langkah[_defAktif(p).label];
        final dibukaLagi = nomor != null && nomor != _nomorLangkah && !baruDibangun;
        _isianLama = dibukaLagi && _berubah;
        if (!_isianLama) _token = token;
        if (dibukaLagi && !_berubah) {
          _versi++;
          _nomorLangkah++;
        }
      }
      _adopsi = false;
      _putus = null;
    }
    _langkahTerpasang = '$aktif-$_versi';
    if (_isianLama && baruDibangun) {
      // Pindah langkah: langkah yang baru dibuka sudah memakai dokumen ini.
      _isianLama = false;
      if (ditulisSendiri) {
        _token = token;
        _konflik = false;
      }
    }
    final diubahLain = token != _token && !(_mengirim && ditulisSendiri);
    final ukuran = MediaQuery.sizeOf(context);
    final lebar = ukuran.width >= 900;
    // Body Scaffold mengecil saat keyboard layar terbuka, tetapi MediaQuery.sizeOf tidak. Di ponsel header yang tinggi
    // (spanduk dan panel kesiapan) menghabiskan ruang isian, jadi saat mengetik header diciutkan ke baris status dan batas
    // tingginya dihitung dari ruang yang tersisa di atas keyboard. Saat isi sudah digulir turun, panel kesiapan disembunyikan.
    // Di layar pendek (ponsel mendatar) header, deretan langkah, dan bilah Simpan bersama-sama lebih tinggi daripada layarnya:
    // bilah Simpan dan panel kesiapan menyingkir, dan selagi mengetik juga bilah judul dan deretan langkah.
    final keyboard = _tinggiKeyboard(context);
    final pendek = ukuran.height < AdminShell.tinggiPendek;
    if (_langkahDigulir != aktif) {
      _langkahDigulir = aktif;
      _isiDigulir = false;
    }
    final mengetik = keyboard > 0 && (!lebar || pendek);
    final hanyaIsian = mengetik && pendek;
    final ringkas = mengetik || pendek;
    final tanpaKesiapan = mengetik || (!lebar && (pendek || _isiDigulir));
    // Layar lebar memberi header lebih banyak ruang (55%): panel kesiapan terlipat sejak awal, jadi ruang ini baru terpakai
    // saat admin membukanya sendiri atau ada penghalang, dan saat itu daftar butirnya yang ingin dibaca.
    final tinggiHeaderPenuh = (ukuran.height - keyboard) * (lebar && !pendek ? 0.55 : 0.4);
    // Baris status selalu cukup untuk tombol Simpan utuh.
    final tinggiHeaderMaks = mengetik ? math.max(56.0, (ukuran.height - keyboard) * 0.2) : tinggiHeaderPenuh;
    final isi = NotificationListener<ScrollUpdateNotification>(
      key: _kunciIsi,
      onNotification: (n) => !lebar && _pantauGulir(n, tinggiHeaderPenuh),
      child: _isi(p, aktif),
    );
    final atas = _bagianAtas(
      p,
      aktif: aktif,
      diubahLain: diubahLain,
      mengetik: mengetik,
      ringkas: ringkas,
      tanpaKesiapan: tanpaKesiapan,
      tinggiMaks: tinggiHeaderMaks,
    );
    // Langkah aktif digulir ke tengah daftarnya saat editor dibuka dan setiap kali langkah berganti. Pindah program dan ukuran layar
    // yang berubah (putar layar, jendela diubah ukurannya) juga menggesernya keluar dari layar.
    final chip = lebar ? 'rel-$aktif' : aktif;
    final tengah = '${p.id}/$chip/${lebar ? ukuran.height : ukuran.width}';
    if (_chipTengah != tengah) {
      _tengahkanChip(chip, animasi: _chipTengah != null);
      _chipTengah = tengah;
    }
    return PopScope(
      canPop: !_berubah,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _kembali();
      },
      child: Scaffold(
        appBar: hanyaIsian
            ? null
            : AppBar(
                leading: BackButton(onPressed: _kembali),
                title: JudulBilah(p.judul.isEmpty ? '(tanpa judul)' : p.judul),
                actions: [
                  if (pendek && !lebar) ?_tombolKesiapan(p, aktif),
                  IconButton(
                    tooltip: 'Lihat sebagai siswa',
                    onPressed: () {
                      final router = GoRouter.maybeOf(context);
                      if (router != null) router.push(Rute.program(p.id));
                    },
                    icon: const Icon(Icons.visibility_outlined),
                  ),
                  const MenuAkun(),
                ],
              ),
        body: KolomHalaman(
          lebar: _lebarKolom,
          child: lebar
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _rail(p, aktif),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: Column(
                        children: [
                          atas,
                          const Divider(height: 1),
                          Expanded(child: isi),
                          _bilahBawah(aktif: aktif, ringkas: ringkas),
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  children: [
                    atas,
                    // Disembunyikan, bukan dibuang: posisi gulir deretannya bertahan.
                    Offstage(
                      offstage: hanyaIsian,
                      child: ColoredBox(color: Colors.white, child: _deretChip(p, aktif)),
                    ),
                    const Divider(height: 1),
                    Expanded(child: isi),
                    _bilahBawah(aktif: aktif, ringkas: ringkas),
                  ],
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final program = ref.watch(programBimbelProvider(widget.programId));
    return program.when(
      loading: () => Scaffold(
        appBar: AppBar(leading: BackButton(onPressed: () => _ke('/admin/program'))),
        body: const Memuat(pesan: 'Memuat program'),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(leading: BackButton(onPressed: () => _ke('/admin/program'))),
        body: PesanGalat(GalatBimbel.dari(e).pesan, ulangi: () => ref.invalidate(programBimbelProvider(widget.programId))),
      ),
      data: (p) {
        if (p == null) {
          // Isiannya hilang bersama programnya; tanpa ini keluar dari halaman masih menanyakan perubahannya.
          if (_berubah) _berubah = false;
          return Scaffold(
            appBar: AppBar(leading: BackButton(onPressed: () => _ke('/admin/program'))),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(Jarak.s5),
              child: Kosong(
                ikon: Icons.search_off,
                judul: 'Program tidak ditemukan',
                pesan: 'Program ini sudah dihapus, atau tautannya salah.',
                aksi: FilledButton(onPressed: () => _ke('/admin/program'), child: const Text('Ke daftar program')),
              ),
            ),
          );
        }
        return _kerangka(p);
      },
    );
  }
}
