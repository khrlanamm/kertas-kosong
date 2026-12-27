import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/model.dart';
import '../../data/providers.dart';
import '../../layanan/batas_tulis.dart' show babakTulis, titipTulisan, tulisanTertunda, tungguTertunda;
import '../../layanan/bimbel/galat_bimbel.dart';
import '../../layanan/repo.dart' show KeadaanPengerjaan;
import '../../rute_bimbel/rute_path.dart';
import '../../tema.dart';
import '../../util/angka_isian.dart';
import '../../util/bimbel/jam_server.dart';
import '../../util/bimbel/layar_nyala.dart';
import '../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../util/pengawas.dart';
import '../../util/sebut.dart';
import '../../util/tahan_tutup.dart';
import '../../util/teks_soal.dart';
import '../../util/waktu.dart';
import '../../widget/gambar_jaringan.dart';
import '../../widget/jawaban.dart';
import '../../widget/kartu_bacaan.dart';
import '../../widget/konten.dart';
import '../../widget/spanduk.dart';
import '../../widget/umum.dart';
import '../bimbel/peserta/provider_peserta.dart' show jedaUlangAbsenProvider;
import 'galat_tryout.dart';
import 'izin_mulai.dart';

enum _StatusSimpan { tersimpan, menyimpan, terputus, gagal }

/// Yang membuat subtes dikumpulkan: tombolnya, hitung mundur yang habis, atau catatan pengawasan yang mencapai batas.
enum _Pemicu { tombol, waktu, pelanggaran }

/// Indeks soal yang dibuka saat subtes dilanjutkan: sesudah soal terakhir yang terjawab. Bukan soal pertama yang masih kosong, supaya
/// peserta yang sengaja melewati satu soal tidak selalu dilempar kembali ke sana.
int nomorLanjut(List<SoalPeserta> soal, bool Function(SoalPeserta) terisi) => math.max(0, math.min(soal.lastIndexWhere(terisi) + 1, soal.length - 1));

