import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/konfigurasi.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_alumni.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/bimbel/anggota_shell.dart';
import 'package:portal/util/judul_tab.dart' show pasangJudulPeramban;
import 'package:portal/widget/penjaga_tulis.dart';

import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';

// Pembantu bersama tes rute dan cangkang anggota: ukuran layar, akun palsu, dan aplikasi kecil dengan router.

/// Empat ukuran layar wajib (lebar, tinggi) dan dua skala teks.
const List<(double, double)> ukuranLayar = [(360, 640), (390, 844), (768, 1024), (1280, 800)];

/// Ponsel mendatar: dengan rel menu (lebar 900 ke atas) dan dengan bilah bawah. Terpisah karena [ukuranLayar] juga dipakai tes
/// layar admin, yang belum semuanya muat di sini dengan teks dua kali.
const List<(double, double)> ukuranMendatar = [(915, 330), (844, 390)];
const List<double> skalaTeks = [1.0, 2.0];

/// Waktu server tetap di tengah program contoh (sebelum `berakhir` 2027-04-26) dan sesudahnya.
final DateTime waktuAktif = DateTime.utc(2027, 3, 15, 5);
final DateTime waktuSesudahBerakhir = DateTime.utc(2027, 6, 1, 5);

void aturLayar(WidgetTester tester, double lebar, double tinggi) {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Akun contoh dengan profil lengkap (siswa SMA, dewasa), supaya penjagaan profil tidak menahan rute. [lengkap] false
/// hanya mengisi nama, seperti dokumen lama.
Pengguna penggunaContoh({bool admin = false, String uid = uidPesertaContoh, String nama = 'Rani Contoh', bool lengkap = true}) {
  final peran = admin ? Peran.admin : Peran.siswa;
  if (!lengkap) return Pengguna(uid: uid, nama: nama, email: 'rani@contoh.id', peran: peran);
  return Pengguna(
    uid: uid,
    nama: nama,
    email: 'rani@contoh.id',
    peran: peran,
    noHp: '081234567890',
    instagram: 'anggota.contoh',
    jenisKelamin: Kontrak.jenisKelaminPerempuan,
    tanggalLahir: '2005-01-20',
    provinsi: 'Jawa Timur',
    kota: 'Kota Contoh',
    alamat: 'Jalan Contoh Nomor 1',
    kodePos: '61155',
    jenjang: 'sma',
    sekolah: 'SMA Contoh 1',
    kelas: 'XII',
    minat: const [Minat('Universitas Contoh', 'Teknik Contoh')],
    setujuData: true,
    versiPersetujuan: Kontrak.versiKebijakan,
    adaFoto: true,
  );
}

Override penggunaPalsu(Pengguna? pengguna) => penggunaProvider.overrideWith((ref) => Stream<Pengguna?>.value(pengguna));

/// Peserta diterima berkelas A (atau [kelas]); [tanpaKelas] true membuatnya belum dibagi kelas.
Keanggotaan anggotaDiterima(PeranProgram peran, {String? kelas, bool tanpaKelas = false, String uid = uidPesertaContoh}) => Keanggotaan(
  uid: uid,
  programId: idProgramContoh,
  peran: peran,
  status: StatusPendaftar.diterima,
  kelas: peran == PeranProgram.peserta && !tanpaKelas ? (kelas ?? 'A') : null,
  nama: 'Rani Contoh',
);

Keanggotaan anggotaMenunggu(PeranProgram peran, {String uid = uidPesertaContoh}) =>
    Keanggotaan(uid: uid, programId: idProgramContoh, peran: peran, status: StatusPendaftar.menunggu, nama: 'Rani Contoh');

/// Builder `MaterialApp.router` yang mengatur skala teks.
Widget Function(BuildContext, Widget?) skalaBuilder(double skala) => (context, child) =>
    MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!);

/// Pasang [router] dengan `ProviderScope` berisi [overrides] dan skala teks [skala]. [PenjagaTulis] ikut dipasang, seperti di
/// aplikasinya.
Future<void> pasangRouter(WidgetTester tester, GoRouter router, List<Override> overrides, {double lebar = 390, double tinggi = 844, double skala = 1.0, bool tunggu = true}) async {
  aturLayar(tester, lebar, tinggi);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MaterialApp.router(theme: temaUji, routerConfig: router, builder: (context, child) => skalaBuilder(skala)(context, PenjagaTulis(child: child!))),
    ),
  );
  if (tunggu) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Program contoh yang membuka Konsultasi Jurusan (atau tidak, bila [konsultasi] false).
ProgramBimbel programContohKonsultasi({bool konsultasi = true}) {
  final k = kasusSah('program').first;
  return ProgramBimbel.dariMap(k.id, {...k.data, 'konsultasi': konsultasi});
}

/// Router kecil: `AnggotaShell` membungkus tujuh halaman anggota palsu (termasuk daftar tryout `/ujian`), ditambah `/daftar`
/// dan `/profil` di luar shell.
GoRouter routerShell({String lokasi = '/beranda'}) => GoRouter(
  initialLocation: lokasi,
  routes: [
    ShellRoute(
      builder: (context, state, child) => AnggotaShell(lokasi: state.matchedLocation, child: child),
      routes: [
        for (final p in ['/beranda', '/jadwal', '/perpustakaan', '/peringkat', '/soal-saya', '/konsultasi', '/ujian'])
          GoRoute(path: p, builder: (context, state) => Center(child: Text('isi $p'))),
      ],
    ),
    GoRoute(path: '/daftar', builder: (context, state) => const Scaffold(body: Center(child: Text('halaman daftar')))),
    GoRoute(path: '/profil', builder: (context, state) => const Scaffold(body: Center(child: Text('halaman profil')))),
  ],
);

