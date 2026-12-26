import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show Kuliah, Minat, Pendaftar, Peran, Pengguna;
import 'package:portal/data/providers.dart' show penggunaProvider;
import 'package:portal/halaman/bimbel/daftar/halaman_daftar.dart';
import 'package:portal/halaman/bimbel/daftar/halaman_daftar_peran.dart';
import 'package:portal/halaman/bimbel/daftar/halaman_form_daftar.dart';
import 'package:portal/halaman/bimbel/daftar/halaman_program.dart';
import 'package:portal/layanan/bimbel/pilih_foto.dart';
import 'package:portal/rute_bimbel/tentukan_redirect.dart' show keDariAlamat;
import 'package:portal/util/bimbel/draf_form.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/bantu_seminar.dart' show pendaftaranSemuaJenjang;
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';

// Pembantu bersama tes halaman pendaftaran: ukuran layar, router kecil, program contoh, dan override foto dan draf.

/// Empat ukuran layar wajib (lebar, tinggi) dan dua skala teks.
const List<(double, double)> ukuranLayar = [(360, 640), (390, 844), (768, 1024), (1280, 800)];
const List<double> skalaTeks = [1.0, 2.0];

/// Jam server tetap: di dalam jendela pendaftaran semua peran program contoh (5 Jan sampai 20 Feb 2027).
final DateTime waktuBuka = DateTime.utc(2027, 2, 1, 5);
final DateTime waktuSebelumBuka = DateTime.utc(2026, 12, 1, 5);
final DateTime waktuSesudahTutup = DateTime.utc(2027, 3, 1, 5);

Future<void> siapkanLokal() => initializeDateFormatting('id_ID');

void aturLayar(WidgetTester tester, double lebar, double tinggi) {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// PNG 1x1 yang sah, untuk pratinjau foto.
final Uint8List pngKecil = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==');

/// Jawaban `ambilFoto` aksi `akun`: Foto Profil sudah ada.
final Map<String, Object?> fotoAkunAda = {'ada': true, 'tipe': 'image/png', 'base64': base64Encode(pngKecil)};

/// Jawaban `ambilFoto` aksi `akun`: belum ada Foto Profil.
const Map<String, Object?> fotoAkunKosong = {'ada': false};

/// Program jawaban Foto Profil (bawaan [fotoAkunAda]) bila tes belum memprogramnya.
void aturFotoAkunBawaan(FakeFungsiBimbel f, [Map<String, Object?>? jawaban]) {
  if (f.diprogram(Kontrak.callableAmbilFoto, aksi: Kontrak.aksiAmbilFotoAkun)) return;
  f.atur(Kontrak.callableAmbilFoto, jawaban ?? fotoAkunAda, aksi: Kontrak.aksiAmbilFotoAkun);
}

/// Hasil "diperkecil" palsu: bukan PNG asli, lebih pendek, berawalan tanda tangan JPEG.
final Uint8List jpegKecil = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 4, 5, 6, 7, 8]);

/// Profil akun contoh yang lengkap dan sah, dewasa. [jenjang] menentukan kolom pendidikan yang diisi (bawaan: siswa SMA,
/// diterima peserta program contoh; tentor dan fasilitator butuh `s1` atau `s2`). [tanpaIsi] hanya mengisi nama dan
/// tanggal lahir. Kolom lain bisa ditimpa satu per satu.
Pengguna penggunaLengkap({
  String nama = 'Rani Contoh',
  String tanggalLahir = '2005-01-20',
  String jenjang = Kontrak.jenjangSma,
  bool tanpaIsi = false,
  String noHp = '081234567890',
  String instagram = 'rani.contoh',
  String jenisKelamin = Kontrak.jenisKelaminPerempuan,
  String negara = '',
  String kotaLuar = '',
  String kota = 'Kota Contoh',
  String alamat = 'Jalan Contoh Nomor 1',
  bool adaFoto = true,
}) {
  if (tanpaIsi) return Pengguna(uid: uidPesertaContoh, nama: nama, email: 'rani@contoh.id', peran: Peran.siswa, tanggalLahir: tanggalLahir);
  const kuliah = Kuliah(kampus: 'Universitas Contoh', fakultas: 'Fakultas Contoh', prodi: 'Matematika', tahunMasuk: '2023');
  final sma = jenjang == Kontrak.jenjangSma;
  final sekolahan = sma || jenjang == Kontrak.jenjangGapYear;
  return Pengguna(
    uid: uidPesertaContoh,
    nama: nama,
    email: 'rani@contoh.id',
    peran: Peran.siswa,
    noHp: noHp,
    instagram: instagram,
    jenisKelamin: jenisKelamin,
    tanggalLahir: tanggalLahir,
    negara: negara,
    kotaLuar: kotaLuar,
    provinsi: 'Jawa Timur',
    kota: kota,
    alamat: alamat,
    kodePos: '61155',
    jenjang: jenjang,
    sekolah: sekolahan ? 'SMA Contoh 1' : '',
    kelas: sma ? 'XII' : '',
    tahunLulus: jenjang == Kontrak.jenjangGapYear ? '2025' : '',
    minat: sekolahan ? const [Minat('Universitas Contoh', 'Teknik Contoh')] : const [],
    s1: sekolahan ? null : kuliah,
    s2: jenjang == Kontrak.jenjangS2 ? kuliah : null,
    setujuData: true,
    setujuWali: true,
    versiPersetujuan: Kontrak.versiKebijakan,
    adaFoto: adaFoto,
  );
}

