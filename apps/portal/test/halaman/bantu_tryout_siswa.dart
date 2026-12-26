import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart' show KonteksSaya, fungsiBimbelProvider, konteksSayaProvider;
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/siswa/daftar_tryout.dart';
import 'package:portal/halaman/siswa/detail_ujian.dart';
import 'package:portal/halaman/siswa/pembahasan.dart';
import 'package:portal/halaman/siswa/pengerjaan.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/fungsi.dart';
import 'package:portal/layanan/repo.dart';
import 'package:portal/tema.dart' show buatTema;
import 'package:portal/util/bimbel/jam_server.dart';
import 'package:portal/util/bimbel/layar_nyala.dart';
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart' show tanyaTinggalkanPengerjaan;
import 'package:portal/widget/penjaga_tulis.dart';

import '../bimbel/bantu/fake_fungsi_bimbel.dart';
import '../bimbel/bantu/fixture_bimbel.dart' show authPalsu;
import '../bimbel/rute/bantu_rute.dart' show skalaBuilder;

// Pembantu bersama tes halaman tryout siswa: server dan dokumen pengerjaan tiruan, jam yang bisa digeser, dan halamannya.

const GalatBimbel galatJaringan = GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);

/// Callable tryout tiruan. Mencatat permintaan mulai dan kumpul, dan menolak seperti server.
class FungsiTryoutPalsu implements LayananFungsi {
  FungsiTryoutPalsu(this.data);

  DataPengerjaan data;

  /// Penolakan server atas [mulaiSubtes] dan [pembahasan]; null = berhasil.
  GalatBimbel? galat;

  /// Galat untuk [mulaiSubtes] berikutnya, satu per panggilan, sebelum [galat].
  final List<GalatBimbel> galatMulai = [];

  /// Subtesnya belum pernah dimulai: permintaan yang hanya melanjutkan ditolak.
  bool belumDimulai = false;

  /// Bila diisi, jawaban [mulaiSubtes] baru tiba sesudah ini selesai.
  Completer<void>? tahanMulai;

  /// Setiap panggilan [mulaiSubtes]: hanya melanjutkan atau tidak, dan lama jawabannya ditunggu.
  final List<({bool lanjutSaja, Duration batas})> mulai = [];

  @override
  Future<DataPengerjaan> mulaiSubtes(String ujianId, String subtesId, {bool lanjutSaja = false, Duration batas = const Duration(seconds: 60)}) async {
    mulai.add((lanjutSaja: lanjutSaja, batas: batas));
    await tahanMulai?.future;
    if (galatMulai.isNotEmpty) throw galatMulai.removeAt(0);
    if (galat case final g?) throw g;
    if (belumDimulai && lanjutSaja) throw const GalatBimbel(kode: 'failed-precondition', pesan: 'Subtes ini belum dimulai.');
    belumDimulai = false;
    return data;
  }

  @override
  Future<({List<SoalPembahasan> soal, Map<String, StimulusPeserta> stimulus})> pembahasan(String ujianId) async {
    if (galat case final g?) throw g;
    return (soal: const <SoalPembahasan>[], stimulus: const <String, StimulusPeserta>{});
  }

  /// Galat [kumpulkanSubtes]; null = berhasil.
  GalatBimbel? galatKumpul;

  /// Bila diisi, [kumpulkanSubtes] menunggu ini dulu.
  Completer<void>? tahanKumpul;

  /// Batas dan jam server bila server menilai waktunya belum habis: pengumpulan otomatis tidak menutup subtes.
  ({DateTime batas, DateTime sekarang})? belumHabis;

  /// Jumlah yang dikirim server saat hasil segera tampil; null = tidak dikirim.
  ({int benar, int jumlah, int? kosong})? hasil;

  /// Setiap panggilan [kumpulkanSubtes]: true bila karena waktu di layar habis.
  final List<bool> mintaKumpul = [];

  /// Subtes yang ditutup, menurut urutan.
  final List<String> dikumpulkan = [];

