import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/kontrak.dart' show Kontrak;
import '../../../data/bimbel/model_kelas.dart' show Pertemuan;
import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../data/providers.dart' show penggunaProvider;
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../rute_bimbel/rute_path.dart';
import '../../../tema.dart';
import '../../../util/bimbel/layar_nyala.dart' show LayarNyala, layarNyalaProvider;
import '../../../util/bimbel/suntingan_belum_disimpan.dart';
import '../../../util/waktu.dart';
import '../../../widget/bilah_aksi.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/bimbel/bersama/latar_program.dart' show ProgramTakTerbaca;
import '../../../widget/latar.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'daftar_abstrak.dart';
import 'daftar_hadir.dart';
import 'kendali_qr_absen.dart';
import 'panel_kode.dart';
import 'penyedia_fasilitator.dart';
import 'sumber_absen.dart';

/// Lebar mulai dari mana layar QR memakai dua kolom.
const double lebarDuaKolomQr = 900;

/// Yang boleh dilakukan menurut jam server: `berakhir` = programnya sudah berakhir; `buka` dan `kehadiran` = mengapa membuka absen atau
/// mengubah kehadiran sedang tertahan, null bila boleh.
typedef _BatasWaktu = ({bool berakhir, String? buka, String? kehadiran});

/// Mengapa fasilitator belum atau tidak lagi bisa membuka absen [p] (jendela kontrak, juga ditegakkan server); null bila bisa.
/// Admin tidak dibatasi.
String? alasanTertahan(ProgramBimbel program, Pertemuan p, DateTime sekarang, {required bool admin}) {
  final (mulai, selesai) = (p.mulai, p.selesai);
  if (admin || mulai == null || selesai == null || p.dalamJendelaBukaAbsen(sekarang)) return null;
  final awal = mulai.subtract(const Duration(minutes: Kontrak.batasBukaAbsenSebelumMenit));
  if (sekarang.isBefore(awal)) return 'Absen bisa dibuka mulai ${formatTanggalSingkat(awal)}.';
  if (!p.dalamJendelaManual(sekarang, program.poin.abstrakHari)) {
    return 'Batas waktu membuka absen dan mencatat hadir pertemuan ini sudah lewat. Hubungi panitia bila ada yang perlu dibetulkan.';
  }
  // Program yang berakhir lebih dulu menutup hadir manual juga.
  final batas = selesai.add(Duration(days: program.poin.abstrakHari));
  final akhir = program.berakhir;
  return 'Batas waktu membuka absen sudah lewat. Peserta yang belum tercatat masih bisa kamu tambahkan lewat "Tambah hadir manual" '
      'sampai ${formatTanggalSingkat(akhir != null && akhir.isBefore(batas) ? akhir : batas)}.';
}

/// Layar QR absen untuk fasilitator slot dan admin (rencana induk bagian 9): buka dan tutup absen, QR besar dan kode 6 digit
/// yang berputar menurut jam server tanpa memanggil server tiap detik, mode layar bersama (hanya QR dan kode), serta daftar
/// hadir langsung dengan bonus, hadir manual, dan tinjau abstrak.
class HalamanQrAbsen extends ConsumerStatefulWidget {
  const HalamanQrAbsen({super.key, required this.programId, required this.pertemuanId});

  final String programId;
  final String pertemuanId;

  @override
  ConsumerState<HalamanQrAbsen> createState() => _HalamanQrAbsenState();
}

class _HalamanQrAbsenState extends ConsumerState<HalamanQrAbsen> with WidgetsBindingObserver, KendaliQrAbsen<HalamanQrAbsen> {
  late final LayarNyala _layar;
  late final SumberAbsenPertemuan _sumber = SumberAbsenPertemuan(widget.programId, widget.pertemuanId);

  bool _bersama = false;

  /// Bonus yang belum disimpan di daftar hadir: tombol simpannya menempel di bilah bawah, dan meninggalkan halaman bertanya
  /// dulu (PopScope di sini, onExit rute untuk Back peramban dan menu).
  final PengendaliBonus _bonus = PengendaliBonus();

