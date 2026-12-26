import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/bimbel/model_presensi.dart' show KodeAbsen;
import '../../../data/bimbel/providers_bimbel.dart';
import '../../../layanan/bimbel/galat_bimbel.dart';
import '../../../tema.dart';
import '../../../util/waktu.dart';
import '../../../widget/spanduk.dart';
import '../../../widget/umum.dart';
import 'logika_kode.dart';
import 'panel_kode.dart';
import 'sumber_absen.dart';

/// Kendali kode layar QR absen, dipakai layar QR pertemuan bimbel dan layar QR seminar: buka, tutup, dan putar ulang absen,
/// serta mengambil daftar kode dari server bila perlu. Kode berputar menurut jam server tanpa memanggil server tiap detik.
///
/// Layar memberi [sumberAbsen] (callable mana yang dipanggil), [cerminAbsen] (keadaan absen dari dokumen terakhir yang
/// dibangun), dan [kendaliDiizinkan] (akses sudah terbukti). Layar memanggil [saatDetak] tiap detik, [periksaKode] setelah
/// tiap bingkai dan saat tab kembali tampil, dan memakai [keadaanSekarang] saat membangun.
mixin KendaliQrAbsen<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  // Daftar kode dari server dan catatan pengambilannya (waktu = jam server).
  KodeAbsen? kodeAbsen;
  int? _diambilMs;
  int? _bukaKeSudahDiambil;
  bool mengambilKode = false;
  int? _gagalMs;
  GalatBimbel? galatKode;

  // Aksi buka, tutup, putar ulang.
  bool sibukAksi = false;
  String? galatAksi;
  AbsenLokal? _lokal;

  Object? _penandaTerakhir;

  SumberAbsen get sumberAbsen;

  /// Keadaan absen dari dokumen yang terakhir dibangun; null bila belum ada.
  CerminAbsen? get cerminAbsen;

  /// Akses layar sudah terbukti; sebelum itu tidak ada kode yang diambil.
  bool get kendaliDiizinkan;

  /// Hal lain di layar yang ditentukan jam (tombol yang baru boleh ditekan mulai pukul tertentu, program yang berakhir), sebagai
  /// nilai yang bisa dibandingkan: layar dibangun ulang begitu nilainya berganti. Dipanggil juga dari detak, jadi memakai
  /// `ref.read`, bukan `ref.watch`.
  Object? penandaLayar(DateTime sekarang) => null;

  DateTime get sekarangServer => ref.read(jamServerProvider).sekarang();

  /// Keadaan absen yang berlaku: dokumen, kecuali hasil buka atau tutup terbaru belum sampai di stream (lihat [keadaanAbsen]).
  /// Daftar kode yang sudah habis berarti absen sudah tertutup walau dokumen belum berubah.
  ({bool terbuka, int bukaKe}) keadaan(CerminAbsen c, DateTime sekarang) {
    final k = keadaanAbsen(c, _lokal, sekarang);
    _lokal = k.lokal;
    var terbuka = k.terbuka;
    final kode = kodeAbsen;
    if (terbuka && kode != null && kode.bukaKe == k.bukaKe && kode.habis(sekarang.millisecondsSinceEpoch)) terbuka = false;
    return (terbuka: terbuka, bukaKe: k.bukaKe);
  }

  /// Semua yang tampil dan ditentukan jam. Daftar kode yang habis mengganti QR dengan kartu galat.
  Object _penanda(bool terbuka, DateTime sekarang) => (terbuka, _adaKode(kodeAbsen, sekarang), penandaLayar(sekarang));

  bool _adaKode(KodeAbsen? kode, DateTime sekarang) => kode?.pada(sekarang.millisecondsSinceEpoch) != null;

  /// Keadaan untuk dibangun sekarang; dicatat supaya [saatDetak] tahu kapan tampilan harus berpindah sendiri.
  ({bool terbuka, int bukaKe}) keadaanSekarang(CerminAbsen c) {
    final sekarang = sekarangServer;
    final k = keadaan(c, sekarang);
    _penandaTerakhir = _penanda(k.terbuka, sekarang);
    return k;
  }

  /// Batas absen untuk ditampilkan menurut [k].
  DateTime? sampaiTampil(CerminAbsen c, ({bool terbuka, int bukaKe}) k) => sampaiAbsen(c, _lokal, k.bukaKe);

  void saatDetak() {
    final c = cerminAbsen;
    if (!mounted || !kendaliDiizinkan || c == null) return;
    // Jam yang lewat tidak mengubah dokumen apa pun: tampilan harus berpindah sendiri.
    final sekarang = sekarangServer;
    if (_penanda(keadaan(c, sekarang).terbuka, sekarang) != _penandaTerakhir) setState(() {});
    periksaKode();
  }

  /// Ambil ulang daftar kode bila perlu (lihat [alasanAmbilKode]). Aman dipanggil sering-sering.
  void periksaKode({bool paksa = false}) {
    final c = cerminAbsen;
    if (!mounted || !kendaliDiizinkan || c == null || mengambilKode || sibukAksi) return;
    final sekarang = sekarangServer;
    final k = keadaan(c, sekarang);
    if (!k.terbuka) return;
    final ms = sekarang.millisecondsSinceEpoch;
    // Jeda negatif: jam perangkat dimundurkan sesudah pengambilan terakhir. Itu bukan alasan menahan, karena daftar kodenya bisa
    // tidak berlaku lagi menurut jam itu dan pengambilan berikutnya yang membetulkannya.
    bool barusan(int? sejak, int jeda) => sejak != null && ms >= sejak && ms - sejak < jeda;
    if (!paksa && barusan(_gagalMs, jedaUlangKode.inMilliseconds)) return;
    // Sesudah gagal tetap dicoba walau daftarnya masih baru (pengambilan paksa saat kembali ke tab), supaya peringatannya hilang
    // begitu sambungan pulih.
    final alasan = paksa || galatKode != null
        ? AlasanAmbilKode.usang
        : alasanAmbilKode(kode: kodeAbsen, diambilMs: _diambilMs, sekarangMs: ms, bukaKePertemuan: k.bukaKe);
    if (alasan == null) return;
    // Cegah putaran tanpa akhir bila server memberi daftar pendek atau bukaKe yang tidak menyusul.
    if (alasan == AlasanAmbilKode.bukaKeBeda && _bukaKeSudahDiambil == k.bukaKe) return;
    if ((alasan == AlasanAmbilKode.hampirHabis || alasan == AlasanAmbilKode.usang) && !paksa && barusan(_diambilMs, 3000)) return;
    unawaited(ambilKode(k.bukaKe));
  }

  Future<void> ambilKode(int bukaKe) async {
    if (mengambilKode) return;
    setState(() => mengambilKode = true);
    try {
      // Jawaban kodeAbsen membawa jam server: kalibrasi jam dari situ (tanpa panggilan tambahan). Tanpa ini perangkat yang
      // jamnya meleset atau penyelarasan awal yang gagal membuat QR memakai jendela kode yang salah sampai penyelarasan berikutnya.
      final kode = await ref.read(jamServerProvider.notifier).ukurDari(() => sumberAbsen.ambilKode(ref.read(fungsiBimbelProvider)), (k) => k.sekarangMs);
      if (!mounted) return;
      setState(() {
        kodeAbsen = kode;
        _diambilMs = sekarangServer.millisecondsSinceEpoch;
        _bukaKeSudahDiambil = bukaKe;
        galatKode = null;
        _gagalMs = null;
      });
    } on GalatBimbel catch (e) {
      if (!mounted) return;
      setState(() {
        galatKode = e;
        _gagalMs = sekarangServer.millisecondsSinceEpoch;
      });
    } finally {
      if (mounted) setState(() => mengambilKode = false);
    }
  }

  Future<void> bukaAbsen({bool rotasi = false}) async {
    setState(() {
      sibukAksi = true;
      galatAksi = null;
    });
    try {
      final h = await sumberAbsen.buka(ref.read(fungsiBimbelProvider), rotasi: rotasi);
      if (!mounted) return;
      setState(() {
        _lokal = AbsenLokal(bukaKe: h.bukaKe, terbuka: h.absenDibuka, sampai: h.absenSampai);
        // Rahasia baru: daftar lama tidak berlaku lagi.
        kodeAbsen = null;
        _gagalMs = null;
        galatKode = null;
        sibukAksi = false;
      });
      tampilkanPesan(context, rotasi ? 'Kode diputar ulang. Kode lama tidak berlaku lagi.' : 'Absen dibuka.');
      await ambilKode(h.bukaKe);
    } on GalatBimbel catch (e) {
      if (!mounted) return;
      setState(() => galatAksi = e.pesan);
      tampilkanPesan(context, e.pesan, galat: true);
    } finally {
      if (mounted && sibukAksi) setState(() => sibukAksi = false);
    }
  }

  Future<void> tutupAbsen() async {
    final ya = await konfirmasi(
      context,
      judul: 'Tutup absen?',
      isi: 'Peserta tidak bisa lagi absen sampai kamu membukanya kembali. Yang sudah absen tetap tercatat.',
      ya: 'Tutup absen',
    );
    if (!ya || !mounted) return;
    setState(() {
      sibukAksi = true;
      galatAksi = null;
    });
    try {
      final c = cerminAbsen;
      final bukaKe = c == null ? 0 : keadaan(c, sekarangServer).bukaKe;
      await sumberAbsen.tutup(ref.read(fungsiBimbelProvider));
      if (!mounted) return;
      setState(() => _lokal = AbsenLokal(bukaKe: bukaKe, terbuka: false));
      tampilkanPesan(context, 'Absen ditutup.');
    } on GalatBimbel catch (e) {
      if (!mounted) return;
      setState(() => galatAksi = e.pesan);
      tampilkanPesan(context, e.pesan, galat: true);
    } finally {
      if (mounted) setState(() => sibukAksi = false);
    }
  }

  Future<void> putarUlangKode() async {
    final ya = await konfirmasi(
      context,
      judul: 'Putar ulang kode?',
      isi: 'Kode yang sekarang tampil langsung mati. Peserta yang belum absen harus memindai kode yang baru. Yang sudah absen tidak terpengaruh. Batas waktu absen dihitung ulang dari sekarang.',
      ya: 'Putar ulang',
      bahaya: true,
    );
    if (!ya || !mounted) return;
    await bukaAbsen(rotasi: true);
  }

  /// Daftar kode dari pembukaan yang sekarang; daftar dari sebelum kode diputar ulang tidak berlaku lagi.
  KodeAbsen? _kodeSah(int bukaKe) => switch (kodeAbsen) {
    final kode? when kode.bukaKe >= bukaKe => kode,
    _ => null,
  };

  Widget _cobaLagi(int bukaKe) =>
      OutlinedButton(onPressed: mengambilKode ? null : () => unawaited(ambilKode(bukaKe)), child: const Text('Coba lagi'));

  /// Kode server yang berarti menolak: absennya sudah ditutup atau aksesnya dicabut dari perangkat lain.
  static const Set<String> _ditolak = {'failed-precondition', 'permission-denied', 'not-found', 'unauthenticated'};

  /// QR masih tampil, tetapi daftar kode yang baru gagal diambil: sebabnya, sampai kapan QR dan kodenya masih bisa dipakai (satu kode
  /// 6 digit sendiri hanya berlaku 1 sampai 2 menit), dan "Coba lagi".
  /// Null bila tidak ada yang perlu diperingatkan. Di tampilan biasa tempatnya di kartu kendali, karena di bawah kartu QR ia jatuh di
  /// luar layar laptop.
  Widget? peringatanKode(({bool terbuka, int bukaKe}) k) {
    final galat = galatKode;
    final sah = _kodeSah(k.bukaKe);
    if (!k.terbuka || galat == null || sah == null || !_adaKode(sah, sekarangServer)) return null;
    return Spanduk(
      nada: Nada.peringatan,
      umumkan: true,
      pesan: [
        'Kode baru belum bisa diambil. ${galat.pesan}',
        if (!_ditolak.contains(galat.kode)) 'QR dan kode di layar ini tetap berganti dan masih bisa dipakai sampai pukul ${formatJam(kodeBerlakuSampai(sah))}.',
        if (galat.jawabanHilang) 'Daftar hadir mungkin belum terbaru.',
      ].join(' '),
      aksi: _cobaLagi(k.bukaKe),
    );
  }

  /// Kartu kode untuk keadaan terbuka: QR dan kode selama daftarnya masih memuat kode yang berlaku, galat dengan "Coba lagi", atau
  /// memuat. [lebarKolom]: kode di samping QR (lihat [PanelKode.lebarKolom]). [denganPeringatan]: [peringatanKode] ikut di dalam
  /// kartunya (Mode layar bersama tidak punya kartu kendali).
  Widget kartuKodeTerbuka(({bool terbuka, int bukaKe}) k, double ukuranQr, {double? lebarKolom, bool denganPeringatan = false}) {
    final sah = _kodeSah(k.bukaKe);
    final galat = galatKode;
    if (sah != null && (galat == null || _adaKode(sah, sekarangServer))) {
      return PanelKode(
        programId: sumberAbsen.programId,
        pertemuanId: sumberAbsen.pertemuanId,
        kode: sah,
        ukuranQr: ukuranQr,
        lebarKolom: lebarKolom,
        peringatan: denganPeringatan ? peringatanKode(k) : null,
      );
    }
    if (galat != null) {
      return SizedBox(
        width: lebarKartuKode(ukuranQr),
        child: Spanduk(nada: Nada.bahaya, umumkan: true, pesan: 'Kode belum bisa dimuat. ${galat.pesan}', aksi: _cobaLagi(k.bukaKe)),
      );
    }
    return KartuKode(
      ukuranQr: ukuranQr,
      lebarKolom: lebarKolom,
      child: SizedBox.square(dimension: ukuranQr, child: const Memuat(pesan: 'Memuat kode...')),
    );
  }
}

/// Keadaan memuat layar penuh tanpa animasi tak berujung: gerbang awal layar QR (dokumen, program, akses) cepat, dan
/// penunjuk putar yang tak pernah berhenti menahan `pumpAndSettle` di tes rute bila data memang belum pernah datang.
class MemuatDiam extends StatelessWidget {
  const MemuatDiam(this.pesan, {super.key});

  final String pesan;

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      liveRegion: true,
      // Bisa digulir: di ponsel mendatar keterangan koneksi yang muncul belakangan tidak boleh meluap.
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.all(Jarak.s6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.hourglass_empty, size: 36, color: Warna.tinta600),
            const SizedBox(height: Jarak.s3),
            Text(pesan, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Warna.teksRedup)),
            const KeteranganLambat(),
          ],
        ),
      ),
    ),
  );
}
