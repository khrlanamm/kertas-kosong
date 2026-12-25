import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/admin/panel_kesiapan.dart';
import 'package:portal/halaman/bimbel/admin/pendaftar/providers_pendaftar.dart';

import '../../bantu/fake_fungsi_bimbel.dart';
import '../../bantu/fake_repo_bimbel.dart';
import '../../bantu/fixture_bimbel.dart';
import '../bantu_langkah.dart' show aturLayar, kesiapanSiap, programUbah;

// Pembantu bersama tes langkah Pendaftar dan Penempatan: data pendaftar dan slot contoh, perekam unduhan, dan pemasang layar.

const String pid = idProgramContoh;

/// PNG 1x1 yang sah, untuk fake `ambilFoto`.
const String pngKecilBase64 = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

/// Waktu daftar: 5 Januari 2027 mulai pukul 10.00 WIB, ditambah [menit].
Timestamp waktuDaftar(int menit) => Timestamp.fromDate(DateTime.utc(2027, 1, 5, 3, menit));

PendaftarProgram buatPeserta(
  String uid, {
  String nama = 'Siti Aminah',
  String status = 'menunggu',
  String? kelas,
  String sekolah = 'SMA Contoh 1',
  int menit = 0,
  bool foto = true,
  String catatan = '',
  String kota = 'Kota Contoh',
  String programId = pid,
  String jenis = 'bimbel',
  String? email,
}) => PendaftarProgram.dariMap(
  uid,
  {
    'uid': uid,
    'email': email ?? '$uid@contoh.id',
    'programId': programId,
    'jenis': jenis,
    'peran': 'peserta',
    'data': {
      'nama': nama,
      'jenjang': 'sma',
      'sekolah': sekolah,
      'kelas': 'XII',
      'provinsi': 'Jawa Timur',
      'kota': kota,
      'kodePos': '61155',
      'noHp': '081234567890',
      'instagram': 'contoh.peserta',
      'jenisKelamin': 'perempuan',
      'alamat': 'Jalan Contoh Nomor 1',
      'minat': [
        {'kampus': 'Universitas Contoh', 'jurusan': 'Teknik Contoh'},
      ],
      'tanggalLahir': '2010-05-17',
      'isian': {
        'asal': {'teks': 'Dari teman'},
      },
      'setuju': {'data': true, 'rekaman': true, 'kontrak': true, 'izinOrangTua': true, 'versi': '2026-12-08', 'pada': waktuDaftar(menit)},
    },
    'fotoPath': foto ? 'foto/$programId/$uid/formal' : '',
    'status': status,
    'kelas': kelas,
    'catatanAdmin': catatan,
    'dibuat': waktuDaftar(menit),
    'diperbarui': waktuDaftar(menit),
  },
  programIdInduk: programId,
);

PendaftarProgram buatStaf(
  String uid, {
  String nama = 'Budi Contoh',
  String peran = 'tentor',
  String status = 'menunggu',
  List<String> mapel = const ['pk', 'pm'],
  int menit = 0,
  bool foto = true,
}) => PendaftarProgram.dariMap(
  uid,
  {
    'uid': uid,
    'email': '$uid@contoh.id',
    'programId': pid,
    'jenis': 'bimbel',
    'peran': peran,
    'data': {
      'nama': nama,
      'noHp': '081211112222',
      'tanggalLahir': '2001-02-03',
      'jenjang': 's1',
      'provinsi': 'Jawa Timur',
      'alamat': 'Jalan Contoh Nomor 2',
      'kota': 'Kota Contoh',
      'kodePos': '61155',
      'kampus': 'Universitas Contoh',
      'fakultas': 'Fakultas MIPA',
      'jurusan': 'Matematika',
      'angkatan': '2023',
      'pilihanMapel': mapel,
      'pengalaman': 'Pernah mengajar privat dua tahun.',
      'kesanggupan': true,
      'setuju': {'data': true, 'rekaman': true, 'tampilTim': true, 'versi': '2026-12-08', 'pada': waktuDaftar(menit)},
    },
    'fotoPath': foto ? 'foto/$pid/$uid/formal' : '',
    'status': status,
    'kelas': null,
    'catatanAdmin': '',
    'dibuat': waktuDaftar(menit),
    'diperbarui': waktuDaftar(menit),
  },
  programIdInduk: pid,
);

