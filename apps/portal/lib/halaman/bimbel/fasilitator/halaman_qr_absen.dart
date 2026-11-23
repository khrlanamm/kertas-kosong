import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_kelas.dart' show Pertemuan;
import '../../../data/bimbel/model_presensi.dart' show KodeAbsen;
import '../../../data/bimbel/model_program.dart' show ProgramBimbel;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/bimbel/layar_nyala.dart' show LayarNyala;
import '../../../util/waktu.dart';
import '../../../widget/bilah_atas.dart';
import '../../../widget/umum.dart';
import 'daftar_abstrak.dart';
import 'daftar_hadir.dart';
import 'logika_kode.dart';
import 'panel_kode.dart';
import 'penyedia_fasilitator.dart';

/// Lebar mulai dari mana layar QR memakai dua kolom.
const double lebarDuaKolomQr = 900;

/// Hasil terakhir `buka` atau `tutup` yang sudah berhasil tetapi belum tercermin di stream pertemuan.
class _Lokal {
  const _Lokal({required this.bukaKe, required this.terbuka, this.sampai});

  final int bukaKe;
  final bool terbuka;
  final DateTime? sampai;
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

class _HalamanQrAbsenState extends ConsumerState<HalamanQrAbsen> with WidgetsBindingObserver {
  late final LayarNyala _layar;

  // Daftar kode dari server dan catatan pengambilannya (waktu = jam server).
  KodeAbsen? _kode;
  int? _diambilMs;
  int? _bukaKeSudahDiambil;
  bool _mengambil = false;
  int? _gagalMs;
  String? _galatKode;

  // Aksi buka, tutup, putar ulang.
  bool _sibukAksi = false;
  String? _galatAksi;
  _Lokal? _lokal;

  bool _bersama = false;

  /// Wake lock sudah diminta (hanya setelah akses terbukti, supaya orang lain tidak menahan layar).
  bool _layarMenyala = false;