  /// Catatan peninjau abstrak yang belum dikirim.
  final Map<String, String> _catatanAbstrak = {};
  late final PenandaSuntingan _penanda;
  late final LapisanTerbuka _lapisan;

  /// Wake lock sudah diminta (hanya setelah akses terbukti, supaya orang lain tidak menahan layar).
  bool _layarMenyala = false;

  // Keadaan terakhir yang dihitung build, dibaca oleh pemeriksa per detik.
  Pertemuan? _pertemuan;
  ProgramBimbel? _program;
  bool _diizinkan = false;

  @override
  SumberAbsen get sumberAbsen => _sumber;

  @override
  CerminAbsen? get cerminAbsen => _pertemuan == null ? null : CerminAbsen.pertemuan(_pertemuan!);

  @override
  bool get kendaliDiizinkan => _diizinkan;

  _BatasWaktu _batasWaktu(ProgramBimbel program, Pertemuan p, DateTime sekarang, {required bool admin}) => (
    berakhir: program.sudahBerakhir(sekarang),
    buka: alasanTertahan(program, p, sekarang, admin: admin),
    kehadiran: alasanKehadiranTertahan(program, p, sekarang, admin: admin),
  );

  @override
  Object? penandaLayar(DateTime sekarang) => switch ((_program, _pertemuan)) {
    (final program?, final p?) => _batasWaktu(program, p, sekarang, admin: ref.read(penggunaProvider).value?.admin ?? false),
    _ => null,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _layar = ref.read(layarNyalaProvider);
    _penanda = ref.read(suntinganBelumDisimpanProvider);
    _bonus.addListener(_bonusBerubah);
    _lapisan = ref.read(lapisanTerbukaProvider)..pasang(this, lingkup: _alamat, terbuka: () => _bersama && _diizinkan, tutup: _tutupBersama);
  }

  String get _alamat => Rute.qrAbsen(widget.programId, widget.pertemuanId);

  /// Keluar dari Mode layar bersama: tombol di pojoknya, atau Back peramban (Back berikutnya baru meninggalkan layar QR).
  void _tutupBersama() => setState(() => _bersama = false);

  /// Dilaporkan dari sini, bukan dari daftarnya: tulisannya tetap ada selama daftarnya tersembunyi.
  void _lapor() => _penanda.atur(this, _bonus.berubah > 0 || _catatanAbstrak.isNotEmpty, lingkup: _alamat);

  void _bonusBerubah() {
    _lapor();
    if (mounted) setState(() {});
  }