/// Program contoh (terbit, tiga peran dibuka 5 Jan sampai 20 Feb 2027) dengan kolom yang ditimpa.
ProgramBimbel programDaftar({String? id, Map<String, Object?> timpa = const {}}) {
  final kasus = kasusSah('program').firstWhere((k) => k.nama.startsWith('bimbel lengkap'));
  // Fixture bersama berstatus uji; program pendaftaran asli bukan uji (program uji disembunyikan dari akun biasa).
  final data = Map<String, dynamic>.from(kasus.data)
    ..['uji'] = false
    ..addAll(timpa);
  return ProgramBimbel.dariMap(id ?? idProgramContoh, data);
}

/// Program contoh yang ketiga perannya menerima semua jenjang, untuk tes yang melihat semua tombol daftar sekaligus.
ProgramBimbel programSemuaJenjang({String? id, Map<String, Object?> timpa = const {}}) {
  final pendaftaran = kasusSah('program').firstWhere((k) => k.nama.startsWith('bimbel lengkap')).data['pendaftaran'] as Map;
  return programDaftar(
    id: id,
    timpa: {
      'pendaftaran': {
        for (final e in pendaftaran.entries) e.key as String: {...e.value as Map, 'jenjang': Kontrak.daftarJenjang},
      },
      ...timpa,
    },
  );
}

ProgramBimbel seminarDaftar({Map<String, Object?> timpa = const {}}) {
  final kasus = kasusSah('program').firstWhere((k) => k.nama.startsWith('seminar'));
  final data = Map<String, dynamic>.from(kasus.data);
  // Fixture seminar lama belum punya jenjang; tanpa jenjang pendaftaran belum dibuka.
  data['pendaftaran'] ??= pendaftaranSemuaJenjang;
  data.addAll(timpa);
  return ProgramBimbel.dariMap(kasus.id, data);
}

/// Pemilih foto palsu yang langsung memilih [bytes] (atau dibatalkan bila null).
Override pilihFotoPalsu(Uint8List? bytes, {String nama = 'foto-formal.png'}) =>
    pilihFotoProvider.overrideWithValue(() async => bytes == null ? null : (nama: nama, bytes: bytes));

/// Pemotong foto persegi palsu: mengembalikan [hasil] tanpa mengolah piksel (di VM tidak ada kanvas).
Override perkecilPalsu(Uint8List hasil, {String tipe = 'image/jpeg'}) =>
    siapkanFotoPersegiProvider.overrideWithValue((bytes, potong, {required maksByte}) async => (bytes: hasil, lebar: 1080, tinggi: 1080, tipe: tipe));

/// Router kecil: daftar program, daftar peran, halaman program, formulir (dengan query `ke`), serta beranda, halaman
/// absen, dan halaman Profil palsu. Profil palsu menampilkan query `ke` dan tombol "Kembali palsu" yang menutupnya.
GoRouter routerDaftar({String lokasi = '/daftar'}) => GoRouter(
  initialLocation: lokasi,
  routes: [
    GoRoute(
      path: '/daftar',
      builder: (context, state) => HalamanDaftar(ke: keDariAlamat(state.uri)),
      routes: [GoRoute(path: ':peran', builder: (context, state) => HalamanDaftarPeran(peran: state.pathParameters['peran']!))],
    ),
    GoRoute(
      path: '/program/:id',
      builder: (context, state) => HalamanProgram(programId: state.pathParameters['id']!),
      routes: [
        GoRoute(
          path: 'daftar/:peran',
          builder: (context, state) => HalamanFormDaftar(
            programId: state.pathParameters['id']!,
            peran: state.pathParameters['peran']!,
            ke: state.uri.queryParameters['ke'],
          ),
        ),
      ],
    ),
    GoRoute(path: '/beranda', builder: (context, state) => const Scaffold(body: Text('Beranda palsu'))),
    GoRoute(path: '/data-saya', builder: (context, state) => const Scaffold(body: Text('Data saya palsu'))),
    GoRoute(path: '/absen', builder: (context, state) => Scaffold(body: Text('Absen palsu ${state.uri}'))),
    GoRoute(path: '/admin/program/:id/qr', builder: (context, state) => const Scaffold(body: Text('Layar QR palsu'))),
    GoRoute(
      path: '/profil',
      builder: (context, state) => Scaffold(
        body: Column(
          children: [
            Text('Profil palsu ke=${state.uri.queryParameters['ke']}'),
            TextButton(onPressed: () => context.pop(), child: const Text('Kembali palsu')),
          ],
        ),
      ),
    ),
  ],
);

/// Hasil pemasangan: router (untuk memeriksa alamat), fungsi dan repo palsu, dan penyimpan draf di memori.
class Pasangan {
  Pasangan(this.router, this.fungsi, this.repo, this.draf);

