import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart';
import 'package:portal/data/model.dart' show Json, Pengguna, Peran;
import 'package:portal/data/providers.dart' show penggunaProvider;
import 'package:portal/halaman/bimbel/tentor/beranda_tentor.dart';
import 'package:portal/halaman/bimbel/tentor/halaman_kelola_materi.dart';
import 'package:portal/halaman/bimbel/tentor/providers_tentor.dart';
import 'package:portal/layanan/bimbel/tulis_materi.dart';
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart';
import 'package:portal/widget/bimbel/bersama/provider_bersama.dart' as bersama show pembukaTautanProvider;

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';

// Pembantu bersama tes layar tentor: penyimpan materi palsu, data dasbor, dan aplikasi kecil dengan router.

const List<(double, double)> ukuranLayar = [(360, 640), (390, 844), (768, 1024), (1280, 800)];
const List<double> skalaTeks = [1.0, 2.0];

/// Jam server tetap di tengah fase 1.
final DateTime sekarangUji = DateTime.utc(2027, 3, 5, 5);

Future<void> siapkanLokal() => initializeDateFormatting('id_ID');

void aturLayar(WidgetTester tester, double lebar, double tinggi) {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Penyimpan materi palsu: menyimpan dokumen dan berkas di memori, mencatat panggilan, dan menyiarkan perubahan ke
/// [FakeRepoBimbel] supaya layar ikut berubah. Galat dan balapan bisa diprogram.
class PenyimpanPalsu implements PenyimpanMateri {
  PenyimpanPalsu({this.repo, this.pidUjian = idProgramContoh});

  final FakeRepoBimbel? repo;
  final String pidUjian;

  final Map<String, Json> dokumen = {};
  final Map<String, Uint8List> berkas = {};
  final Map<String, ({String tipe, String uid})> metaBerkas = {};
  final List<String> log = [];

  /// Nomor id yang saat `buat` pertama kali dipanggil sudah keburu dipakai orang lain (dokumen lain muncul, tulisan ditolak).
  final Set<String> bentrokId = {};
  Object? galatBuat;
  Object? galatPerbarui;
  Object? galatHapusDokumen;
  Object? galatHapusBerkas;
  Object? galatUnggah;
  Object? galatUrl;

  /// Bila diisi, unggahan menunggu sampai selesai (atau dibatalkan lewat token).
  Completer<void>? tahanUnggah;

  /// Bila diisi, penghapusan berkas menunggu sampai selesai (koneksi yang terputus tanpa galat).
  Completer<void>? tahanHapusBerkas;

  /// Pelapor kemajuan unggahan yang sedang ditahan.
  void Function(double)? kemajuanUnggah;

  /// Daftar id yang dicoba di `buat`, berurutan.
  final List<String> percobaanBuat = [];

  static String _kunci(String pid, String id) => '$pid/$id';

  static Object _tolak() => FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied');

  Json _salinan(Json data) => {
    for (final e in data.entries) e.key: e.value is FieldValue ? Timestamp.fromDate(sekarangUji) : e.value,
  };

  void _siarkan(String pid, String pertemuanId) {
    final r = repo;
    if (r == null) return;
    final daftar = [
      for (final e in dokumen.entries)
        if (e.key.startsWith('$pid/') && e.value['pertemuanId'] == pertemuanId) Materi.dariMap(e.key.substring(pid.length + 1), e.value),
    ];
    r.isiMateri(pid, pertemuanId, daftar);
  }

  /// Pasang dokumen yang sudah ada (mis. milik tentor lain) tanpa melalui `buat`.
  void pasang(String pid, String id, Json data) {
    dokumen[_kunci(pid, id)] = _salinan(data);
    _siarkan(pid, data['pertemuanId'] as String);
  }

  @override
  Future<void> buat(String pid, String id, Json data) async {
    log.add('buat:$id');
    percobaanBuat.add(id);
    final g = galatBuat;
    if (g != null) throw g;
    if (bentrokId.remove(id)) {
      dokumen[_kunci(pid, id)] = _salinan({
        'pertemuanId': data['pertemuanId'],
        'jenis': 'catatan',
        'judul': 'Materi tentor lain',
        'teks': 'Isi.',
        'penulisUid': 'uid-tentor-lain',
        'dibuat': Timestamp.fromDate(sekarangUji),
        'diperbarui': Timestamp.fromDate(sekarangUji),
      });
      _siarkan(pid, data['pertemuanId'] as String);
      throw _tolak();
    }
    if (dokumen.containsKey(_kunci(pid, id))) throw _tolak();
    dokumen[_kunci(pid, id)] = _salinan(data);
    _siarkan(pid, data['pertemuanId'] as String);
  }

  @override
  Future<void> perbarui(String pid, String id, Json data) async {
    log.add('perbarui:$id');
    final g = galatPerbarui;
    if (g != null) throw g;
    final ada = dokumen[_kunci(pid, id)];
    if (ada == null) throw FirebaseException(plugin: 'cloud_firestore', code: 'not-found');
    dokumen[_kunci(pid, id)] = {...ada, ..._salinan(data)};
    _siarkan(pid, ada['pertemuanId'] as String);
  }

  @override
  Future<void> hapusDokumen(String pid, String id) async {
    log.add('hapusDokumen:$id');
    final g = galatHapusDokumen;
    if (g != null) throw g;
    final ada = dokumen.remove(_kunci(pid, id));
    if (ada != null) _siarkan(pid, ada['pertemuanId'] as String);
  }

  @override
  Future<Materi?> ambil(String pid, String id) async {
    final d = dokumen[_kunci(pid, id)];
    return d == null ? null : Materi.dariMap(id, d);
  }

  @override
  Future<void> unggah(String path, Uint8List data, {required String tipe, required String uid, void Function(double)? kemajuan, TokenBatal? batal}) async {
    log.add('unggah:$path');
    final g = galatUnggah;
    if (g != null) throw g;
    final tahan = tahanUnggah;
    if (tahan != null) {
      batal?.pasang(() {
        if (!tahan.isCompleted) tahan.completeError(FirebaseException(plugin: 'firebase_storage', code: 'canceled'));
      });
      kemajuanUnggah = kemajuan;
      kemajuan?.call(0.4);
      await tahan.future;
    }
    kemajuan?.call(1);
    berkas[path] = data;
    metaBerkas[path] = (tipe: tipe, uid: uid);
  }

  @override
  Future<void> hapusBerkas(String path) async {
    log.add('hapusBerkas:$path');
    if (tahanHapusBerkas case final t?) await t.future;
    final g = galatHapusBerkas;
    if (g != null) throw g;
    berkas.remove(path);
    metaBerkas.remove(path);
  }

  @override
  Future<String> urlUnduh(String path) async {
    log.add('url:$path');
    final g = galatUrl;
    if (g != null) throw g;
    return 'https://firebasestorage.googleapis.com/v0/b/proyek-uji/o/${Uri.encodeComponent(path)}?alt=media&token=abc';
  }
}

/// Materi contoh yang bisa diatur.
Materi materiUji({
  required int n,
  String pertemuanId = 'A_pk_1',
  JenisMateri jenis = JenisMateri.tautan,
  String judul = 'Materi contoh',
  String? penulis = uidTentorContoh,
  String url = 'https://contoh.id/materi',
  String teks = 'Isi catatan.',
  DateTime? dibuat,
}) => Materi(
  id: Materi.buatId(pertemuanId, n),
  pertemuanId: pertemuanId,
  jenis: jenis,
  judul: judul,
  url: jenis == JenisMateri.tautan ? url : '',
  path: jenis == JenisMateri.berkas ? 'materi/$idProgramContoh/$pertemuanId/${pertemuanId}_$n.pdf' : '',
  nama: jenis == JenisMateri.berkas ? 'modul.pdf' : '',
  tipe: jenis == JenisMateri.berkas ? 'application/pdf' : '',
  ukuran: jenis == JenisMateri.berkas ? 2 * 1024 * 1024 : 0,
  teks: jenis == JenisMateri.catatan ? teks : '',
  penulisUid: penulis,
  dibuat: dibuat ?? DateTime.utc(2027, 3, 1, n),
  diperbarui: dibuat ?? DateTime.utc(2027, 3, 1, n),
);

Slot slotUji({String kelas = 'A', String mapel = 'pk', List<Orang>? tentor, List<Orang>? fasilitator}) => Slot(
  id: Slot.buatId(kelas, mapel),
  kelas: kelas,
  mapel: mapel,
  tentor: tentor ?? const [Orang(uid: uidTentorContoh, nama: 'Budi Contoh')],
  fasilitator: fasilitator ?? const [Orang(uid: uidFasilitatorContoh, nama: 'Dewi Contoh')],
  tentorUid: [for (final o in tentor ?? const [Orang(uid: uidTentorContoh, nama: 'Budi Contoh')]) o.uid],
  fasilitatorUid: [for (final o in fasilitator ?? const [Orang(uid: uidFasilitatorContoh, nama: 'Dewi Contoh')]) o.uid],
);

Pertemuan pertemuanUji(String kelas, String mapel, int fase, {DateTime? mulai, String rekaman = '', DateTime? absenSampai, List<GeserJadwal> riwayat = const []}) => Pertemuan(
  id: Pertemuan.buatId(kelas, mapel, fase),
  kelas: kelas,
  mapel: mapel,
  fase: fase,
  mulai: mulai,
  selesai: mulai?.add(const Duration(hours: 2)),
  linkRekaman: rekaman,
  absenDibuka: absenSampai != null,
  absenSampai: absenSampai,
  riwayatJadwal: riwayat,
);

/// Program contoh (terbit) dengan [timpa] pada kolom tingkat atas.
ProgramBimbel programUji({Map<String, Object?> timpa = const {}}) {
  final k = kasusSah('program').first;
  return ProgramBimbel.dariMap(k.id, {...k.data, ...timpa});
}

ProgramBimbel programSelesaiUji() => programUji(timpa: {'status': 'selesai'});

/// Isi repo palsu: keanggotaan tentor, program, slot A_pk (dan B_pm bila [duaSlot]), dan pertemuan.
/// Pertemuan A_pk_1 sudah mulai (ada rekaman), A_pk_2 terjadwal ke depan, A_pk_3 belum dijadwalkan; B_pm_1 belum dibuat.
void isiDasbor(FakeRepoBimbel repo, {ProgramBimbel? program, bool duaSlot = false, List<Slot>? slot, List<Pertemuan>? pertemuan}) {
  final p = program ?? programUji();
  repo.isiKeanggotaan(uidTentorContoh, keanggotaanTentorContoh());
  repo.isiProgram(p.id, p);
  repo.isiSlot(p.id, slot ?? [slotUji(), if (duaSlot) slotUji(kelas: 'B', mapel: 'pm')]);
  repo.isiPertemuan(
    p.id,
    pertemuan ??
        [
          pertemuanUji('A', 'pk', 1, mulai: DateTime.utc(2027, 3, 2, 2), rekaman: 'https://youtu.be/abc'),
          pertemuanUji('A', 'pk', 2, mulai: DateTime.utc(2027, 3, 16, 2)),
          pertemuanUji('A', 'pk', 3),
          if (duaSlot) pertemuanUji('B', 'pm', 2, mulai: DateTime.utc(2027, 3, 17, 2)),
        ],
  );
}

/// Pasang [daftar] sebagai materi yang sudah ada (di penyimpan dan, lewat siaran, di repo palsu).
void isiMateriAwal(PenyimpanPalsu penyimpan, List<Materi> daftar, {String pid = idProgramContoh}) {
  for (final m in daftar) {
    penyimpan.pasang(pid, m.id, {
      ...m.keMap(),
      'penulisUid': m.penulisUid,
      'dibuat': Timestamp.fromDate(m.dibuat ?? sekarangUji),
      'diperbarui': Timestamp.fromDate(m.diperbarui ?? sekarangUji),
    });
  }
}

/// Isi aliran materi semua pertemuan A_pk_1..3 dan B_pm_1..3 dengan daftar kosong (yang belum diisi tetap memuat).
void isiMateriKosong(FakeRepoBimbel repo, {String pid = idProgramContoh}) {
  for (final id in ['A_pk_1', 'A_pk_2', 'A_pk_3', 'B_pm_1', 'B_pm_2', 'B_pm_3']) {
    repo.isiMateri(pid, id, const []);
  }
}

KonteksSaya konteksUji({ProgramBimbel? program}) => KonteksSaya(keanggotaan: keanggotaanTentorContoh(), program: program ?? programUji());

/// Pembuka tautan palsu yang mencatat alamat.
class PembukaPalsu {
  final List<Uri> dibuka = [];

  Future<bool> panggil(Uri u) async {
    dibuka.add(u);
    return true;
  }
}

/// Aplikasi kecil dengan router: `/beranda` (BerandaTentor), Kelola materi di alamat aslinya, serta halaman pertemuan,
/// `/soal-saya`, dan `/konsultasi` palsu.
GoRouter routerTentor({required KonteksSaya konteks}) => GoRouter(
  initialLocation: '/beranda',
  routes: [
    GoRoute(path: '/beranda', builder: (context, state) => Scaffold(body: BerandaTentor(konteks: konteks))),
    GoRoute(path: '/soal-saya', builder: (context, state) => const Scaffold(body: Text('Halaman soal saya'))),
    GoRoute(path: '/konsultasi', builder: (context, state) => const Scaffold(body: Text('Halaman konsultasi'))),
    GoRoute(
      path: '/pertemuan/:programId/:id',
      builder: (context, state) => const Scaffold(body: Text('Halaman pertemuan')),
      routes: [
        GoRoute(
          path: 'materi',
          onExit: tanyaBuangSuntingan,
          builder: (context, state) => HalamanMateriPertemuan(programId: state.pathParameters['programId']!, pertemuanId: state.pathParameters['id']!),
        ),
      ],
    ),
  ],
);

/// Pasang beranda tentor. Mengembalikan router. [tulis] bawaan: [TulisMateriNyata] di atas [penyimpan] (atau penyimpan baru).
/// [uid] dan [admin] = akun yang masuk.
Future<GoRouter> pasangBeranda(
  WidgetTester tester, {
  required FakeRepoBimbel repo,
  KonteksSaya? konteks,
  TulisMateri? tulis,
  PenyimpanPalsu? penyimpan,
  PembukaPalsu? pembuka,
  PemilihBerkas? pemilih,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
  String uid = uidTentorContoh,
  bool admin = false,
  DateTime? sekarang,
}) async {
  aturLayar(tester, lebar, tinggi);
  final router = routerTentor(konteks: konteks ?? konteksUji());
  addTearDown(router.dispose);
  addTearDown(repo.tutup);
  final sim = penyimpan ?? PenyimpanPalsu(repo: repo);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uid, sekarang: sekarang ?? sekarangUji),
        penggunaProvider.overrideWith(
          (ref) => Stream.value(Pengguna(uid: uid, nama: 'Budi Contoh', email: 'budi@contoh.id', peran: admin ? Peran.admin : Peran.siswa)),
        ),
        tulisMateriProvider.overrideWithValue(tulis ?? TulisMateriNyata(sim)),
        if (pembuka != null) pembukaTautanProvider.overrideWithValue(pembuka.panggil),
        // Tombol Meet memakai pembuka bersama.
        if (pembuka != null) bersama.pembukaTautanProvider.overrideWithValue((url) => pembuka.panggil(Uri.parse(url))),
        if (pemilih != null) pemilihBerkasProvider.overrideWithValue(pemilih),
      ],
      child: MaterialApp.router(
        theme: temaUji,
        routerConfig: router,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      ),
    ),
  );
  if (tunggu) {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }
  return router;
}

/// Gulir [finder] ke dalam tampilan lalu sentuh.
Future<void> sentuh(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// Beri waktu animasi dan Future selesai.
Future<void> tunggu(WidgetTester tester, [int kali = 3]) async {
  for (var i = 0; i < kali; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
