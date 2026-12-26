import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart' show penggunaProvider;
import 'package:portal/widget/bimbel/bersama/provider_bersama.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';

// Pembantu bersama tes layar bersama (jadwal, perpustakaan, pertemuan, peringkat): data uji, repo pengintai, dan pemasang
// aplikasi kecil dengan router, akun palsu, jam palsu, dan pembuka tautan palsu.

/// Empat ukuran layar wajib (lebar, tinggi) dan dua skala teks.
const List<(double, double)> ukuranLayar = [(360, 640), (390, 844), (768, 1024), (1280, 800)];
const List<double> skalaTeks = [1.0, 2.0];

Future<void> siapkanLokal() => initializeDateFormatting('id_ID');

/// Tengah fase 2 (12.00 WIB), sebelum `berakhir` 2027-04-26.
final DateTime waktuAktif = DateTime.utc(2027, 3, 15, 5);

void aturLayar(WidgetTester tester, double lebar, double tinggi) {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Repo palsu yang mencatat kueri apa yang benar-benar dibaca layar.
class RepoPengintai extends FakeRepoBimbel {
  final List<String> materiDibaca = [];
  final List<String> absenPertemuanDibaca = [];
  final List<String?> peringkatDibaca = [];

  /// Yang dipantau untuk tautan Meet: id program untuk daftarnya, id pertemuan untuk satu dokumen.
  final List<String> meetDibaca = [];

  /// Bila diisi, `ambilPeringkat` berikutnya menunggu penyelesaiannya (sekali pakai).
  Completer<List<Skor>>? tahanPeringkat;

  /// Bila true, stream pertemuan atau absen pertemuan tidak pernah mengeluarkan data (keadaan memuat).
  bool tahanPertemuan = false;
  bool tahanAbsenPertemuan = false;
  bool tahanAbstrakSaya = false;

  @override
  Stream<List<Abstrak>> pantauAbstrakSaya(String pid, String uid) => tahanAbstrakSaya ? StreamController<List<Abstrak>>().stream : super.pantauAbstrakSaya(pid, uid);

  @override
  Stream<List<Pertemuan>> pantauPertemuan(String pid) => tahanPertemuan ? StreamController<List<Pertemuan>>().stream : super.pantauPertemuan(pid);

  @override
  Stream<List<Meet>> pantauMeet(String pid) {
    meetDibaca.add(pid);
    return super.pantauMeet(pid);
  }

  @override
  Stream<Meet?> pantauMeetPertemuan(String pid, String pertemuanId) {
    meetDibaca.add(pertemuanId);
    return super.pantauMeetPertemuan(pid, pertemuanId);
  }

  @override
  Stream<List<Materi>> pantauMateri(String pid, String pertemuanId) {
    materiDibaca.add(pertemuanId);
    return super.pantauMateri(pid, pertemuanId);
  }

  @override
  Stream<List<Absen>> pantauAbsenPertemuan(String pid, String pertemuanId) {
    absenPertemuanDibaca.add(pertemuanId);
    if (tahanAbsenPertemuan) return StreamController<List<Absen>>().stream;
    return super.pantauAbsenPertemuan(pid, pertemuanId);
  }

  @override
  Future<List<Skor>> ambilPeringkat(String pid, {String? kelas}) {
    peringkatDibaca.add(kelas);
    final t = tahanPeringkat;
    if (t != null) {
      tahanPeringkat = null;
      return t.future;
    }
    return super.ambilPeringkat(pid, kelas: kelas);
  }
}

/// Program uji: dua kelas (A, B), dua mapel (pu, pk), dua fase. Terbit, berakhir 26 April 2027. [konsultasi] membuka
/// Konsultasi Jurusan; [jenis] seminar untuk menguji layar yang hanya untuk bimbel.
ProgramBimbel programUji({
  List<String> kelas = const ['A', 'B'],
  StatusProgram status = StatusProgram.terbit,
  TampilNama tampilNama = TampilNama.singkat,
  PengaturanPoin poin = const PengaturanPoin(),
  DateTime? berakhir,
  List<Mapel>? mapel,
  bool konsultasi = false,
  JenisProgram jenis = JenisProgram.bimbel,
}) => ProgramBimbel(
  id: idProgramContoh,
  jenis: jenis,
  konsultasi: konsultasi,
  judul: 'Bimbel UTBK Uji',
  status: status,
  kelas: kelas,
  mapel:
      mapel ??
      const [
        Mapel(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU'),
        Mapel(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK'),
      ],
  fase: const [
    Fase(no: 1, nama: 'Fase 1', mulai: '2027-03-01', selesai: '2027-03-14'),
    Fase(no: 2, nama: 'Fase 2', mulai: '2027-03-15', selesai: '2027-03-28'),
  ],
  berakhir: berakhir ?? DateTime.utc(2027, 4, 26),
  tampilNama: tampilNama,
  poin: poin,
);

const String rekamanYoutube = 'https://youtu.be/abc123';
const String rekamanDrive = 'https://drive.google.com/file/d/xyz';
const String tautanMeet = 'https://meet.google.com/abc-defg-hij';

Pertemuan pertemuanUji(
  String kelas,
  String mapel,
  int fase, {
  DateTime? mulai,
  DateTime? selesai,
  String rekaman = '',
  String catatan = '',
  String? judul,
  bool absenDibuka = false,
  DateTime? absenSampai,
}) => Pertemuan(
  id: Pertemuan.buatId(kelas, mapel, fase),
  kelas: kelas,
  mapel: mapel,
  fase: fase,
  judul: judul ?? 'Sesi ${mapel.toUpperCase()} $kelas fase $fase',
  mulai: mulai,
  selesai: selesai,
  linkRekaman: rekaman,
  catatan: catatan,
  absenDibuka: absenDibuka,
  absenSampai: absenSampai,
  bukaKe: absenDibuka ? 1 : 0,
);

/// Delapan pertemuan yang mencakup semua status pada [waktuAktif] (12.00 WIB, 15 Maret 2027):
/// A_pu_1 selesai dengan rekaman YouTube; B_pu_1 selesai tanpa rekaman; A_pk_1 belum dijadwalkan;
/// B_pk_1 selesai dengan rekaman Drive; A_pu_2 terjadwal 12.30; B_pu_2 berlangsung; A_pk_2 terjadwal besok;
/// B_pk_2 absen terbuka.
List<Pertemuan> pertemuanLengkap() => [
  pertemuanUji('A', 'pu', 1, mulai: DateTime.utc(2027, 3, 2, 3), selesai: DateTime.utc(2027, 3, 2, 4, 30), rekaman: rekamanYoutube),
  pertemuanUji('B', 'pu', 1, mulai: DateTime.utc(2027, 3, 3, 3), selesai: DateTime.utc(2027, 3, 3, 4, 30)),
  pertemuanUji('A', 'pk', 1),
  pertemuanUji('B', 'pk', 1, mulai: DateTime.utc(2027, 3, 4, 3), selesai: DateTime.utc(2027, 3, 4, 4, 30), rekaman: rekamanDrive),
  pertemuanUji('A', 'pu', 2, mulai: DateTime.utc(2027, 3, 15, 5, 30), selesai: DateTime.utc(2027, 3, 15, 7)),
  pertemuanUji('B', 'pu', 2, mulai: DateTime.utc(2027, 3, 15, 4), selesai: DateTime.utc(2027, 3, 15, 6)),
  pertemuanUji('A', 'pk', 2, mulai: DateTime.utc(2027, 3, 16, 3), selesai: DateTime.utc(2027, 3, 16, 4, 30)),
  pertemuanUji(
    'B',
    'pk',
    2,
    mulai: DateTime.utc(2027, 3, 15, 3),
    selesai: DateTime.utc(2027, 3, 15, 4, 30),
    absenDibuka: true,
    absenSampai: DateTime.utc(2027, 3, 15, 6),
  ),
];

Keanggotaan anggotaUji(PeranProgram peran, {String? kelas, bool tanpaKelas = false, String uid = uidPesertaContoh, bool diterima = true}) => Keanggotaan(
  uid: uid,
  programId: idProgramContoh,
  peran: peran,
  status: diterima ? StatusPendaftar.diterima : StatusPendaftar.menunggu,
  kelas: peran == PeranProgram.peserta && !tanpaKelas ? (kelas ?? 'A') : null,
  nama: 'Rani Contoh Lengkap',
);

Slot slotUji(String kelas, String mapel, {List<String> tentor = const [], List<String> fasilitator = const []}) => Slot(
  id: Slot.buatId(kelas, mapel),
  kelas: kelas,
  mapel: mapel,
  tentor: [for (final u in tentor) Orang(uid: u, nama: 'Tentor $u')],
  fasilitator: [for (final u in fasilitator) Orang(uid: u, nama: 'Fasilitator $u')],
  tentorUid: tentor,
  fasilitatorUid: fasilitator,
);

Skor skorUji(String uid, String nama, int poin, {String? kelas = 'A', int hadir = 1}) => Skor(uid: uid, nama: nama, kelas: kelas, poin: poin, hadir: hadir);

Absen absenUji(String pertemuanId, String uid, {String kelasAsal = 'A', bool lintas = false, DateTime? waktu, int bonus = 0}) {
  final u = Pertemuan.uraiId(pertemuanId)!;
  return Absen(
    id: Absen.buatId(pertemuanId, uid),
    uid: uid,
    programId: idProgramContoh,
    pertemuanId: pertemuanId,
    mapel: u.mapel,
    fase: u.fase,
    kelasAsal: kelasAsal,
    kelasPertemuan: u.kelas,
    lintasKelas: lintas,
    waktu: waktu ?? DateTime.utc(2027, 3, 2, 3, 10),
    poinDasar: 10,
    poinBonus: bonus,
  );
}

Materi materiUji(
  String pertemuanId,
  int n,
  JenisMateri jenis, {
  String judul = 'Materi',
  String url = '',
  String path = '',
  String nama = '',
  int ukuran = 0,
  String teks = '',
}) => Materi(id: Materi.buatId(pertemuanId, n), pertemuanId: pertemuanId, jenis: jenis, judul: judul, url: url, path: path, nama: nama, ukuran: ukuran, teks: teks);

/// Hasil pemasangan: repo, fungsi, daftar tautan yang dibuka, daftar jalur Storage yang diminta, dan router.
class Lingkungan {
  Lingkungan({required this.repo, required this.fungsi, required this.dibuka, required this.diminta, required this.router});

  final RepoPengintai repo;
  final FakeFungsiBimbel fungsi;
  final List<String> dibuka;
  final List<String> diminta;
  final GoRouter router;

  String get lokasi => router.routerDelegate.currentConfiguration.last.matchedLocation;
}

/// Tombol (apa pun jenisnya) yang bertuliskan [teks].
Finder tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

Future<Lingkungan> _pasang(
  WidgetTester tester, {
  required GoRouter router,
  required RepoPengintai repo,
  required FakeFungsiBimbel fungsi,
  required String uid,
  required bool admin,
  DateTime? sekarang,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
  Future<String> Function(String path)? urlUnduh,
  List<Pendaftar> pendaftaranKabar = const [],
  List<Override> overrideLain = const [],
}) async {
  final dibuka = <String>[];
  final diminta = <String>[];
  final ling = Lingkungan(repo: repo, fungsi: fungsi, dibuka: dibuka, diminta: diminta, router: router);
  aturLayar(tester, lebar, tinggi);
  addTearDown(ling.router.dispose);
  addTearDown(repo.tutup);
  final List<Override> overrides = [
    ...overrideBimbel(repo: repo, fungsi: fungsi, uid: uid, sekarang: sekarang ?? waktuAktif, pendaftaranKabar: pendaftaranKabar),
    penggunaProvider.overrideWith((ref) => Stream<Pengguna?>.value(Pengguna(uid: uid, nama: 'Rani Contoh', email: 'rani@contoh.id', peran: admin ? Peran.admin : Peran.siswa))),
    pembukaTautanProvider.overrideWithValue((url) async {
      dibuka.add(url);
      return true;
    }),
    urlUnduhMateriProvider.overrideWithValue((path) {
      diminta.add(path);
      return urlUnduh != null ? urlUnduh(path) : Future.value('https://berkas.contoh.id/unduh?p=${Uri.encodeComponent(path)}');
    }),
    ...overrideLain,
  ];
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MaterialApp.router(
        theme: temaUji,
        routerConfig: ling.router,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      ),
    ),
  );
  if (tunggu) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return ling;
}

/// Isi repo: keanggotaan akun, program, dan (bila diberikan) pertemuan, meet, slot.
void isiRepo(
  RepoPengintai repo, {
  required String uid,
  Keanggotaan? anggota,
  bool admin = false,
  ProgramBimbel? program,
  bool programKosong = false,
  List<Pertemuan>? pertemuan,
  List<Meet>? meet,
  List<Slot>? slot,
}) {
  final p = programKosong ? null : (program ?? programUji());
  repo.isiKeanggotaan(uid, anggota);
  if (anggota != null) repo.isiProgram(anggota.programId, p);
  if (anggota == null && admin) {
    repo.isiProgramAdmin([?p]);
    repo.isiProgram(idProgramContoh, p);
  }
  if (pertemuan != null) repo.isiPertemuan(idProgramContoh, pertemuan);
  if (meet != null) repo.isiMeet(idProgramContoh, meet);
  if (slot != null) repo.isiSlot(idProgramContoh, slot);
}

/// Pasang halaman cangkang anggota ([halaman] dibungkus Scaffold) di rute `/uji`. Rute lain berupa halaman palsu:
/// `/pertemuan/:programId/:id` (teks "detail {id}"), `.../qr` ("qr {id}"), `/jadwal`, `/daftar`, `/beranda`.
Future<Lingkungan> pasangHalaman(
  WidgetTester tester,
  Widget halaman, {
  Keanggotaan? anggota,
  bool admin = false,
  ProgramBimbel? program,
  bool programKosong = false,
  List<Pertemuan>? pertemuan,
  List<Meet>? meet,
  List<Slot>? slot,
  RepoPengintai? repoLain,
  FakeFungsiBimbel? fungsi,
  DateTime? sekarang,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
  Future<String> Function(String path)? urlUnduh,
  void Function(RepoPengintai repo)? siapkan,
  List<Pendaftar> pendaftaranKabar = const [],
}) {
  final uid = anggota?.uid ?? (admin ? uidAdminContoh : uidPesertaContoh);
  final repo = repoLain ?? RepoPengintai();
  isiRepo(repo, uid: uid, anggota: anggota, admin: admin, program: program, programKosong: programKosong, pertemuan: pertemuan, meet: meet, slot: slot);
  siapkan?.call(repo);
  return _pasang(
    tester,
    pendaftaranKabar: pendaftaranKabar,
    router: GoRouter(
      initialLocation: '/uji',
      routes: [
        GoRoute(path: '/uji', builder: (context, state) => Scaffold(body: halaman)),
        ..._rutePalsu(),
      ],
    ),
    repo: repo,
    fungsi: fungsi ?? FakeFungsiBimbel(),
    uid: uid,
    admin: admin,
    sekarang: sekarang,
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
    tunggu: tunggu,
    urlUnduh: urlUnduh,
  );
}

List<RouteBase> _rutePalsu() => [
  GoRoute(
    path: '/pertemuan/:programId/:id',
    builder: (context, state) => Scaffold(appBar: AppBar(leading: const BackButton()), body: Text('detail ${state.pathParameters['id']}')),
    routes: [GoRoute(path: 'qr', builder: (context, state) => Scaffold(appBar: AppBar(leading: const BackButton()), body: Text('qr ${state.pathParameters['id']}')))],
  ),
  GoRoute(path: '/program/:id', builder: (context, state) => Scaffold(body: Text('program ${state.pathParameters['id']}'))),
  for (final p in ['/jadwal', '/daftar', '/beranda']) GoRoute(path: p, builder: (context, state) => Scaffold(body: Text('tujuan $p'))),
];

/// Pasang `HalamanPertemuan` asli di `/pertemuan/{programId}/{pertemuanId}` lewat [bangun].
Future<Lingkungan> pasangPertemuan(
  WidgetTester tester,
  Widget Function(String programId, String pertemuanId) bangun, {
  String pertemuanId = 'A_pu_1',
  Keanggotaan? anggota,
  bool admin = false,
  ProgramBimbel? program,
  bool programKosong = false,
  List<Pertemuan>? pertemuan,
  List<Slot>? slot,
  RepoPengintai? repoLain,
  FakeFungsiBimbel? fungsi,
  DateTime? sekarang,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
  Future<String> Function(String path)? urlUnduh,
  void Function(RepoPengintai repo)? siapkan,
  List<Override> overrideLain = const [],
}) {
  final uid = anggota?.uid ?? (admin ? uidAdminContoh : uidPesertaContoh);
  final repo = repoLain ?? RepoPengintai();
  isiRepo(repo, uid: uid, anggota: anggota, admin: admin, program: program, programKosong: programKosong, pertemuan: pertemuan ?? pertemuanLengkap(), slot: slot);
  siapkan?.call(repo);
  return _pasang(
    tester,
    router: GoRouter(
      initialLocation: '/pertemuan/$idProgramContoh/$pertemuanId',
      routes: [
        GoRoute(path: '/beranda', builder: (context, state) => const Scaffold(body: Text('tujuan beranda'))),
        GoRoute(
          path: '/pertemuan/:programId/:id',
          builder: (context, state) => bangun(state.pathParameters['programId']!, state.pathParameters['id']!),
          routes: [
            for (final r in ['qr', 'materi'])
              GoRoute(path: r, builder: (context, state) => Scaffold(appBar: AppBar(leading: const BackButton()), body: Text('$r ${state.pathParameters['id']}'))),
          ],
        ),
        GoRoute(path: '/jadwal', builder: (context, state) => const Scaffold(body: Text('tujuan /jadwal'))),
        GoRoute(path: '/absen', builder: (context, state) => Scaffold(body: Text('tujuan absen ${state.uri.query}'))),
      ],
    ),
    repo: repo,
    fungsi: fungsi ?? FakeFungsiBimbel(),
    uid: uid,
    admin: admin,
    sekarang: sekarang,
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
    tunggu: tunggu,
    urlUnduh: urlUnduh,
    overrideLain: overrideLain,
  );
}

/// Pengisi repo untuk layar pertemuan: semua sumber yang dibaca layar diisi (kosong bila tidak diberikan) supaya tidak ada
/// indikator memuat yang berputar tanpa henti. Dipakai sebagai `siapkan`.
void Function(RepoPengintai) isiDasarPertemuan(
  String pertemuanId, {
  List<Materi> materi = const [],
  List<Absen> absen = const [],
  Meet? meet,
  List<Skor> skor = const [],
  List<Absen> absenSaya = const [],
  List<Abstrak> abstrakSaya = const [],
  String uid = uidPesertaContoh,
  void Function(RepoPengintai repo)? tambahan,
}) => (repo) {
  repo.isiMateri(idProgramContoh, pertemuanId, materi);
  repo.isiAbsenPertemuan(idProgramContoh, pertemuanId, absen);
  repo.isiMeetPertemuan(idProgramContoh, pertemuanId, meet);
  repo.isiPeringkat(idProgramContoh, skor);
  repo.isiAbsenSaya(idProgramContoh, uid, absenSaya);
  repo.isiAbstrakSaya(idProgramContoh, uid, abstrakSaya);
  tambahan?.call(repo);
};