  // Keadaan terakhir yang dihitung build, dibaca oleh pemeriksa per detik.
  Pertemuan? _pertemuan;
  bool _diizinkan = false;
  bool? _terbukaTerakhir;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _layar = ref.read(layarNyalaProvider);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_layarMenyala) unawaited(_layar.matikan());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Kembali ke tab: jam dan rahasia mungkin sudah berubah selama tab tersembunyi.
    if (state == AppLifecycleState.resumed) _periksa(paksa: true);
  }

  DateTime get _sekarang => ref.read(jamServerProvider).sekarang();

  /// Hasil buka atau tutup lokal belum tercermin di dokumen pertemuan [p].
  /// - Buka: belum, selama `bukaKe` dokumen lebih kecil. `bukaKe` yang sama atau lebih besar berarti pembukaan itu sudah
  ///   terlihat, jadi `absenDibuka == false` di sana berarti sudah ditutup sesudahnya (mis. dari perangkat lain).
  /// - Tutup: belum, selama `bukaKe` dokumen lebih kecil, atau sama tetapi dokumen masih `absenDibuka`.
  static bool _lokalBelumTersusul(Pertemuan p, _Lokal l) => p.bukaKe < l.bukaKe || (p.bukaKe == l.bukaKe && !l.terbuka && p.absenDibuka);

  /// Keadaan absen yang berlaku: dokumen pertemuan, kecuali hasil buka/tutup terbaru belum sampai di stream. Begitu
  /// dokumen menyusul, hasil lokal dibuang: sejak itu dokumen yang benar, termasuk bila ditutup dari perangkat lain.
  ({bool terbuka, int bukaKe}) _keadaan(Pertemuan p, DateTime sekarang) {
    var terbuka = p.absenTerbuka(sekarang);
    var bukaKe = p.bukaKe;
    final l = _lokal;
    if (l != null) {
      if (_lokalBelumTersusul(p, l)) {
        bukaKe = l.bukaKe;
        terbuka = l.terbuka && (l.sampai == null || sekarang.isBefore(l.sampai!));
      } else {
        _lokal = null;
      }
    }
    final k = _kode;
    if (terbuka && k != null && k.bukaKe == bukaKe && k.habis(sekarang.millisecondsSinceEpoch)) terbuka = false;
    return (terbuka: terbuka, bukaKe: bukaKe);
  }

  void _saatDetak() {
    final p = _pertemuan;
    if (!mounted || !_diizinkan || p == null) return;
    // Absen yang kedaluwarsa tidak mengubah dokumen apa pun: tampilan harus berpindah sendiri.
    if (_keadaan(p, _sekarang).terbuka != _terbukaTerakhir) setState(() {});
    _periksa();
  }

  /// Ambil ulang daftar kode bila perlu (lihat [alasanAmbilKode]). Aman dipanggil sering-sering.
  void _periksa({bool paksa = false}) {
    final p = _pertemuan;
    if (!mounted || !_diizinkan || p == null || _mengambil || _sibukAksi) return;
    final sekarang = _sekarang;
    final keadaan = _keadaan(p, sekarang);
    if (!keadaan.terbuka) return;
    final ms = sekarang.millisecondsSinceEpoch;
    final gagal = _gagalMs;
    if (!paksa && gagal != null && ms - gagal < jedaUlangKode.inMilliseconds) return;
    final alasan = paksa
        ? AlasanAmbilKode.usang
        : alasanAmbilKode(kode: _kode, diambilMs: _diambilMs, sekarangMs: ms, bukaKePertemuan: keadaan.bukaKe);
    if (alasan == null) return;
    final diambil = _diambilMs;
    // Cegah putaran tanpa akhir bila server memberi daftar pendek atau bukaKe yang tidak menyusul.
    if (alasan == AlasanAmbilKode.bukaKeBeda && _bukaKeSudahDiambil == keadaan.bukaKe) return;
    if ((alasan == AlasanAmbilKode.hampirHabis || alasan == AlasanAmbilKode.usang) && !paksa && diambil != null && ms - diambil < 3000) return;
    unawaited(_ambilKode(keadaan.bukaKe));
  }

  Future<void> _ambilKode(int bukaKe) async {
    if (_mengambil) return;
    setState(() => _mengambil = true);
    try {
      // Jawaban kodeAbsen membawa jam server: kalibrasi jam dari situ (tanpa panggilan tambahan). Tanpa ini perangkat yang
      // jamnya meleset atau penyelarasan awal yang gagal membuat QR memakai jendela kode yang salah sampai penyelarasan berikutnya.
      final kode = await ref.read(jamServerProvider.notifier).ukurDari(
        () => ref.read(fungsiBimbelProvider).kodeAbsen(widget.programId, widget.pertemuanId),
        (k) => k.sekarangMs,
      );
      if (!mounted) return;
      setState(() {
        _kode = kode;
        _diambilMs = _sekarang.millisecondsSinceEpoch;
        _bukaKeSudahDiambil = bukaKe;
        _galatKode = null;
        _gagalMs = null;
      });
    } on GalatBimbel catch (e) {
      if (!mounted) return;
      setState(() {
        _galatKode = e.pesan;
        _gagalMs = _sekarang.millisecondsSinceEpoch;
      });
    } finally {
      if (mounted) setState(() => _mengambil = false);
    }
  }

  Future<void> _buka(Pertemuan p, {bool rotasi = false}) async {
    setState(() {
      _sibukAksi = true;
      _galatAksi = null;
    });
    try {
      final h = await ref.read(fungsiBimbelProvider).bukaAbsen(widget.programId, widget.pertemuanId, rotasi: rotasi ? true : null);
      if (!mounted) return;
      setState(() {
        _lokal = _Lokal(bukaKe: h.bukaKe, terbuka: h.absenDibuka, sampai: h.absenSampai);
        // Rahasia baru: daftar lama tidak berlaku lagi.
        _kode = null;
        _gagalMs = null;
        _galatKode = null;
        _sibukAksi = false;
      });
      tampilkanPesan(context, rotasi ? 'Kode diputar ulang. Kode lama tidak berlaku lagi.' : 'Absensi dibuka.');
      await _ambilKode(h.bukaKe);
    } on GalatBimbel catch (e) {
      if (!mounted) return;
      setState(() => _galatAksi = e.pesan);
      tampilkanPesan(context, e.pesan, galat: true);
    } finally {
      if (mounted && _sibukAksi) setState(() => _sibukAksi = false);
    }
  }

  Future<void> _tutup(Pertemuan p) async {
    final ya = await konfirmasi(
      context,
      judul: 'Tutup absensi?',
      isi: 'Peserta tidak bisa lagi absen sampai kamu membukanya kembali. Yang sudah absen tetap tercatat.',
      ya: 'Tutup absensi',
    );
    if (!ya || !mounted) return;
    setState(() {
      _sibukAksi = true;
      _galatAksi = null;
    });
    try {
      final bukaKe = _keadaan(p, _sekarang).bukaKe;
      await ref.read(fungsiBimbelProvider).tutupAbsen(widget.programId, widget.pertemuanId);
      if (!mounted) return;
      setState(() => _lokal = _Lokal(bukaKe: bukaKe, terbuka: false));
      tampilkanPesan(context, 'Absensi ditutup.');
    } on GalatBimbel catch (e) {
      if (!mounted) return;
      setState(() => _galatAksi = e.pesan);
      tampilkanPesan(context, e.pesan, galat: true);
    } finally {
      if (mounted) setState(() => _sibukAksi = false);
    }
  }

  Future<void> _putarUlang(Pertemuan p) async {
    final ya = await konfirmasi(
      context,
      judul: 'Putar ulang kode?',
      isi: 'Kode yang sekarang tampil langsung mati. Peserta yang belum absen harus memindai kode yang baru. Yang sudah absen tidak terpengaruh.',
      ya: 'Putar ulang',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    await _buka(p, rotasi: true);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<DateTime>>(detakDetikProvider, (_, _) => _saatDetak());
    final pid = widget.programId;
    final semua = ref.watch(pertemuanProgramProvider(pid));
    final program = ref.watch(programBimbelProvider(pid));

    Widget badan;
    if (semua.hasError) {
      badan = PesanGalat(GalatBimbel.dari(semua.error!).pesan, ulangi: () => ref.invalidate(pertemuanProgramProvider(pid)));
      _diizinkan = false;
    } else if (program.hasError) {
      badan = PesanGalat(GalatBimbel.dari(program.error!).pesan, ulangi: () => ref.invalidate(programBimbelProvider(pid)));
      _diizinkan = false;
    } else if (!semua.hasValue || !program.hasValue) {
      badan = const _MemuatDiam('Memuat pertemuan...');
      _diizinkan = false;
    } else {
      final p = semua.requireValue.where((x) => x.id == widget.pertemuanId).firstOrNull;
      final pr = program.value;
      if (p == null || pr == null) {
        badan = const SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: Kosong(ikon: Icons.event_busy_outlined, judul: 'Pertemuan tidak ditemukan', pesan: 'Periksa kembali alamat halaman atau kembali ke beranda.'),
        );
        _diizinkan = false;
      } else {
        final akses = ref.watch(aksesFasilitatorProvider((programId: pid, slotId: slotDari(p))));
        if (akses.hasError) {
          badan = PesanGalat(GalatBimbel.dari(akses.error!).pesan, ulangi: _ulangiAkses);
          _diizinkan = false;
        } else if (!akses.hasValue) {
          badan = const _MemuatDiam('Memeriksa akses...');
          _diizinkan = false;
        } else if (akses.requireValue != true) {
          badan = const SingleChildScrollView(
            padding: EdgeInsets.all(20),
            child: Kosong(
              ikon: Icons.lock_outline,
              judul: 'Hanya fasilitator kelas ini',
              pesan: 'Layar QR absen hanya bisa dibuka oleh fasilitator kelas ini dan admin.',
            ),
          );
          _diizinkan = false;
        } else {
          _pertemuan = p;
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
      WidgetsBinding.instance.addPostFrameCallback((_) => _periksa());
    }

    if (_bersama && _diizinkan) {
      return Scaffold(body: SafeArea(child: badan));
    }
    // Tombol kembali bawaan selalu ada: rute `qr` bersarang di bawah `/pertemuan/:programId/:id`, jadi tumpukan halaman (juga
    // saat dibuka langsung lewat tautan atau markah) memuat halaman pertemuan, yang sendiri punya ikon ke beranda.
    return Scaffold(
      appBar: AppBar(title: const Text('Layar QR absen'), actions: const [MenuAkun()]),
      body: badan,
    );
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
    final sekarang = _sekarang;
    final keadaan = _keadaan(p, sekarang);
    _terbukaTerakhir = keadaan.terbuka;
    final berakhir = program.sudahBerakhir(sekarang);

    return LayoutBuilder(
      builder: (context, box) {
        final lebar = box.maxWidth >= lebarDuaKolomQr;
        final ukuranQr = lebar
            ? (box.maxHeight - 300).clamp(260.0, 480.0)
            : (box.maxWidth - 64).clamp(200.0, 300.0);
        final kode = _bagianKode(context, program, p, keadaan, berakhir, ukuranQr);

        if (_bersama) {
          return Stack(
            children: [
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [_kepala(context, program, p, tengah: true), const SizedBox(height: 16), kode]),
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: IconButton(
                  onPressed: () => setState(() => _bersama = false),
                  icon: const Icon(Icons.close_fullscreen),
                  tooltip: 'Keluar dari mode layar bersama',
                  style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                ),
              ),
            ],
          );
        }

        final kontrol = _kontrol(context, program, p, keadaan, berakhir);
        final daftar = p.terjadwal
            ? [
                DaftarHadir(program: program, pertemuan: p, bacaSaja: berakhir),
                const SizedBox(height: 24),
                DaftarAbstrak(program: program, pertemuan: p, bacaSaja: berakhir),
              ]
            : const <Widget>[];

        if (lebar) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: ukuranQr + 64,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(children: [kode]),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(0, 20, 20, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [_kepala(context, program, p), const SizedBox(height: 12), kontrol, const SizedBox(height: 24), ...daftar],
                  ),
                ),
              ),
            ],
          );
        }
        // Bukan ListView lazy: semua bagian selalu terbangun (daftar paling banyak 300 baris).
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _kepala(context, program, p),
              const SizedBox(height: 16),
              Center(child: kode),
              const SizedBox(height: 16),
              kontrol,
              const SizedBox(height: 24),
              ...daftar,
            ],
          ),
        );
      },
    );
  }

  Widget _kepala(BuildContext context, ProgramBimbel program, Pertemuan p, {bool tengah = false}) {
    final tema = Theme.of(context);
    final nama = 'Kelas ${p.kelas} · ${program.namaMapel(p.mapel)}';
    final fase = program.faseNomor(p.fase)?.nama;
    return Column(
      crossAxisAlignment: tengah ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Text(nama, style: tema.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800), textAlign: tengah ? TextAlign.center : TextAlign.start),
        Text(
          [if (fase != null && fase.isNotEmpty) fase else 'Fase ${p.fase}', if (p.judul.isNotEmpty) p.judul].join(' · '),
          style: tema.textTheme.bodyMedium,
          textAlign: tengah ? TextAlign.center : TextAlign.start,
        ),
        if (p.mulai != null && p.selesai != null && !tengah)
          Text('${formatTanggalJam(p.mulai!)} sampai ${formatJam(p.selesai!)}', style: tema.textTheme.bodySmall),
      ],
    );
  }

  Widget _bagianKode(BuildContext context, ProgramBimbel program, Pertemuan p, ({bool terbuka, int bukaKe}) keadaan, bool berakhir, double ukuranQr) {
    final tema = Theme.of(context);
    if (!p.terjadwal) {
      return _kartuPesan(Icons.event_busy_outlined, 'Jadwal belum diatur admin', 'Absensi baru bisa dibuka setelah admin mengisi jadwal pertemuan ini.');
    }
    if (!keadaan.terbuka) {
      final pernah = keadaan.bukaKe > 0;
      return _kartuPesan(
        pernah ? Icons.lock_clock_outlined : Icons.qr_code_2,
        pernah ? 'Absensi ditutup' : 'Absensi belum dibuka',
        berakhir
            ? 'Program sudah berakhir.'
            : _bersama
            ? 'Kode QR tidak tampil.'
            : 'Tekan "${pernah ? 'Buka absensi lagi' : 'Buka absensi'}" untuk menampilkan QR dan kode.',
      );
    }
    final kode = _kode;
    final sah = kode != null && kode.bukaKe >= keadaan.bukaKe ? kode : null;
    if (sah != null) {
      return PanelKode(programId: widget.programId, pertemuanId: widget.pertemuanId, kode: sah, ukuranQr: ukuranQr);
    }
    if (_galatKode != null) {
      return SizedBox(
        width: ukuranQr,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 40, color: Warna.salah),
            const SizedBox(height: 8),
            Semantics(liveRegion: true, child: Text('Kode belum bisa dimuat. $_galatKode', textAlign: TextAlign.center, style: tema.textTheme.bodyMedium)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _mengambil ? null : () => unawaited(_ambilKode(keadaan.bukaKe)), child: const Text('Coba lagi')),
          ],
        ),
      );
    }
    return SizedBox(width: ukuranQr, height: ukuranQr, child: const Memuat(pesan: 'Memuat kode...'));
  }

  Widget _kartuPesan(IconData ikon, String judul, String pesan) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 420),
    child: Kosong(ikon: ikon, judul: judul, pesan: pesan),
  );

  Widget _kontrol(BuildContext context, ProgramBimbel program, Pertemuan p, ({bool terbuka, int bukaKe}) keadaan, bool berakhir) {
    final tema = Theme.of(context);
    if (!p.terjadwal) return const SizedBox.shrink();
    final sampai = _lokalSampai(p, keadaan);
    final kabar = berakhir
        ? 'Program sudah berakhir. Layar ini hanya untuk dilihat.'
        : keadaan.terbuka
        ? 'Absensi terbuka${sampai == null ? '' : ' sampai ${formatJam(sampai)}'}.'
        : keadaan.bukaKe > 0
        ? 'Absensi ditutup.'
        : 'Absensi belum dibuka.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          liveRegion: true,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Label(keadaan.terbuka ? 'Terbuka' : 'Tertutup', warna: keadaan.terbuka ? Warna.benar : Warna.tintaTua),
              Text(kabar, style: tema.textTheme.bodyMedium),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (!berakhir)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!keadaan.terbuka)
                FilledButton.icon(
                  onPressed: _sibukAksi ? null : () => _buka(p),
                  icon: _sibukAksi ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.lock_open_outlined),
                  label: Text(keadaan.bukaKe > 0 ? 'Buka absensi lagi' : 'Buka absensi'),
                )
              else ...[
                OutlinedButton.icon(
                  onPressed: _sibukAksi ? null : () => _tutup(p),
                  icon: const Icon(Icons.lock_outline),
                  label: const Text('Tutup absensi'),
                ),
                OutlinedButton.icon(
                  onPressed: _sibukAksi ? null : () => _putarUlang(p),
                  icon: const Icon(Icons.autorenew),
                  label: const Text('Putar ulang kode'),
                ),
                FilledButton.icon(
                  onPressed: () => setState(() => _bersama = true),
                  icon: const Icon(Icons.cast_outlined),
                  label: const Text('Mode layar bersama'),
                ),
              ],
            ],
          ),
        if (_galatAksi != null) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(_galatAksi!, style: tema.textTheme.bodyMedium?.copyWith(color: Warna.salah, fontWeight: FontWeight.w600)),
          ),
        ],
        if (keadaan.terbuka) ...[
          const SizedBox(height: 8),
          Text(
            'Mode layar bersama menyembunyikan daftar hadir dan tombol, jadi aman dibagikan lewat Meet.',
            style: tema.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  DateTime? _lokalSampai(Pertemuan p, ({bool terbuka, int bukaKe}) keadaan) {
    final l = _lokal;
    if (l != null && l.bukaKe == keadaan.bukaKe && l.terbuka && (p.bukaKe < l.bukaKe)) return l.sampai;
    return p.absenSampai;
  }
}

/// Keadaan memuat layar penuh tanpa animasi tak berujung: gerbang awal layar ini (pertemuan, program, akses) cepat, dan
/// penunjuk putar yang tak pernah berhenti menahan `pumpAndSettle` di tes rute bila data memang belum pernah datang.
class _MemuatDiam extends StatelessWidget {
  const _MemuatDiam(this.pesan);

  final String pesan;

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.hourglass_empty, size: 36, color: Warna.tinta),
            const SizedBox(height: 12),
            Text(pesan, textAlign: TextAlign.center),
          ],
        ),
      ),
    ),
  );
}