  final GoRouter router;
  final FakeFungsiBimbel fungsi;
  final FakeRepoBimbel repo;
  final PenyimpanDrafMemori draf;

  /// Alamat halaman paling atas, termasuk halaman yang dibuka dengan `push`.
  String get lokasi => router.routerDelegate.currentConfiguration.last.matchedLocation;
}

/// Pasang aplikasi kecil di [tester]. Repo dan fungsi palsu bisa diberikan; [pengguna] null memakai [penggunaLengkap].
/// [aliranPengguna] menggantikan [pengguna] untuk tes yang mengubah profil selama formulir terbuka. Foto formal di profil
/// dijawab [fotoAkunAda] kecuali tes sudah memprogram `ambilFoto` aksi `akun` sendiri.
Future<Pasangan> pasangDaftar(
  WidgetTester tester, {
  String lokasi = '/daftar',
  FakeRepoBimbel? repo,
  FakeFungsiBimbel? fungsi,
  Pengguna? pengguna,
  Stream<Pengguna?>? aliranPengguna,
  DateTime? sekarang,
  PenyimpanDrafMemori? draf,
  List<Pendaftar> pendaftaranKabar = const [],
  Stream<List<Pendaftar>>? aliranPendaftaranKabar,
  List<Override> tambahan = const [],
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
}) async {
  aturLayar(tester, lebar, tinggi);
  final r = repo ?? FakeRepoBimbel();
  final f = fungsi ?? FakeFungsiBimbel();
  aturFotoAkunBawaan(f);
  final d = draf ?? PenyimpanDrafMemori();
  final router = routerDaftar(lokasi: lokasi);
  addTearDown(router.dispose);
  addTearDown(r.tutup);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...overrideBimbel(
          repo: r,
          fungsi: f,
          uid: uidPesertaContoh,
          sekarang: sekarang ?? waktuBuka,
          pendaftaranKabar: pendaftaranKabar,
          aliranPendaftaranKabar: aliranPendaftaranKabar,
        ),
        penggunaProvider.overrideWith((ref) => aliranPengguna ?? Stream<Pengguna?>.value(pengguna ?? penggunaLengkap())),
        penyimpanDrafProvider.overrideWithValue(d),
        ...tambahan,
      ],
      child: MaterialApp.router(
        theme: temaUji,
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
  return Pasangan(router, f, r, d);
}

/// Gulir [finder] ke layar lalu ketuk.
Future<void> ketuk(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Isi kolom bertanda [kunci] dengan [teks].
Future<void> isi(WidgetTester tester, String kunci, String teks) async {
  final f = find.byKey(ValueKey(kunci));
  await tester.ensureVisible(f);
  await tester.enterText(f, teks);
  await tester.pump();
}

/// Program contoh dengan jendela pendaftaran tentor dan fasilitator yang ditimpa (waktu absolut). Peserta tetap 5 Jan sampai
/// 20 Feb 2027. Semua peran menerima semua jenjang.
ProgramBimbel programJendela({
  DateTime? bukaTentor,
  DateTime? tutupTentor,
  DateTime? bukaFasilitator,
  DateTime? tutupFasilitator,
  int tentorTerisi = 0,
  int pesertaTerisi = 0,
  String? id,
}) {
  final awal = DateTime.utc(2027, 1, 5, 1);
  final akhir = DateTime.utc(2027, 2, 20, 16, 59);
  return programDaftar(
    id: id,
    timpa: {
      'jumlahPendaftar': pesertaTerisi,
      'jumlahTentor': tentorTerisi,
      'pendaftaran': {
        'peserta': {'info': 'Terbuka untuk siswa kelas 12 dan alumni.', 'pertanyaan': <Object?>[], 'jenjang': Kontrak.daftarJenjang},
        'tentor': {'buka': bukaTentor ?? awal, 'tutup': tutupTentor ?? akhir, 'kuota': 14, 'info': 'Pendaftaran tentor untuk mahasiswa dan alumni.', 'pertanyaan': <Object?>[], 'jenjang': Kontrak.daftarJenjang},
        'fasilitator': {'buka': bukaFasilitator ?? awal, 'tutup': tutupFasilitator ?? akhir, 'kuota': 14, 'info': 'Pendaftaran fasilitator untuk mahasiswa.', 'pertanyaan': <Object?>[], 'jenjang': Kontrak.daftarJenjang},
      },
    },
  );
}

/// Pendaftar contoh milik akun uji dengan status dan catatan ditimpa. [peran] memilih kasus fixture.
PendaftarProgram pendaftarStatus(String status, {String peran = 'peserta', String catatan = '', String? kelas}) {
  final nama = switch (peran) {
    'tentor' => 'tentor menunggu',
    'fasilitator' => 'fasilitator diterima',
    _ => 'peserta dewasa gap year, diterima berkelas',
  };
  final kasus = kasusSah('pendaftar').firstWhere((k) => k.nama == nama);
  return PendaftarProgram.dariMap(uidPesertaContoh, {...kasus.data, 'status': status, 'catatanAdmin': catatan, 'kelas': kelas}, programIdInduk: idProgramContoh);
}