  @override
  Future<HasilKumpul> kumpulkanSubtes(String ujianId, String subtesId, {bool otomatis = false}) async {
    mintaKumpul.add(otomatis);
    await tahanKumpul?.future;
    if (galatKumpul case final g?) throw g;
    if (otomatis && belumHabis != null) return (semuaSelesai: false, benar: null, jumlah: null, kosong: null, belumHabis: belumHabis);
    dikumpulkan.add(subtesId);
    return (semuaSelesai: false, benar: hasil?.benar, jumlah: hasil?.jumlah, kosong: hasil?.kosong, belumHabis: null);
  }

  /// Bantuan admin yang diterima server: akun, subtes, dan tindakannya. Yang subtesnya ada di [tolakSubtes] ditolak.
  final List<(String, String, AksiPengerjaan)> bantuan = [];
  final Set<String> tolakSubtes = {};

  @override
  Future<({DateTime? batas, int menit})> aturPengerjaan({
    required String ujianId,
    required String uid,
    required String subtesId,
    required AksiPengerjaan aksi,
    int menit = 0,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (tolakSubtes.contains(subtesId)) throw galatJaringan;
    bantuan.add((uid, subtesId, aksi));
    return (batas: null, menit: 0);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Dokumen pengerjaan tiruan.
class RepoTryoutPalsu implements Repo {
  /// Kode galat Firestore untuk [simpanJawaban]; null = diterima.
  String? galatSimpan;
  final List<String> disimpan = [];

  /// Soal setiap panggilan [simpanJawaban], juga yang belum dijawab atau ditolak.
  final List<String> dikirim = [];

  /// Nilai yang sampai ke server, sesuai urutan.
  final List<Object?> nilai = [];

  /// Bila diisi, penyimpanan menunggu ini dulu: seperti tulisan Firestore saat luring atau koneksi lambat.
  Completer<void>? tahan;

  /// Perubahan dokumen pengerjaan dari server; null = dihapus admin.
  final StreamController<KeadaanPengerjaan?> keadaan = StreamController<KeadaanPengerjaan?>.broadcast();

  /// Catatan pengawasan yang ditulis.
  final List<({String jenis, DateTime waktu, int tercatat})> catatan = [];

  /// Bila diisi, [catatPelanggaran] menunggu ini dulu.
  Completer<void>? tahanCatatan;

  /// Keadaan pengerjaan begitu dipantau; null = server belum menjawab.
  KeadaanPengerjaan? keadaanAwal;

  /// Subtes yang pengerjaannya dipantau, menurut urutan.
  final List<String> dipantau = [];

  @override
  Stream<KeadaanPengerjaan?> pantauBatas(String ujianId, String uid, String subtesId) {
    dipantau.add(subtesId);
    return keadaanAwal == null ? keadaan.stream : Stream.value(keadaanAwal);
  }

  @override
  Future<void> simpanJawaban(String ujianId, String uid, String subtesId, String soalId, Object? jawaban) async {
    dikirim.add(soalId);
    if (galatSimpan case final kode?) throw FirebaseException(plugin: 'cloud_firestore', code: kode);
    await tahan?.future;
    disimpan.add(soalId);
    nilai.add(jawaban);
  }

  @override
  Future<void> simpanRagu(String ujianId, String uid, String subtesId, String soalId, bool ragu) async {}

  @override
  Future<void> catatPelanggaran(
    String ujianId,
    String uid,
    String subtesId,
    String jenis, {
    required DateTime waktu,
    required int tercatat,
  }) async {
    catatan.add((jenis: jenis, waktu: waktu, tercatat: tercatat));
    await tahanCatatan?.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Jam untuk tes hitung mundur. Jam server, jam perangkat, dan jam yang hanya maju berjalan bersama lewat [lewati]; jam perangkat
/// bisa digeser sendiri lewat [meleset].
class JamUji {
  DateTime server = DateTime.utc(2027, 6, 1);

  /// Jam perangkat dikurangi jam server.
  Duration meleset = Duration.zero;
  Duration _monoton = Duration.zero;

  DateTime perangkat() => server.add(meleset);
  Duration monoton() => _monoton;

  /// Biarkan [lama] berlalu detik demi detik, di semua jam dan di layar.
  Future<void> lewati(WidgetTester tester, Duration lama) async {
    const langkah = Duration(seconds: 1);
    for (var sudah = Duration.zero; sudah < lama; sudah += langkah) {
      server = server.add(langkah);
      _monoton += langkah;
      await tester.pump(langkah);
    }
  }
}

/// Soal pilihan ganda "Soal nomor [nomor]" dengan [pilihan].
SoalPeserta soalPg(int nomor, {List<String> pilihan = const ['A', 'B'], String? teks}) => SoalPeserta(
  id: 's$nomor',
  tipe: TipeSoal.pg,
  teks: teks ?? 'Soal nomor $nomor',
  opsi: [for (final k in pilihan) Opsi(k, 'Pilihan $k')],
);

/// Jawaban `mulaiSubtes` untuk subtes yang tidak diawasi. [sekarang] jam server saat dijawab; bawaannya jam perangkat.
DataPengerjaan dataPengerjaan({
  int jumlahSoal = 3,
  Duration sisa = const Duration(hours: 1),
  bool isian = false,
  List<SoalPeserta>? soal,
  Map<String, StimulusPeserta> stimulus = const {},
  Map<String, Object?> jawaban = const {},
  DateTime? sekarang,
}) {
  // Milidetik penuh, seperti jam server: sisa mikrodetiknya bisa membuat batas yang habis terbaca masih ada.
  final jam = sekarang ?? DateTime.fromMillisecondsSinceEpoch(DateTime.now().millisecondsSinceEpoch);
  return DataPengerjaan(
    status: 'baru',
    sekarang: jam,
    batas: jam.add(sisa),
    namaSubtes: 'Penalaran Umum',
    soal:
        soal ??
        [
          if (isian) const SoalPeserta(id: 'isi', tipe: TipeSoal.isian, teks: 'Soal isian', isianAngka: true),
          for (var i = 1; i <= jumlahSoal; i++) soalPg(i),
        ],
    stimulus: stimulus,
    jawaban: jawaban,
    ragu: const {},
    pengawasan: false,
  );
}

/// Jawaban `mulaiSubtes` untuk subtes yang diawasi, seperti dikirim server; [lain] menimpa kolom tingkat atas.
DataPengerjaan dataDiawasi({required int pelanggaran, int batas = 3, Map<String, Object?> lain = const {}, DateTime? sekarang}) {
  final jam = sekarang ?? DateTime.now();
  return DataPengerjaan.dariMap({
    'status': 'lanjut',
    'sekarang': jam.millisecondsSinceEpoch,
    'batas': jam.add(const Duration(hours: 1)).millisecondsSinceEpoch,
    'subtes': {'nama': 'Penalaran Umum'},
    'soal': [
      {
        'id': 's1',
        'tipe': 'pg',
        'teks': 'Soal nomor 1',
        'opsi': [
          {'id': 'a', 'teks': 'Pilihan A'},
        ],
      },
    ],
    'pelanggaran': pelanggaran,
    'pengawasan': {'aktif': true, 'batasPelanggaran': batas, 'layarPenuh': false},
    ...lain,
  });
}

final Ujian ujianContoh = Ujian(
  id: 'u1',
  judul: 'Tryout Contoh',
  terbit: true,
  buka: DateTime.utc(2027, 1, 1),
  tutup: DateTime.utc(2027, 12, 31),
  subtes: const [Subtes(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU', durasiDetik: 1200)],
  jumlahSoal: const {'pu': 3},
);

const String alamatDetail = '/ujian/u1';
const String alamatKerjakan = '/ujian/u1/kerjakan/pu';

/// Pasang halaman tryout siswa di [lokasi], dengan rute seperti di aplikasinya. Dengan [jam], semua jamnya mengikuti jam tiruan itu.
/// Tanpa [uid] tidak ada akun yang masuk; [konteks] keanggotaan programnya.
Future<GoRouter> pasangTryout(
  WidgetTester tester, {
  required String lokasi,
  FungsiTryoutPalsu? fungsi,
  RepoTryoutPalsu? repo,
  FakeFungsiBimbel? fungsiBimbel,
  JamUji? jam,
  Stream<List<Ujian>>? daftar,
  Stream<Ujian?>? ujian,
  Stream<List<Sesi>>? sesi,
  Pengguna? pengguna,
  String? uid,
  KonteksSaya? konteks,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1,
  bool tunggu = true,
  LayarNyala? layar,
}) async {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final layanan = fungsiBimbel ?? FakeFungsiBimbel();
  if (jam != null && !layanan.diprogram(Kontrak.callableWaktuServer)) {
    layanan.aturDengan(Kontrak.callableWaktuServer, (_) => {'sekarangMs': jam.server.millisecondsSinceEpoch});
  }
  final router = GoRouter(
    initialLocation: lokasi,
    routes: [
      GoRoute(path: '/ujian', builder: (context, state) => const Scaffold(body: HalamanDaftarTryout())),
      GoRoute(path: '/ujian/:id', builder: (context, state) => HalamanDetailUjian(ujianId: state.pathParameters['id']!)),
      GoRoute(
        path: '/ujian/:id/kerjakan/:subtes',
        onExit: tanyaTinggalkanPengerjaan,
        builder: (context, state) => HalamanPengerjaan(ujianId: state.pathParameters['id']!, subtesId: state.pathParameters['subtes']!),
      ),
      GoRoute(path: '/ujian/:id/pembahasan', builder: (context, state) => HalamanPembahasan(ujianId: state.pathParameters['id']!)),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        authPalsu(uid),
        penggunaProvider.overrideWith((ref) => Stream.value(pengguna)),
        sesiSayaProvider.overrideWith((ref) => sesi ?? Stream.value(const <Sesi>[])),
        konteksSayaProvider.overrideWithValue(AsyncData<KonteksSaya?>(konteks)),
        detakProvider.overrideWith((ref) => Stream.value(DateTime.utc(2027, 6, 1))),
        ujianTerbitProvider.overrideWith((ref) => daftar ?? Stream.value(const <Ujian>[])),
        ujianProvider.overrideWith((ref, id) => ujian ?? Stream.value(ujianContoh)),
        fungsiProvider.overrideWithValue(fungsi ?? FungsiTryoutPalsu(dataPengerjaan())),
        repoProvider.overrideWithValue(repo ?? RepoTryoutPalsu()),
        fungsiBimbelProvider.overrideWithValue(layanan),
        if (jam != null) jamPerangkatProvider.overrideWithValue(jam.perangkat),
        if (jam != null) jamMonotonProvider.overrideWithValue(jam.monoton),
        if (layar != null) layarNyalaProvider.overrideWithValue(layar),
      ],
      child: MaterialApp.router(
        theme: buatTema(),
        routerConfig: router,
        builder: (context, child) => PenjagaTulis(child: skalaBuilder(skala)(context, child)),
      ),
    ),
  );
  // Lingkaran memuat tidak pernah berhenti berputar.
  await (tunggu ? tester.pumpAndSettle() : tester.pump());
  return router;
}

/// Tekan Mulai di halaman tryout, lalu jawab dialognya.
Future<void> tekanMulai(WidgetTester tester, {String jawab = 'Mulai', bool tunggu = true}) async {
  await tester.tap(find.widgetWithText(FilledButton, 'Mulai'));
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text(jawab)));
  await (tunggu ? tester.pumpAndSettle() : tester.pump());
}

/// Tekan Kumpulkan di daftar soal layar lebar dan setujui dialognya, tanpa menunggu hasilnya.
Future<void> tekanKumpulkan(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('kumpulkan-dari-daftar')));
  await tester.pumpAndSettle();
  await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Kumpulkan')));
  await tester.pump();
}