/// Program bimbel contoh (7 mapel, kelas A dan B, kuota peserta 200, kuota staf 14).
ProgramBimbel programBimbel({String status = 'terbit', bool pertemuanDibuat = true}) =>
    programUbah(nama: 'bimbel lengkap 7 mapel 2 kelas 3 fase', timpa: {'status': status, 'uji': false, 'pertemuanDibuat': pertemuanDibuat});

/// Perekam unduhan: menyimpan nama berkas, isi, dan jenis media terakhir.
class PerekamUnduhan {
  final List<({String nama, String isi, String mime})> unduhan = [];
  Object? galat;

  Future<void> panggil(String nama, String isi, {String mime = 'text/plain'}) async {
    final g = galat;
    if (g != null) throw g;
    unduhan.add((nama: nama, isi: isi, mime: mime));
  }

  Override get override => unduhTeksProvider.overrideWithValue(panggil);
}

/// Hasil `putuskan` yang menjawab ok untuk semua uid kecuali yang ada di [gagal] (uid -> pesan galat).
void programPutuskan(FakeFungsiBimbel fungsi, {Map<String, String> gagal = const {}, Map<String, String> peringatan = const {}}) {
  fungsi.aturDengan(Kontrak.callableKelolaPendaftar, (data) {
    final uids = [for (final k in data['keputusan'] as List) (k as Map)['uid'] as String];
    return {
      'hasil': [
        for (final u in uids)
          if (gagal.containsKey(u)) {'uid': u, 'ok': false, 'galat': gagal[u]} else {'uid': u, 'ok': true, if (peringatan.containsKey(u)) 'peringatan': peringatan[u]},
      ],
    };
  }, aksi: Kontrak.aksiKelolaPendaftarPutuskan);
}

/// Fungsi palsu yang juga menjawab `kesiapan`, untuk langkah yang dipasang lewat [denganPanelKesiapan].
FakeFungsiBimbel fungsiKesiapan() => FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, kesiapanSiap(), aksi: Kontrak.aksiKelolaProgramKesiapan);

/// [langkah] di bawah panel kesiapan, seperti di editor.
Widget denganPanelKesiapan(Widget langkah) => Column(
  children: [
    PanelKesiapan(programId: pid, padaLangkah: (l, {bagian}) {}),
    Expanded(child: langkah),
  ],
);

int panggilanKesiapan(FakeFungsiBimbel f) => f.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramKesiapan).length;

class Pemasangan {
  Pemasangan({required this.repo, required this.fungsi, required this.router, required this.unduh});

  final FakeRepoBimbel repo;
  final FakeFungsiBimbel fungsi;
  final GoRouter router;
  final PerekamUnduhan unduh;
}

/// Pasang [isi] di dalam Scaffold dengan router kecil, repo dan fungsi palsu, dan perekam unduhan.
/// [siapkan] mengisi repo sebelum widget dipasang; bila null repo dibiarkan kosong (keadaan memuat). [tema] diisi tes yang
/// mengukur teks dengan huruf portal.
Future<Pemasangan> pasang(
  WidgetTester tester,
  Widget isi, {
  void Function(FakeRepoBimbel repo)? siapkan,
  FakeFungsiBimbel? fungsi,
  double lebar = 1280,
  double tinggi = 800,
  double skala = 1.0,
  bool tunggu = true,
  ThemeData? tema,
}) async {
  aturLayar(tester, lebar, tinggi);
  final repo = FakeRepoBimbel();
  addTearDown(repo.tutup);
  siapkan?.call(repo);
  final f = fungsi ?? FakeFungsiBimbel();
  final unduh = PerekamUnduhan();
  final router = GoRouter(
    initialLocation: '/uji',
    routes: [
      GoRoute(path: '/uji', builder: (context, state) => Scaffold(body: isi)),
      GoRoute(path: '/admin/program/:id', builder: (context, state) => Scaffold(body: Text('Editor palsu ${state.pathParameters['id']}'))),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [...overrideBimbel(repo: repo, fungsi: f, uid: uidAdminContoh), unduh.override],
      child: MaterialApp.router(
        theme: tema ?? temaUji,
        routerConfig: router,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      ),
    ),
  );
  if (tunggu) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return Pemasangan(repo: repo, fungsi: f, router: router, unduh: unduh);
}

/// Gulir [target] ke dalam layar lalu ketuk.
Future<void> ketukDi(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
  await tester.tap(target.first);
  await tester.pumpAndSettle();
}

/// Gulir daftar sampai [target] terlihat (untuk baris yang dibangun malas).
Future<void> gulirKe(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 300, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
}