/// Halaman pengerjaan satu subtes, mirip tampilan CBT UTBK.
///
/// Alamatnya hanya melanjutkan subtes yang sudah berjalan; memulai hanya lewat tombol Mulai di halaman tryout ([IzinMulai]).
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

  /// Judul soal yang sedang dibuka: tujuan fokus saat soalnya berganti.
  final _fokusJudul = FocusNode(debugLabel: 'judul soal');
  DataPengerjaan? _data;
  GalatBimbel? _galat;
  int _indeks = 0;
  final Map<String, Object?> _jawaban = {};
  final Map<String, bool> _ragu = {};

  /// Dibuka lewat tombol Mulai, jadi boleh memulai subtes. Dibaca sekali: Coba lagi tetap memakainya.
  late final bool _izin;

  /// Lama menunggu jawaban server pada tiap percobaan memulai. Membesar: jawaban yang hilang di jalan cepat diulang, dan koneksi yang
  /// sangat lambat tetap sempat mengunduh soalnya.
  static const List<Duration> _batasMulai = [Duration(seconds: 15), Duration(seconds: 30), Duration(seconds: 60)];

  /// Percobaan ulang keberapa yang sedang berjalan; 0 pada percobaan pertama.
  int _mulaiUlangKe = 0;

  /// Yang ditunggu masih unduhan [_siapkanPembaca], belum jawaban server.
  bool _mengunduhPembaca = false;

  Duration _sisa = Duration.zero;
  Timer? _detik;

  /// Batas waktu terbaru. Bisa berubah saat admin menambah waktu.
  DateTime? _batas;
  StreamSubscription<KeadaanPengerjaan?>? _pantauBatas;

  /// Jam perangkat yang meloncat merusak selisihnya dengan jam server, jadi selisihnya diukur ulang.
  late final PendeteksiLoncatan _loncatan;
  late final AppLifecycleListener _siklus;

  /// Selisih jam sedang diukur ulang: hitung mundurnya belum bisa dipercaya.
  bool _mengukurJam = false;

  /// Lama mengukur ulang sebelum hitung mundur berjalan lagi dengan jam yang ada.
  static const Duration _batasUkurJam = Duration(seconds: 5);

  /// Kapan (menurut jam yang hanya maju) jam terakhir diukur ulang karena jawaban ditolak.
  Duration? _ukurKarenaDitolak;

  /// Lama satu penyimpanan sebelum koneksi dianggap terputus. Tulisan Firestore tidak pernah gagal saat luring: Future-nya
  /// menunggu sampai tersambung lagi, jadi tanpa batas ini peserta hanya melihat cincin "menyimpan" yang tidak selesai.
  static const Duration _batasSimpan = Duration(seconds: 8);

  /// Lama menunggu jawaban dari kunjungan sebelumnya sampai ke server sebelum subtesnya dilanjutkan. Waktunya terus berjalan, jadi pendek.
  static const Duration _batasTitipan = Duration(seconds: 5);

  final Map<String, Timer> _tunda = {};

  /// Soal yang jawaban terbarunya belum dipastikan tersimpan.
  final Set<String> _antrean = {};

  /// Soal yang penyimpanan terakhirnya ditolak server. Selalu bagian dari [_antrean].
  final Set<String> _gagal = {};

  /// Nomor suntingan per soal: penyimpanan lama yang baru selesai tidak boleh menghapus antrean suntingan yang lebih baru.
  final Map<String, int> _versi = {};

  /// Kiriman jawaban yang belum dijawab server, per soal. Saat luring tulisan Firestore tidak gagal tetapi mengantre, jadi suntingan
  /// yang sama tidak dikirim lagi selama kirimannya masih di jalan: semuanya baru dijawab satu per satu sesudah tersambung.
  final Map<String, ({int? versi, int babak, Future<void> tulisan, Future<void> selesai})> _dikirim = {};
  final Set<Timer> _penjaga = {};
  bool _terputus = false;
  bool _mengumpulkan = false;

  /// Yang memulai pengumpulan yang sedang berjalan; null bila tidak sedang mengumpulkan.
  _Pemicu? _pemicu;

  /// Nomor pengumpulan yang berlaku. Berganti saat peserta dikembalikan ke soal, supaya percobaan yang masih menunggu jaringan tidak
  /// meneruskan pengumpulannya.
  int _giliran = 0;

  /// Pengumpulan otomatis gagal terkirim dan sedang dicoba lagi berkala.
  bool _kumpulTertunda = false;
  Timer? _ulangKumpul;

  /// Permintaan mengumpulkan pernah dikirim dari halaman ini. Jawabannya bisa hilang di jalan walau subtesnya sudah ditutup.
  bool _sudahDikirim = false;

  /// Menurut dokumennya di server, subtes ini sudah ditutup (dari mana pun asalnya), atau dihapus panitia untuk diulang dari awal.
  bool _sudahTertutup = false;
  bool _diulang = false;

  /// Halaman ini sedang ditinggalkan menuju halaman tryout.
  bool _pulang = false;

  /// Disimpan sejak awal: `ref` tidak boleh dipakai lagi di [dispose].
  late final PenandaSuntingan _penandaPengerjaan;

  /// Layar yang mati sendiri menyembunyikan halaman ini, dan pengawasan mencatatnya. Browser bisa menolak permintaannya, jadi diminta
  /// lagi di setiap soal.
  late final LayarNyala _layar;

  _StatusSimpan get _simpan {
    if (_antrean.isEmpty) return _StatusSimpan.tersimpan;
    if (_gagal.isNotEmpty) return _StatusSimpan.gagal;
    return _terputus ? _StatusSimpan.terputus : _StatusSimpan.menyimpan;
  }

  static const String _pesanBatasPelanggaran = 'Subtes dikumpulkan otomatis karena catatan pelanggaran mencapai batas.';
  static const String _pesanDiulang = 'Panitia mengatur ulang subtes ini. Mulai lagi dari halaman tryout.';
  static const String _pesanDitambah = 'Panitia menambah waktu subtes ini.';
  static const String _pesanPembacaGagal =
      'Soalnya belum bisa dimuat. Waktu subtes ini mungkin sudah berjalan, jadi tekan Coba lagi begitu koneksimu kembali. '
      'Kalau tetap gagal, muat ulang halaman ini.';
  static const String _unduhanLambat = 'Bagian yang menampilkan soal masih diunduh, jadi jangan muat ulang halaman ini.';
  static const String _pesanMasihAda = 'Waktu subtes ini masih ada. Lanjutkan mengerjakan.';

  // Pengawasan
  Pengawas? _pengawas;
  int _pelanggaran = 0;

  /// Catatan pelanggaran yang belum dijawab server.
  final Set<Future<void>> _catatanDikirim = {};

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
    _layar = ref.read(layarNyalaProvider);
    _izin = ref.read(izinMulaiProvider).pakai(Rute.ujianKerjakan(widget.ujianId, widget.subtesId));
    _loncatan = PendeteksiLoncatan(ref.read(jamPerangkatProvider), ref.read(jamMonotonProvider));
    // Selama ponsel tidur atau tab tersembunyi, detaknya ditahan browser.
    _siklus = AppLifecycleListener(onResume: _perbaruiSisa);
    unawaited(_layar.nyalakan());
    _muat();
  }

  @override
  void dispose() {
    _detik?.cancel();
    _ulangKumpul?.cancel();
    _pantauBatas?.cancel();
    _siklus.dispose();
    for (final t in [..._tunda.values, ..._penjaga]) {
      t.cancel();
    }
    // Yang masih di jalan dititipkan sebelum tabnya dilepas, supaya pertanyaan browser tidak sempat hilang. Sesudah subtesnya berakhir
    // server menolaknya, jadi tidak ada lagi yang ditunggu.
    if (!_pulang) {
      for (final d in _dikirim.values) {
        titipTulisan(d.tulisan, babak: d.babak);
      }
    }
    tahanTutup(this, false);
    unawaited(_layar.matikan());
    _penandaPengerjaan.lepas(this);
    _hentikanPengawasan();
    _fokusJudul.dispose();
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
    final tercatat = _pelanggaran;
    setState(() => _pelanggaran++);
    final catatan = ref
        .read(repoProvider)
        .catatPelanggaran(widget.ujianId, _uid, widget.subtesId, jenis, waktu: _sekarang, tercatat: tercatat)
        .catchError((_) {});
    _catatanDikirim.add(catatan);
    unawaited(catatan.whenComplete(() => _catatanDikirim.remove(catatan)));
    final batas = data.batasPelanggaran;
    final label = labelPelanggaran[jenis] ?? jenis;
    if (batas > 0 && _hitungan >= batas) {
      _kumpulkan(_Pemicu.pelanggaran);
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
    if (!mounted) return;
    unawaited(_layar.nyalakan());
    setState(() => _tertutup = false);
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

  /// Jam server (A-37): jam perangkat peserta tidak dipercaya untuk hitung mundur dan waktu catatan pengawasan.
  DateTime get _sekarang => ref.read(jamServerProvider).sekarang();

  Future<void> _muat() async {
    setState(() {
      _galat = null;
      _mulaiUlangKe = 0;
      _mengunduhPembaca = true;
    });
    try {
      await _siapkanPembaca();
      if (!mounted) return;
      setState(() {
        _mulaiUlangKe = 0;
        _mengunduhPembaca = false;
      });
      // Subtes yang tadi ditinggalkan saat koneksinya putus: jawaban terakhirnya mungkin masih di antrean browser, sedangkan yang tampil
      // di sini jawaban yang sudah sampai di server.
      if (!_izin) await tungguTertunda(_batasTitipan);
      if (!mounted) return;
      final masihDiJalan = tulisanTertunda.value > 0;
      final data = await _mulaiDenganUlang();
      if (!mounted) return;
      if (data.status == 'waktuHabis') {
        _selesai(
          pesan: data.sebab == 'pelanggaran' ? _pesanBatasPelanggaran : 'Waktu subtes ini sudah habis. Jawaban yang tersimpan sudah dikumpulkan.',
        );
        return;
      }
      _mulaiPengawasan(data);
      setState(() {
        _data = data;
        _jawaban
          ..clear()
          ..addAll(data.jawaban);
        _ragu
          ..clear()
          ..addAll(data.ragu);
        _indeks = nomorLanjut(data.soal, _terisi);
      });
      if (data.soal.isNotEmpty) _penandaPengerjaan.atur(this, true);
      _batas = data.batas;
      _pantauBatas = ref.read(repoProvider).pantauBatas(widget.ujianId, _uid, widget.subtesId).listen(_ubahKeadaan, onError: (_) {});
      _perbaruiSisa();
      _detik = Timer.periodic(const Duration(seconds: 1), (_) => _perbaruiSisa());
      unawaited(_siapkanGambar(data));
      if (masihDiJalan) unawaited(_susulkanTitipan());
    } catch (e) {
      if (!mounted) return;
      final galat = GalatBimbel.dari(e);
      // Alamat yang dibuka sendiri dan tidak bisa dilanjutkan: halaman tryout menjelaskan keadaannya, dan di sana tombol Mulainya.
      if (!_izin && GalatTryout.kodeDitolak.contains(galat.kode)) return _keHalamanTryout();
      setState(
        () => _galat = galat.jawabanHilang
            ? GalatBimbel(
                kode: galat.kode,
                pesan: 'Server belum menjawab. Waktu subtes ini mungkin sudah berjalan, jadi tekan Coba lagi begitu koneksimu kembali.',
              )
            : galat,
      );
    }
  }

  /// Jawaban dari kunjungan sebelumnya baru sampai sesudah subtesnya tampil: server sudah memuatnya, layar ini belum. Baca ulang, kecuali
  /// soal yang jawabannya sudah diubah lagi di sini.
  Future<void> _susulkanTitipan() async {
    await tungguTertunda();
    if (!mounted || _pulang || _mengumpulkan) return;
    try {
      final data = await ref.read(fungsiProvider).mulaiSubtes(widget.ujianId, widget.subtesId, lanjutSaja: true, batas: _batasMulai.last);
      if (!mounted) return;
      setState(() {
        for (final s in data.soal) {
          if (_versi.containsKey(s.id)) continue;
          if (data.jawaban[s.id] case final nilai?) {
            _jawaban[s.id] = nilai;
          } else {
            _jawaban.remove(s.id);
          }
        }
      });
    } catch (_) {
      // Jawabannya sendiri sudah sampai di server; hanya tampilannya yang tertinggal.
    }
  }

  /// Unduh pembaca rumusnya bila belum ada; tanpa itu soalnya tidak tampil. Dikerjakan sebelum [_mulaiDenganUlang], jadi waktu subtes baru
  /// tidak berjalan sementara menunggu. Waktu subtes yang dilanjutkan sudah berjalan: unduhannya diulang sendiri, dan bila tetap gagal
  /// pesannya menyebut waktu itu.
  Future<void> _siapkanPembaca() async {
    final jeda = ref.read(jedaUlangAbsenProvider);
    for (var ke = 1; ; ke++) {
      try {
        return await Konten.siapkan();
      } catch (_) {
        if (_izin || !mounted) rethrow;
        if (ke == _batasMulai.length) throw const GalatBimbel(kode: 'unknown', pesan: _pesanPembacaGagal);
        setState(() => _mulaiUlangKe = ke);
        await Future<void>.delayed(jeda(ke));
        if (!mounted) rethrow;
      }
    }
  }

  /// Mulai atau lanjutkan di server, dan ulangi sendiri bila jawabannya tidak pernah tiba: server mencatat waktu mulai begitu
  /// permintaan pertama sampai, jadi menunggu lama memotong waktu peserta. Aman diulang ([LayananFungsi.mulaiSubtes]).
  Future<DataPengerjaan> _mulaiDenganUlang() async {
    final jeda = ref.read(jedaUlangAbsenProvider);
    final jam = ref.read(jamServerProvider.notifier);
    final monoton = ref.read(jamMonotonProvider);
    for (var ke = 0; ; ke++) {
      final dikirim = monoton();
      try {
        final data = await jam.ukurDari(
          () => ref.read(fungsiProvider).mulaiSubtes(widget.ujianId, widget.subtesId, lanjutSaja: !_izin, batas: _batasMulai[ke]),
          (d) => d.sekarang.millisecondsSinceEpoch,
        );
        // Jawabannya memuat semua soal. Bila lama di jalan, jam server di dalamnya sudah basi saat tiba, jadi jam diukur lagi dengan
        // panggilan yang kecil.
        if (monoton() - dikirim > const Duration(seconds: 2)) unawaited(jam.selaraskanUlang());
        return data;
      } catch (e) {
        final galat = GalatBimbel.dari(e);
        final bisaDiulang = galat.jawabanHilang || galat.kode == 'aborted';
        if (!bisaDiulang || ke + 1 >= _batasMulai.length || !mounted) rethrow;
        setState(() => _mulaiUlangKe = ke + 1);
        await Future<void>.delayed(jeda(ke + 1));
        if (!mounted) rethrow;
      }
    }
  }

  /// Banyaknya gambar yang dimuat lebih dulu per subtes.
  static const int _maksGambarDimuat = 40;

  /// Muat gambar semua soal lebih dulu, satu per satu menurut nomor soal: soal bergambar tetap utuh bila koneksinya kemudian putus.
  Future<void> _siapkanGambar(DataPengerjaan data) async {
    final alamat = <String>{
      for (final s in data.soal)
        for (final teks in [data.stimulus[s.stimulusId]?.teks ?? '', s.teks, for (final o in [...s.opsi, ...s.pernyataan]) o.teks]) ...alamatGambar(teks),
    };
    for (final url in alamat.take(_maksGambarDimuat)) {
      if (!mounted || _pulang) return;
      await GambarJaringan.siapkan(context, url);
    }
  }

  void _ubahKeadaan(KeadaanPengerjaan? keadaan) {
    if (!mounted) return;
    _diulang = keadaan == null;
    // Bisa kembali false: panitia membuka ulang subtes yang sudah dikumpulkan.
    _sudahTertutup = keadaan?.selesai ?? false;
    if (keadaan == null || keadaan.selesai) {
      // Permintaan mengumpulkan yang masih berjalan membawa jawabannya sendiri.
      if (!_mengumpulkan || _kumpulTertunda) _pulangBilaBerakhir();
      return;
    }
    final lama = _batas;
    _batas = keadaan.batas;
    if (lama == null || !keadaan.batas.isAfter(lama)) return;
    // Waktu ditambah selagi pengumpulan otomatis berjalan atau menunggu koneksi: kembali mengerjakan, jangan kumpulkan.
    if (_mengumpulkan && _adaWaktu && (_pemicu == _Pemicu.waktu || _kumpulTertunda)) return _kembaliKeSoal(_pesanDitambah);
    if (!_mengumpulkan) tampilkanPesan(context, _pesanDitambah);
  }

  bool get _adaWaktu => _batas?.isAfter(_sekarang) ?? false;

  void _perbaruiSisa() {
    final batas = _batas;
    // Selama jam diukur ulang, angka yang tampil dibiarkan dan subtes tidak dikumpulkan atas dasar jam yang mungkin salah.
    if (batas == null || !mounted || _pulang || _mengukurJam) return;
    if (_loncatan.terjadi()) {
      unawaited(_ukurUlangJam());
      return;
    }
    final sisa = batas.difference(_sekarang);
    setState(() => _sisa = sisa);
    if (sisa <= Duration.zero && !_mengumpulkan) _kumpulkan(_Pemicu.waktu);
  }

  /// Ukur ulang selisih jam, lalu perbarui hitung mundurnya. Bila server tidak menjawab dalam [_batasUkurJam], hitung mundur berjalan
  /// lagi dengan jam yang ada: server tidak menutup subtes yang batasnya belum lewat ([HasilKumpul]).
  Future<void> _ukurUlangJam() async {
    if (_mengukurJam) return;
    _mengukurJam = true;
    await ref.read(jamServerProvider.notifier).selaraskanUlang().timeout(_batasUkurJam, onTimeout: () {});
    _mengukurJam = false;
    _perbaruiSisa();
  }

  /// Jawaban ditolak padahal di layar masih ada sisa waktu: mungkin jamnya yang salah. Bila batasnya ternyata sudah lewat, alur waktu
  /// habis berjalan sendiri sesudah jam diukur ulang.
  void _periksaJamSesudahDitolak() {
    final kini = ref.read(jamMonotonProvider)();
    if (_ukurKarenaDitolak case final lalu? when kini - lalu < const Duration(seconds: 10)) return;
    _ukurKarenaDitolak = kini;
    unawaited(_ukurUlangJam());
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
    _aturTahanTab();
    _tunda[soalId] = Timer(jeda, () => _simpanSatu(soalId));
  }

  /// Jawaban yang belum tersimpan hilang bersama tabnya, jadi selama masih ada, browser bertanya sebelum tab ditutup atau dimuat ulang.
  /// Sesudah halaman ini ditinggalkan, kiriman yang masih di jalan dijaga `PenjagaTulis` ([titipTulisan]).
  void _aturTahanTab() => tahanTutup(this, mounted && !_pulang && _antrean.isNotEmpty);

  /// Kirim jawaban terbaru soal [soalId], atau tunggu kirimannya yang masih di jalan.
  Future<void> _simpanSatu(String soalId) {
    _tunda.remove(soalId)?.cancel();
    final versi = _versi[soalId];
    if (_dikirim[soalId] case final d? when d.versi == versi) return d.selesai;
    final repo = ref.read(repoProvider);
    final tulisan = Future.sync(() => repo.simpanJawaban(widget.ujianId, _uid, widget.subtesId, soalId, _jawaban[soalId]));
    final selesai = _tungguJawaban(soalId, versi, tulisan);
    _dikirim[soalId] = (versi: versi, babak: babakTulis, tulisan: tulisan, selesai: selesai);
    return selesai;
  }

  Future<void> _tungguJawaban(String soalId, int? versi, Future<void> tulisan) async {
    final penjaga = Timer(_batasSimpan, () {
      if (mounted) setState(() => _terputus = true);
    });
    _penjaga.add(penjaga);
    GalatBimbel? ditolak;
    try {
      await tulisan;
    } catch (e) {
      ditolak = GalatBimbel.dari(e);
    }
    penjaga.cancel();
    _penjaga.remove(penjaga);
    if (_dikirim[soalId]?.versi == versi) _dikirim.remove(soalId);
    // Ada jawaban dari server, entah diterima atau ditolak: koneksinya hidup.
    _terputus = false;
    // Sudah disunting lagi selagi disimpan: suntingan baru itu punya penyimpanannya sendiri.
    if (_versi[soalId] == versi) {
      if (ditolak != null) {
        _gagal.add(soalId);
      } else {
        _antrean.remove(soalId);
        _gagal.remove(soalId);
      }
    }
    _aturTahanTab();
    if (!mounted) return;
    setState(() {});
    if (ditolak?.kode == 'permission-denied') _periksaJamSesudahDitolak();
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

  /// Tanya dulu sebelum mengumpulkan lewat tombol, dengan ringkasan yang masih kosong, ragu-ragu, dan tidak terbaca.
  Future<bool> _yakinKumpulkan(DataPengerjaan data) {
    final kosong = data.soal.where((s) => !_terisi(s)).length;
    final ragu = data.soal.where((s) => _ragu[s.id] ?? false).length;
    final takTerbaca = [
      for (final (i, s) in data.soal.indexed)
        if (_jawaban[s.id] case final String isi when s.isianAngka && bukanAngka(isi)) '${i + 1}',
    ];
    return konfirmasi(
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
  }

  static String _kalimatSelesai(_Pemicu pemicu) => switch (pemicu) {
    _Pemicu.tombol => 'Subtes dikumpulkan.',
    _Pemicu.waktu => 'Waktu habis. Jawabanmu sudah dikumpulkan otomatis.',
    _Pemicu.pelanggaran => _pesanBatasPelanggaran,
  };

  /// Kalimat untuk jawaban yang tidak ikut dinilai pada pengumpulan otomatis, menurut sebabnya. Kosong bila semuanya tersimpan.
  String get _kalimatTertinggal {
    final ditolak = _gagal.length;
    final belumTerkirim = _antrean.length - ditolak;
    return [
      if (ditolak > 0) ' $ditolak jawaban terakhir tidak diterima ${_adaWaktu ? 'server' : 'karena waktunya sudah habis'}.',
      if (belumTerkirim > 0) ' $belumTerkirim jawaban terakhir tidak sempat terkirim karena koneksi terputus.',
    ].join();
  }

  Future<void> _kumpulkan(_Pemicu pemicu) async {
    final data = _data;
    if (data == null || _mengumpulkan || _pulang) return;
    final otomatis = pemicu != _Pemicu.tombol;
    if (!otomatis) {
      final ya = await _yakinKumpulkan(data);
      // Waktu bisa habis selagi dialog terbuka: pengumpulan otomatis sudah mengambil alih.
      if (!ya || !mounted || _mengumpulkan || _pulang) return;
    }
    final giliran = ++_giliran;
    final batasAwal = _batas;
    setState(() {
      _mengumpulkan = true;
      _pemicu = pemicu;
    });
    final dicatat = pemicu == _Pemicu.pelanggaran
        ? Future.wait(_catatanDikirim.toList()).timeout(_batasSimpan, onTimeout: () => const [])
        : null;
    final lengkap = await _simpanSemua();
    await dicatat;
    if (!mounted || giliran != _giliran) return;
    if (pemicu == _Pemicu.waktu && _adaWaktu) return _kembaliKeSoal(_batas == batasAwal ? _pesanMasihAda : _pesanDitambah);
    // [tulisanTertunda]: jawaban yang dititipkan halaman ini sebelum ditinggalkan. Server menolaknya sesudah subtesnya ditutup.
    final titipan = tulisanTertunda.value > 0;
    if ((!lengkap || titipan) && !otomatis) {
      if (_pulangBilaBerakhir()) return;
      // Dikumpulkan sekarang berarti jawaban yang belum terkirim hilang untuk selamanya. Selama masih ada waktu, tahan dulu.
      _batalKumpulkan();
      tampilkanPesan(
        context,
        _gagal.isEmpty
            ? 'Subtes belum dikumpulkan: ${_antrean.isEmpty ? 'perubahan terakhirmu' : '${_antrean.length} jawaban'} belum terkirim. Periksa koneksi, '
                  'lalu coba lagi.'
            : 'Subtes belum dikumpulkan: ${_gagal.length} jawaban ditolak server. Tekan ikon awan merah di bagian atas layar untuk mencoba '
                  'lagi, atau muat ulang halaman ini.',
        galat: true,
      );
      return;
    }
    // Batas pelanggaran tercapai selagi waktunya masih ada: server menolak jawaban dan catatan yang tiba sesudah subtesnya ditutup, jadi
    // yang masih di jalan ditunggu dulu.
    if (pemicu == _Pemicu.pelanggaran && _adaWaktu && (_dikirim.isNotEmpty || _catatanDikirim.isNotEmpty)) {
      if (!_pulangBilaBerakhir()) _kumpulkanNanti(pemicu);
      return;
    }
    // Dibaca sebelum menunggu server: `ref` tidak boleh dipakai lagi bila halaman sudah dilepas.
    final diproses = switch (ref.read(ujianProvider(widget.ujianId)).value?.pengaturan) {
      PengaturanUjian(metodeSkor: MetodeSkor.irt) => ' Skor diproses setelah tryout ditutup.',
      PengaturanUjian(hasilSegera: false) => ' Hasil diproses setelah tryout ditutup.',
      _ => '',
    };
    final fungsi = ref.read(fungsiProvider);
    _sudahDikirim = true;
    try {
      final hasil = await ref
          .read(jamServerProvider.notifier)
          .ukurDari(
            () => fungsi.kumpulkanSubtes(widget.ujianId, widget.subtesId, otomatis: pemicu == _Pemicu.waktu),
            (h) => h.belumHabis?.sekarang.millisecondsSinceEpoch ?? 0,
          );
      if (hasil.belumHabis case final b?) {
        if (!mounted || giliran != _giliran) return;
        _sudahDikirim = false;
        _batas = b.batas;
        return _kembaliKeSoal(_pesanMasihAda);
      }
      final teksHasil = [
        if (hasil.benar != null) ' Hasil: ${HasilSubtes(benar: hasil.benar!, jumlah: hasil.jumlah ?? 0, kosong: hasil.kosong).rincian}.',
        diproses,
      ].join();
      if (mounted) _selesai(pesan: '${_kalimatSelesai(pemicu)}${otomatis ? _kalimatTertinggal : ''}$teksHasil');
    } catch (e) {
      if (!mounted || giliran != _giliran || _pulangBilaBerakhir()) return;
      if (pemicu == _Pemicu.waktu && _adaWaktu) return _kembaliKeSoal(_batas == batasAwal ? _pesanMasihAda : _pesanDitambah);
      final galat = GalatBimbel.dari(e);
      if (galat.kode == 'not-found') return _selesai(pesan: _pesanDiulang);
      if (!otomatis) {
        _batalKumpulkan();
        tampilkanPesan(context, galat.pesan, galat: true);
        return;
      }
      // Mengulang penolakan ini tidak mengubah jawabannya. Kode lain, juga `unauthenticated`, bisa hanya karena jaringan buruk.
      if (GalatTryout.kodeDitolak.contains(galat.kode) || galat.kode == 'invalid-argument') return _selesai(pesan: galat.pesan);
      _kumpulkanNanti(pemicu);
    }
  }

  /// Coba kumpulkan lagi sebentar lagi, terus sampai berhasil. Soal tetap tertutup selama menunggu.
  void _kumpulkanNanti(_Pemicu pemicu) {
    setState(() => _kumpulTertunda = true);
    _ulangKumpul = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      if (pemicu == _Pemicu.waktu && _adaWaktu) return _kembaliKeSoal(_pesanMasihAda);
      _mengumpulkan = false;
      _kumpulkan(pemicu);
    });
  }

  void _batalKumpulkan() => setState(() {
    _mengumpulkan = false;
    _kumpulTertunda = false;
    _pemicu = null;
  });

  /// Batalkan pengumpulan otomatis karena waktunya ternyata masih ada.
  void _kembaliKeSoal(String pesan) {
    _ulangKumpul?.cancel();
    _giliran++;
    if (_pulangBilaBerakhir()) return;
    _batalKumpulkan();
    tampilkanPesan(context, pesan);
    _perbaruiSisa();
  }

  /// Pulang bila menurut dokumennya subtes ini sudah berakhir; true bila begitu. Subtes yang ditutup bisa oleh permintaan dari halaman
  /// ini yang jawabannya hilang di jalan, atau dari tab atau perangkat lain.
  bool _pulangBilaBerakhir() {
    if (_diulang) {
      _selesai(pesan: _pesanDiulang);
    } else if (_sudahTertutup) {
      final pemicu = _pemicu ?? _Pemicu.tombol;
      _selesai(
        pesan: _sudahDikirim && pemicu != _Pemicu.tombol
            ? '${_kalimatSelesai(pemicu)}$_kalimatTertinggal'
            : [
                _sudahDikirim ? _kalimatSelesai(_Pemicu.tombol) : 'Subtes ini sudah dikumpulkan dari tab atau perangkat lain.',
                if (_antrean.isNotEmpty) '${_antrean.length} jawaban terakhir di halaman ini tidak ikut dikumpulkan.',
              ].join(' '),
      );
    }
    return _diulang || _sudahTertutup;
  }

  void _selesai({required String pesan}) {
    if (_pulang) return;
    _pulang = true;
    _detik?.cancel();
    _ulangKumpul?.cancel();
    _pantauBatas?.cancel();
    _penandaPengerjaan.lepas(this);
    _aturTahanTab();
    _hentikanPengawasan();
    unawaited(_layar.matikan());
    tampilkanPesan(context, pesan);
    _keHalamanTryout();
  }

  /// Pulang ke halaman tryout dengan mengganti entri riwayat halaman ini: tombol Kembali browser tidak boleh membuka lagi subtes yang
  /// sudah dikumpulkan atau diulang panitia. Penanda `extra` diteruskan (lihat tombol Mulai di halaman tryout).
  void _keHalamanTryout() {
    final adaDiBelakang = GoRouterState.of(context).extra == true;
    Router.neglect(context, () => context.go(Rute.ujianDetail(widget.ujianId), extra: adaDiBelakang ? true : null));
  }

  /// Buka soal [indeks]. Fokus pindah ke judulnya: Tab berikutnya langsung sampai di jawaban soal itu, dan pembaca layar
  /// membacakan soal yang baru.
  void _bukaSoal(int indeks) {
    unawaited(_layar.nyalakan());
    setState(() => _indeks = indeks);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fokusJudul.requestFocus();
    });
  }

  String _tandaAir() {
    final p = ref.read(penggunaProvider).value;
    return '${p?.nama ?? ''} · ${p?.email ?? ''} · ${formatTanggalSingkat(DateTime.now())}';
  }

  @override
  Widget build(BuildContext context) {
    // Dipantau supaya sudah termuat saat subtes dikumpulkan, juga bila halaman ini dibuka langsung dari alamatnya.
    ref.watch(ujianProvider(widget.ujianId).select((u) => (u.value?.pengaturan.metodeSkor, u.value?.pengaturan.hasilSegera)));
    final data = _data;
    // Galat dan subtes tanpa soal: bilah atas dengan tombol kembali ke detail tryout, bukan layar buntu.
    Widget buntu(Widget isi) => Scaffold(
      appBar: AppBar(leading: BackButton(onPressed: _keHalamanTryout)),
      body: isi,
    );
    Widget menunggu(String pesan, {bool lambat = false, String kalimatLambat = KeteranganLambat.kalimat}) => Semantics(
      container: true,
      liveRegion: true,
      child: Padding(padding: const EdgeInsets.all(Jarak.s5), child: Memuat(pesan: pesan, lambat: lambat, kalimatLambat: kalimatLambat)),
    );
    if (_galat case final galat?) return buntu(GalatTryout(galat, ujianId: widget.ujianId, ulangi: _muat, keTryout: _keHalamanTryout));
    if (data == null) {
      return Scaffold(
        body: _mulaiUlangKe == 0
            ? menunggu(
                'Menyiapkan soal...',
                lambat: true,
                kalimatLambat: !_mengunduhPembaca
                    ? KeteranganLambat.kalimat
                    : _izin
                    ? '$_unduhanLambat Waktu subtes belum berjalan.'
                    : '$_unduhanLambat Waktu subtes ini mungkin sudah berjalan.',
              )
            : menunggu(
                'Koneksi terganggu. Mencoba lagi ($_mulaiUlangKe dari ${_batasMulai.length - 1}). Waktu subtes mungkin sudah berjalan, '
                'jadi jangan tutup halaman ini.',
              ),
      );
    }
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
        _bukaSoal(i);
        if (!lebar) _kunciRangka.currentState?.closeEndDrawer();
      },
      // Dari daftar soal juga bisa langsung mengumpulkan, dengan konfirmasi yang sama seperti tombol di bilah bawah.
      onKumpulkan: () {
        if (!lebar) _kunciRangka.currentState?.closeEndDrawer();
        unawaited(_kumpulkan(_Pemicu.tombol));
      },
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) tampilkanPesan(context, 'Gunakan tombol Kumpulkan untuk menyelesaikan subtes.');
      },
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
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
              ? menunggu(
                  _kumpulTertunda
                      ? 'Belum tersambung ke server. Pengumpulan dicoba lagi otomatis. Jangan tutup halaman ini.'
                      : 'Mengumpulkan jawaban...',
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
                        child: _DaerahTab(
                          1,
                          child: Column(
                            children: [
                              if (_simpan == _StatusSimpan.terputus)
                                // Dibatasi dan bisa digulir: dengan teks besar di ponsel kecil soalnya tidak boleh terdorong habis.
                                ConstrainedBox(
                                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.4),
                                  child: SingleChildScrollView(
                                    primary: false,
                                    padding: const EdgeInsets.fromLTRB(Jarak.s3, Jarak.s3, Jarak.s3, 0),
                                    child: Spanduk(
                                      key: const ValueKey('koneksi-terputus'),
                                      nada: Nada.peringatan,
                                      ikon: Icons.cloud_off,
                                      pesan:
                                          'Koneksi terputus, ${_antrean.length} jawaban belum terkirim. Tetap kerjakan dan cari sinyal: jawaban yang belum '
                                          'terkirim saat waktu habis tidak dinilai. Jangan tutup atau muat ulang halaman ini.',
                                      umumkan: true,
                                    ),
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
                                  fokusJudul: _fokusJudul,
                                  onUbah: (v) => _ubahJawaban(soal, v),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (lebar)
                        SizedBox(
                          width: 300,
                          child: _DaerahTab(3, child: Material(color: Colors.white, child: navigasi)),
                        ),
                    ],
                  ),
                ),
          bottomNavigationBar: _mengumpulkan || tertutupi
              ? null
              : _DaerahTab(
                  2,
                  child: SafeArea(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(top: BorderSide(color: Warna.tintaMuda)),
                      ),
                      child: _BilahSoal(
                        lebar: lebar,
                        ragu: _ragu[soal.id] ?? false,
                        onRagu: () => _ubahRagu(soal.id),
                        onSebelumnya: _indeks == 0 ? null : () => _bukaSoal(_indeks - 1),
                        onBerikutnya: _indeks == data.soal.length - 1 ? null : () => _bukaSoal(_indeks + 1),
                        onKumpulkan: () => _kumpulkan(_Pemicu.tombol),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Tombol di bawah soal. Di soal terakhir ([onBerikutnya] null) tombol lanjutnya menjadi Kumpulkan.
class _BilahSoal extends StatelessWidget {
  const _BilahSoal({
    required this.lebar,
    required this.ragu,
    required this.onRagu,
    required this.onSebelumnya,
    required this.onBerikutnya,
    required this.onKumpulkan,
  });

  final bool lebar;
  final bool ragu;
  final VoidCallback onRagu;
  final VoidCallback? onSebelumnya;
  final VoidCallback? onBerikutnya;
  final VoidCallback onKumpulkan;

  @override
  Widget build(BuildContext context) {
    final kumpulkan = onBerikutnya == null
        ? FilledButton.icon(onPressed: onKumpulkan, icon: const Icon(Icons.send), label: const Text('Kumpulkan'))
        : null;
    // Di ponsel sempit atau dengan teks besar, Kumpulkan di baris yang sama memotong tulisan Ragu-ragu.
    final diBawah = kumpulkan != null && MediaQuery.sizeOf(context).width < 200 + MediaQuery.textScalerOf(context).scale(155);
    final baris = Row(
      children: [
        lebar
            ? OutlinedButton.icon(onPressed: onSebelumnya, icon: const Icon(Icons.chevron_left), label: const Text('Sebelumnya'))
            : IconButton.outlined(tooltip: 'Soal sebelumnya', onPressed: onSebelumnya, icon: const Icon(Icons.chevron_left)),
        const SizedBox(width: Jarak.s2),
        Expanded(
          child: Center(
            heightFactor: 1,
            child: FilterChip(
              selected: ragu,
              selectedColor: Warna.ragu.withValues(alpha: 0.35),
              label: const Text('Ragu-ragu'),
              onSelected: (_) => onRagu(),
            ),
          ),
        ),
        if (!diBawah) ...[
          const SizedBox(width: Jarak.s2),
          if (kumpulkan != null)
            kumpulkan
          else if (lebar)
            FilledButton.icon(
              onPressed: onBerikutnya,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.chevron_right),
              label: const Text('Berikutnya'),
            )
          else
            IconButton.filled(tooltip: 'Soal berikutnya', onPressed: onBerikutnya, icon: const Icon(Icons.chevron_right)),
        ],
      ],
    );
    if (!diBawah) return baris;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [baris, const SizedBox(height: Jarak.s2), kumpulkan],
    );
  }
}

/// Satu daerah halaman dalam urutan tombol Tab, menurut [urutan]. Tanpa ini Flutter mengurutkan menurut baris di layar, sehingga fokus
/// melompat bolak-balik di antara pilihan jawaban dan daftar soal di sebelahnya. Di dalam daerahnya urutannya tetap menurut letak.
class _DaerahTab extends StatelessWidget {
  const _DaerahTab(this.urutan, {required this.child});

  final double urutan;
  final Widget child;

  @override
  Widget build(BuildContext context) => FocusTraversalOrder(order: NumericFocusOrder(urutan), child: FocusTraversalGroup(child: child));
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
    required this.fokusJudul,
    required this.onUbah,
  });

  final int nomor;
  final int jumlah;
  final SoalPeserta soal;
  final StimulusPeserta? stimulus;
  final Object? jawaban;
  final bool lebar;
  final FocusNode fokusJudul;
  final ValueChanged<Object?> onUbah;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final bagianSoal = ListView(
      padding: const EdgeInsets.all(Jarak.s5),
      children: [
        Semantics(
          container: true,
          header: true,
          child: Focus(
            focusNode: fokusJudul,
            skipTraversal: true,
            child: Row(
              children: [
                Text('Soal $nomor', style: tema.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                Text('  dari $jumlah', style: tema.textTheme.bodyMedium),
              ],
            ),
          ),
        ),
        const SizedBox(height: Jarak.s1),
        Text(
          soal.tipe.petunjuk,
          style: tema.textTheme.bodySmall?.copyWith(color: Warna.tinta, fontWeight: FontWeight.w600),
        ),
        if (!lebar && stimulus != null) ...[
          const SizedBox(height: Jarak.s3),
          KartuBacaan(judul: stimulus!.judul, teks: stimulus!.teks, tautanAktif: false),
        ],
        const SizedBox(height: Jarak.s4),
        // Tautan mati selama mengerjakan: membukanya tercatat sebagai pelanggaran.
        Konten(soal.teks, soal: true, tautanAktif: false),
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
                Konten(stimulus!.teks, soal: true, tautanAktif: false),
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