/// Isi repo palsu dengan keanggotaan [anggota] (atau tanpa keanggotaan bila null) dan [program] bila ada.
FakeRepoBimbel repoUntuk({Keanggotaan? anggota, ProgramBimbel? program, String uid = uidPesertaContoh}) {
  final repo = FakeRepoBimbel()..isiKeanggotaan(uid, anggota);
  if (anggota != null && anggota.programId.isNotEmpty) repo.isiProgram(anggota.programId, program);
  return repo;
}

/// Isi sumber data layar anggota dengan keadaan kosong (daftar kosong atau null) supaya halaman sungguhan di rute anggota
/// selesai memuat: aliran yang belum diisi memuat selamanya, dan spinner abadi membuat `pumpAndSettle` kehabisan waktu.
/// Mencakup beranda tiga peran, jadwal, perpustakaan, peringkat, pertemuan, Soal saya, Konsultasi Jurusan, dan Data saya
/// untuk program dan akun [anggota]. Hanya sumber yang belum terisi dan tidak sedang gagal yang diisi, jadi panggil sesudah mengatur data khusus.
/// Program tidak ikut diisi (tes yang menentukannya). [slot] false membiarkan slot program tetap memuat, untuk menguji
/// keadaan "Memuat penempatanmu".
void isiKosongAnggota(FakeRepoBimbel repo, Keanggotaan anggota, {bool slot = true}) {
  final pid = anggota.programId;
  final uid = anggota.uid;
  if (pid.isEmpty) return;
  repo
    ..isiBilaBelum(KunciRepo.pertemuan(pid), const <Pertemuan>[])
    ..isiBilaBelum(KunciRepo.meet(pid), const <Meet>[])
    ..isiBilaBelum(KunciRepo.pendaftarSaya(pid, uid), null)
    ..isiBilaBelum(KunciRepo.skorSaya(pid, uid), null)
    ..isiBilaBelum(KunciRepo.absenSaya(pid, uid), const <Absen>[])
    ..isiBilaBelum(KunciRepo.koreksiSaya(pid, uid), const <Koreksi>[])
    ..isiBilaBelum(KunciRepo.abstrakSaya(pid, uid), const <Abstrak>[])
    ..isiBilaBelum(KunciRepo.hadiahSaya(pid, uid), const <Hadiah>[])
    ..isiBilaBelum(KunciRepo.bankSoalSaya(uid), const <SoalBank>[])
    ..isiBilaBelum(KunciRepo.alumni, const <Alumni>[]);
  if (slot) repo.isiBilaBelum(KunciRepo.slot(pid), const <Slot>[]);
}

/// Riwayat peramban tiruan: mencatat alamat dan state yang dilaporkan go_router, lalu memutarnya kembali saat Back. State itu
/// penting: halaman yang dibuka dengan push atau replace dipulihkan darinya, bukan dari alamatnya. Judulnya meniru Chrome: entri
/// baru mewarisi judul yang sedang tampil, Back langsung memakai judul entri yang dituju, dan judul yang sama dengan yang terakhir
/// dipasang halaman diabaikan. Seperti di `main.dart`, halaman hasil push punya alamatnya sendiri. Buat sebelum memasang router.
class RiwayatPeramban {
  /// [padaAlamat] dipanggil dengan setiap alamat yang dilaporkan router, untuk tes yang memeriksa urutannya.
  RiwayatPeramban(WidgetTester tester, {void Function(String alamat)? padaAlamat}) {
    GoRouter.optionURLReflectsImperativeAPIs = true;
    addTearDown(() => GoRouter.optionURLReflectsImperativeAPIs = false);
    final pesan = tester.binding.defaultBinaryMessenger;
    pesan.setMockMethodCallHandler(SystemChannels.navigation, (panggilan) async {
      if (panggilan.method != 'routeInformationUpdated') return null;
      final m = panggilan.arguments as Map;
      final entri = RouteInformation(uri: Uri.parse(m['uri'] as String), state: m['state']);
      final judul = _entri.isEmpty ? _judulHalaman : _entri.last.judul;
      if (m['replace'] == true && _entri.isNotEmpty) _entri.removeLast();
      _entri.add((info: entri, judul: judul));
      padaAlamat?.call(entri.uri.toString());
      return null;
    });
    addTearDown(() => pesan.setMockMethodCallHandler(SystemChannels.navigation, null));
    final asli = pasangJudulPeramban;
    pasangJudulPeramban = (judul) {
      asli(judul);
      if (judul == _judulHalaman) return;
      _judulHalaman = judul;
      if (_entri.isNotEmpty) _entri.last = (info: _entri.last.info, judul: judul);
    };
    addTearDown(() => pasangJudulPeramban = asli);
  }

  final List<({RouteInformation info, String judul})> _entri = [];

  /// `document.title`, awalnya dari `index.html`.
  String _judulHalaman = Konfigurasi.namaPortal;

  List<String> get alamat => [for (final e in _entri) e.info.uri.toString()];

  /// Judul setiap entri. Yang terakhir adalah judul di tab.
  List<String> get judul => [for (final e in _entri) e.judul];

  /// Tekan Back peramban.
  Future<void> kembali(GoRouter router) {
    _entri.removeLast();
    return router.routeInformationProvider.didPushRouteInformation(_entri.last.info);
  }
}