  Future<void> _kembali() async {
    // Bila ada juga catatan abstrak yang belum dikirim, penjaga rute bertanya satu kali untuk keduanya: tanda bonusnya tidak dilepas
    // di sini, supaya Batal di pertanyaan itu tetap menjaga bonusnya.
    if (_catatanAbstrak.isEmpty) {
      if (_bonus.berubah > 0) {
        final buang = await _penanda.tanya(
          () => konfirmasi(
            context,
            judul: 'Buang bonus yang belum disimpan?',
            isi: 'Bonus ${_bonus.berubah} peserta belum disimpan dan akan hilang.',
            ya: 'Buang',
            bahaya: true,
          ),
        );
        if (!buang || !mounted) return;
      }
      _penanda.lepas(this);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_layarMenyala) unawaited(_layar.matikan());
    _penanda.lepas(this);
    _lapisan.lepas(this);
    _bonus
      ..removeListener(_bonusBerubah)
      ..dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Kembali ke tab: jam dan rahasia mungkin sudah berubah selama tab tersembunyi.
    if (state == AppLifecycleState.resumed) periksaKode(paksa: true);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<DateTime>>(detakDetikProvider, (_, _) => saatDetak());
    final pid = widget.programId;
    final semua = ref.watch(pertemuanProgramProvider(pid));
    final program = ref.watch(programBimbelProvider(pid));

    Widget badan;
    if (semua.hasError) {
      badan = _galatMuat(semua.error!, () => ref.invalidate(pertemuanProgramProvider(pid)));
      _diizinkan = false;
    } else if (program.hasError) {
      badan = _galatMuat(program.error!, () => ref.invalidate(programBimbelProvider(pid)));
      _diizinkan = false;
    } else if (!semua.hasValue || !program.hasValue) {
      badan = const MemuatDiam('Memuat pertemuan...');
      _diizinkan = false;
    } else {
      final p = semua.requireValue.where((x) => x.id == widget.pertemuanId).firstOrNull;
      final pr = program.value;
      if (p == null || pr == null) {
        badan = const SingleChildScrollView(
          padding: EdgeInsets.all(Jarak.s5),
          child: Kosong(ikon: Icons.event_busy_outlined, judul: 'Pertemuan tidak ditemukan', pesan: 'Periksa kembali alamat halaman atau kembali ke beranda.'),
        );
        _diizinkan = false;
      } else {
        final akses = ref.watch(aksesFasilitatorProvider((programId: pid, slotId: slotDari(p))));
        if (akses.hasError) {
          badan = PesanGalat(GalatBimbel.dari(akses.error!).pesan, ulangi: _ulangiAkses);
          _diizinkan = false;
        } else if (!akses.hasValue) {
          badan = const MemuatDiam('Memeriksa akses...');
          _diizinkan = false;
        } else if (akses.requireValue != true) {
          badan = const SingleChildScrollView(
            padding: EdgeInsets.all(Jarak.s5),
            child: Kosong(
              ikon: Icons.lock_outline,
              judul: 'Hanya fasilitator kelas ini',
              pesan: 'Layar QR absen hanya bisa dibuka oleh fasilitator kelas ini dan panitia.',
            ),
          );
          _diizinkan = false;
        } else {
          _pertemuan = p;
          _program = pr;
          _diizinkan = true;
          badan = _badanUtama(context, pr, p);
        }
      }
    }

    if (_diizinkan) {
      if (!_layarMenyala) {
        _layarMenyala = true;
        unawaited(_layar.nyalakan());
      }
      // Pemeriksa per detik bisa datang sebelum data pertama; periksa juga setelah tiap bingkai.
      WidgetsBinding.instance.addPostFrameCallback((_) => periksaKode());
    }

    if (_bersama && _diizinkan) {
      // Mode layar bersama: latar tinta gelap supaya kartu QR putih menonjol saat dibagikan lewat Meet.
      return Scaffold(
        backgroundColor: Warna.tinta950,
        body: LatarGarisBuku(warna: Colors.white.withValues(alpha: 0.05), child: SafeArea(child: badan)),
      );
    }
    // Tombol kembali bawaan selalu ada: rute `qr` bersarang di bawah `/pertemuan/:programId/:id`, jadi tumpukan halaman (juga
    // saat dibuka langsung lewat tautan atau markah) memuat halaman pertemuan, yang sendiri punya ikon ke beranda.
    final berubah = _bonus.berubah;
    return PopScope(
      canPop: berubah == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_kembali());
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('QR absen'), actions: const [MenuAkun()]),
        body: badan,
        // Hanya selama ada bonus yang diubah: bilah ini tidak boleh menutupi kartu QR tanpa alasan.
        bottomNavigationBar: berubah == 0 && !_bonus.sibuk
            ? null
            : BilahAksi(
                keterangan: Text('Bonus $berubah peserta belum disimpan.'),
                sibuk: _bonus.sibuk,
                aksi: [TombolSimpanBonus(berubah: berubah, menyimpan: _bonus.sibuk, simpan: _bonus.simpan)],
              ),
      ),
    );
  }

  /// Galat memuat program atau pertemuannya. Penolakan tetap sama bila diulang, jadi hanya galat lain yang diberi "Coba lagi".
  Widget _galatMuat(Object galat, VoidCallback ulangi) {
    final g = GalatBimbel.dari(galat);
    return g.kode == 'permission-denied' || g.kode == 'not-found' ? const ProgramTakTerbaca() : PesanGalat(g.pesan, ulangi: ulangi);
  }

  /// "Coba lagi" pada galat akses: buka ulang sumber aslinya (keanggotaan, program, slot). Provider turunan seperti
  /// `konteksSayaProvider` hanya menghitung ulang dari sumber yang masih galat, karena stream Firestore yang sudah berakhir
  /// dengan galat tidak menyala lagi sebelum di-invalidate.
  void _ulangiAkses() {
    final pid = widget.programId;
    ref.invalidate(keanggotaanSayaProvider);
    ref.invalidate(programBimbelProvider(pid));
    ref.invalidate(slotProgramProvider(pid));
  }

  Widget _badanUtama(BuildContext context, ProgramBimbel program, Pertemuan p) {
    final tercatat = keadaanSekarang(CerminAbsen.pertemuan(p));
    final admin = ref.watch(penggunaProvider).value?.admin ?? false;
    final batas = _batasWaktu(program, p, sekarangServer, admin: admin);
    final berakhir = batas.berakhir;
    // Server menolak absen begitu program berakhir, juga bila pertemuannya masih tercatat terbuka.
    final keadaan = (terbuka: tercatat.terbuka && !berakhir, bukaKe: tercatat.bukaKe);

    return LayoutBuilder(
      builder: (context, box) {
        final lebar = box.maxWidth >= lebarDuaKolomQr;
        // Sisi QR: di layar lebar menurut tinggi (kartu QR dan kode muat tanpa digulir), di ponsel menurut lebar layar
        // dikurangi jarak tepi dan bingkai kartu. Layar bersama punya rumus sendiri (panel_kode.dart).
        final mendatar = _bersama && layarBersamaMendatar(box);
        final ukuranQr = mendatar
            ? ukuranQrMendatar(box)
            : _bersama
            ? ukuranQrTegak(box)
            : lebar
            ? (box.maxHeight - 300).clamp(240.0, 480.0)
            : (box.maxWidth - 2 * Jarak.s4 - lebarKartuKode(0)).clamp(180.0, 300.0);
        final kode = _bagianKode(context, p, keadaan, batas, ukuranQr, lebarKolom: mendatar ? lebarKolomKode(box, ukuranQr) : null);

        if (_bersama) {
          return Stack(
            children: [
              Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: Jarak.s4, vertical: mendatar ? Jarak.s2 : Jarak.s5),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Ruang untuk tombol keluar di pojok kanan atas: di ponsel di atas judul (judul memakai lebar penuh dan
                      // tidak patah baris), di layar lebar di kiri dan kanan judul.
                      Padding(
                        padding: box.maxWidth < 600 ? const EdgeInsets.only(top: Jarak.s10) : const EdgeInsets.symmetric(horizontal: Jarak.s10),
                        child: _kepala(context, program, p, tengah: true),
                      ),
                      SizedBox(height: mendatar ? Jarak.s2 : Jarak.s5),
                      kode,
                    ],
                  ),
                ),
              ),
              PositionedDirectional(
                top: Jarak.s2,
                end: Jarak.s2,
                child: IconButton(
                  onPressed: _tutupBersama,
                  icon: const Icon(Icons.close_fullscreen),
                  tooltip: 'Keluar dari mode layar bersama',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white.withValues(alpha: 0.1),
                  ).copyWith(side: sisiFokus(Colors.white)),
                ),
              ),
            ],
          );
        }

        final kontrol = _kontrol(context, p, keadaan, batas, admin: admin);
        final daftar = p.terjadwal
            ? [
                DaftarHadir(program: program, pertemuan: p, admin: admin, bacaSaja: berakhir, tertahan: batas.kehadiran, pengendali: _bonus),
                const SizedBox(height: Jarak.s8),
                // Admin masih boleh meninjau abstrak sesudah program berakhir (A-210).
                DaftarAbstrak(
                  program: program,
                  pertemuan: p,
                  catatanDitulis: _catatanAbstrak,
                  padaCatatan: _lapor,
                  bacaSaja: berakhir && !admin,
                  berakhir: berakhir,
                ),
              ]
            : const <Widget>[];

        if (lebar) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: lebarKartuKode(ukuranQr) + 2 * Jarak.s6,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(Jarak.s6),
                  child: Column(children: [kode]),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(0, Jarak.s6, Jarak.s6, Jarak.s10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [_kepala(context, program, p), const SizedBox(height: Jarak.s4), kontrol, const SizedBox(height: Jarak.s8), ...daftar],
                  ),
                ),
              ),
            ],
          );
        }
        // Bukan ListView lazy: semua bagian selalu terbangun (daftar paling banyak 300 baris).
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Jarak.s4, Jarak.s4, Jarak.s4, Jarak.s10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _kepala(context, program, p),
              const SizedBox(height: Jarak.s4),
              // Penjelasannya ada di kartu kendali, yang di ponsel jatuh di bawah layar. Pembaca layar cukup mendengar yang di sana.
              if (peringatanKode(keadaan) != null) ...[
                const ExcludeSemantics(child: Center(child: Label('Kode baru belum bisa diambil', nada: Nada.peringatan, ikon: Icons.warning_amber_outlined))),
                const SizedBox(height: Jarak.s2),
              ],
              Center(child: kode),
              const SizedBox(height: Jarak.s4),
              kontrol,
              const SizedBox(height: Jarak.s8),
              ...daftar,
            ],
          ),
        );
      },
    );
  }

  /// Nama kelas dan mapel, fase, dan jadwal. [tengah] untuk mode layar bersama (latar gelap): rata tengah, teks terang, tanpa
  /// jadwal.
  Widget _kepala(BuildContext context, ProgramBimbel program, Pertemuan p, {bool tengah = false}) {
    final tema = Theme.of(context).textTheme;
    final nama = 'Kelas ${p.kelas} · ${program.namaMapel(p.mapel)}';
    final fase = program.faseNomor(p.fase)?.nama;
    final rata = tengah ? TextAlign.center : TextAlign.start;
    return Column(
      crossAxisAlignment: tengah ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(nama, style: tema.headlineSmall?.copyWith(color: tengah ? Colors.white : null), textAlign: rata),
        ),
        const SizedBox(height: Jarak.s1),
        Text(
          [if (fase != null && fase.isNotEmpty) fase else 'Fase ${p.fase}', if (p.judul.isNotEmpty) p.judul].join(' · '),
          style: tema.bodyMedium?.copyWith(color: tengah ? Warna.tinta200 : Warna.teksRedup),
          textAlign: rata,
        ),
        if (p.mulai != null && p.selesai != null && !tengah) ...[
          const SizedBox(height: Jarak.s1),
          Row(
            children: [
              const ExcludeSemantics(child: Icon(Icons.event_outlined, size: 16, color: Warna.tinta500)),
              const SizedBox(width: Jarak.s2),
              Expanded(child: Text(formatRentang(p.mulai!, p.selesai!), style: tema.bodySmall)),
            ],
          ),
        ],
      ],
    );
  }

  Widget _bagianKode(
    BuildContext context,
    Pertemuan p,
    ({bool terbuka, int bukaKe}) keadaan,
    _BatasWaktu batas,
    double ukuranQr, {
    double? lebarKolom,
  }) {
    if (!p.terjadwal) {
      return _kartuPesan(
        ukuranQr,
        Icons.event_busy_outlined,
        'Jadwal belum diatur panitia',
        'Absen baru bisa dibuka setelah panitia mengisi jadwal pertemuan ini.',
      );
    }
    if (!keadaan.terbuka) {
      // Sesudah program berakhir absennya tidak akan dibuka lagi, juga yang belum pernah.
      final pernah = keadaan.bukaKe > 0 || batas.berakhir;
      return _kartuPesan(
        ukuranQr,
        pernah ? Icons.lock_clock_outlined : Icons.qr_code_2,
        pernah ? 'Absen ditutup' : 'Absen belum dibuka',
        batas.berakhir
            ? 'Program sudah berakhir.'
            : _bersama
            ? 'Kode QR tidak tampil.'
            : batas.buka != null
            ? 'QR dan kode tampil di sini selama absen dibuka.'
            : 'Tekan "${pernah ? 'Buka absen lagi' : 'Buka absen'}" untuk menampilkan QR dan kode.',
      );
    }
    return kartuKodeTerbuka(keadaan, ukuranQr, lebarKolom: lebarKolom, denganPeringatan: _bersama);
  }

  /// Pengganti kartu QR saat kode tidak tampil, selebar kartu QR supaya tata letaknya tidak melompat.
  Widget _kartuPesan(double ukuranQr, IconData ikon, String judul, String pesan) => SizedBox(
    width: lebarKartuKode(ukuranQr),
    child: Kosong(ikon: ikon, judul: judul, pesan: pesan),
  );

  Widget _kontrol(BuildContext context, Pertemuan p, ({bool terbuka, int bukaKe}) keadaan, _BatasWaktu batas, {required bool admin}) {
    final tema = Theme.of(context);
    if (!p.terjadwal) return const SizedBox.shrink();
    final sampai = sampaiTampil(CerminAbsen.pertemuan(p), keadaan);
    final (:berakhir, buka: tertahan, kehadiran: _) = batas;
    final kabar = berakhir
        ? 'Program sudah berakhir. ${admin ? 'Yang masih bisa hanya meninjau abstrak.' : 'Layar ini hanya untuk dilihat.'}'
        : keadaan.terbuka
        ? 'Absen terbuka${sampai == null ? '' : ' sampai ${formatJam(sampai)}'}.'
        : keadaan.bukaKe > 0
        ? 'Absen ditutup.'
        : 'Absen belum dibuka.';
    // Kendali absen dikelompokkan dalam satu kartu: keadaan, tombol, galat, dan catatan mode layar bersama.
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Jarak.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Wrap(
                spacing: Jarak.s2,
                runSpacing: Jarak.s2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Label(keadaan.terbuka ? 'Terbuka' : 'Tertutup', nada: keadaan.terbuka ? Nada.sukses : Nada.info),
                  Text(kabar, style: tema.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: Warna.tinta950)),
                ],
              ),
            ),
            if (!berakhir) ...[
              const SizedBox(height: Jarak.s4),
              Wrap(
                spacing: Jarak.s2,
                runSpacing: Jarak.s2,
                children: [
                  if (!keadaan.terbuka)
                    FilledButton.icon(
                      onPressed: sibukAksi || tertahan != null ? null : bukaAbsen,
                      icon: sibukAksi
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.lock_open_outlined),
                      label: Text(keadaan.bukaKe > 0 ? 'Buka absen lagi' : 'Buka absen'),
                    )
                  else ...[
                    FilledButton.icon(
                      onPressed: () => setState(() => _bersama = true),
                      icon: const Icon(Icons.cast_outlined),
                      label: const Text('Mode layar bersama'),
                    ),
                    OutlinedButton.icon(
                      onPressed: sibukAksi ? null : putarUlangKode,
                      icon: const Icon(Icons.autorenew),
                      label: const Text('Putar ulang kode'),
                    ),
                    OutlinedButton.icon(
                      onPressed: sibukAksi ? null : tutupAbsen,
                      icon: const Icon(Icons.lock_outline),
                      label: const Text('Tutup absen'),
                    ),
                  ],
                ],
              ),
            ],
            if (!berakhir && !keadaan.terbuka && tertahan != null) ...[
              const SizedBox(height: Jarak.s2),
              Text(tertahan, style: tema.textTheme.bodySmall),
            ],
            if (galatAksi != null) ...[
              const SizedBox(height: Jarak.s3),
              Spanduk(nada: Nada.bahaya, pesan: galatAksi!, umumkan: true),
            ],
            if (peringatanKode(keadaan) case final peringatan?) ...[const SizedBox(height: Jarak.s3), peringatan],
            if (keadaan.terbuka) ...[
              const SizedBox(height: Jarak.s3),
              Text('Mode layar bersama menyembunyikan daftar hadir dan tombol, jadi aman dibagikan lewat Meet.', style: tema.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

