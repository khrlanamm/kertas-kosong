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
import 'package:portal/data/bimbel/providers_bimbel.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart' show penggunaProvider;
import 'package:portal/halaman/bimbel/peserta/beranda_peserta.dart';
import 'package:portal/halaman/bimbel/peserta/halaman_absen.dart';
import 'package:portal/halaman/bimbel/peserta/provider_peserta.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';

// Pembantu tes layar peserta: ukuran layar, data contoh, aplikasi kecil dengan router, dan perekam tautan yang dibuka.

/// Empat ukuran layar wajib (lebar, tinggi) dan dua skala teks.
const List<(double, double)> ukuranLayar = [(360, 640), (390, 844), (768, 1024), (1280, 800)];
const List<double> skalaTeks = [1.0, 2.0];

/// Tinggi layar yang cukup untuk menggambar seluruh beranda sekaligus, supaya luapan di bagian bawah ikut terdeteksi.
const double tinggiPenuh = 6000;

Future<void> siapkanLokal() => initializeDateFormatting('id_ID');

void aturLayar(WidgetTester tester, double lebar, double tinggi) {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Selasa 2 Maret 2027 pukul 08.00 WIB (fase 1 program contoh).
final DateTime sekarangUji = DateTime.utc(2027, 3, 2, 1);

const String meetA = 'https://meet.google.com/abc-defg-hij';
const String meetB = 'https://meet.google.com/xyz-abcd-efg';

/// Pertemuan contoh dengan jadwal; [mulai] dan [selesai] boleh null (belum dijadwalkan).
Pertemuan pertemuanUji(
  String kelas,
  String mapel,
  int fase, {
  DateTime? mulai,
  DateTime? selesai,
  bool absenDibuka = false,
  DateTime? absenSampai,
  String linkRekaman = '',
  String judul = '',
}) => Pertemuan(
  id: Pertemuan.buatId(kelas, mapel, fase),
  kelas: kelas,
  mapel: mapel,
  fase: fase,
  judul: judul,
  mulai: mulai,
  selesai: selesai,
  absenDibuka: absenDibuka,
  absenSampai: absenSampai,
  bukaKe: absenDibuka ? 1 : 0,
  linkRekaman: linkRekaman,
);

/// Pertemuan `hari` hari sesudah [sekarangUji] pada pukul [jam] UTC, selama [menit] menit.
Pertemuan pertemuanHari(String kelas, String mapel, int fase, int hari, {int jam = 2, int menit = 90, bool absenDibuka = false, String linkRekaman = ''}) {
  final mulai = DateTime.utc(2027, 3, 2 + hari, jam);
  final selesai = mulai.add(Duration(minutes: menit));
  return pertemuanUji(kelas, mapel, fase, mulai: mulai, selesai: selesai, absenDibuka: absenDibuka, absenSampai: absenDibuka ? selesai.add(const Duration(hours: 1)) : null, linkRekaman: linkRekaman);
}

/// Pertemuan lengkap: kelas A hari ini 09.00 WIB dan empat hari berikutnya, kelas B sedang berlangsung.
List<Pertemuan> pertemuanLengkap() => [
  pertemuanHari('A', 'pu', 1, 0),
  pertemuanHari('A', 'ppu', 1, 1),
  pertemuanHari('A', 'pbm', 1, 2),
  pertemuanHari('A', 'pk', 1, 3),
  pertemuanHari('A', 'lbi', 1, 4),
  pertemuanUji('B', 'pu', 1, mulai: DateTime.utc(2027, 3, 2, 0, 30), selesai: DateTime.utc(2027, 3, 2, 2), absenDibuka: true, absenSampai: DateTime.utc(2027, 3, 2, 3)),
  pertemuanUji('B', 'ppu', 1, mulai: DateTime.utc(2027, 3, 1, 2), selesai: DateTime.utc(2027, 3, 1, 3, 30), linkRekaman: 'https://youtu.be/rekamanB1'),
];

/// Konteks peserta diterima di kelas [kelas] dengan program contoh (atau tanpa program bila [tanpaProgram]).
KonteksSaya konteksUji({String? kelas = 'A', bool tanpaProgram = false, ProgramBimbel? program, String nama = 'Rani Contoh'}) => KonteksSaya(
  keanggotaan: Keanggotaan(uid: uidPesertaContoh, programId: idProgramContoh, peran: PeranProgram.peserta, status: StatusPendaftar.diterima, kelas: kelas, nama: nama),
  program: tanpaProgram ? null : (program ?? programContoh()),
);

/// Program contoh dengan kolom tingkat atas yang ditimpa.
ProgramBimbel programTimpaUji(Map<String, Object?> timpa) {
  final kasus = kasusSah('program').first;
  return ProgramBimbel.dariMap(kasus.id, Map<String, dynamic>.from(kasus.data)..addAll(timpa));
}

Skor skorUji(String uid, String nama, String kelas, int poin, {int hadir = 1, int lintas = 0, int abstrak = 0}) =>
    Skor(uid: uid, nama: nama, kelas: kelas, poin: poin, hadir: hadir, lintas: lintas, abstrak: abstrak);

Absen absenUji(String mapel, int fase, String kelas, {int dasar = 10, int bonus = 0, bool lintas = false, DateTime? waktu}) => Absen(
  id: Absen.buatId(Pertemuan.buatId(kelas, mapel, fase), uidPesertaContoh),
  uid: uidPesertaContoh,
  pertemuanId: Pertemuan.buatId(kelas, mapel, fase),
  mapel: mapel,
  fase: fase,
  kelasAsal: 'A',
  kelasPertemuan: kelas,
  lintasKelas: lintas,
  poinDasar: dasar,
  poinBonus: bonus,
  waktu: waktu ?? DateTime.utc(2027, 3, 1, 2),
);

/// Isi semua sumber data beranda dengan data lengkap yang masuk akal. Timpa lewat parameter bernama.
void isiBeranda(
  FakeRepoBimbel repo, {
  List<Pertemuan>? pertemuan,
  List<Meet>? meet,
  List<Slot>? slot,
  Skor? skor,
  bool tanpaSkor = false,
  List<Absen>? absen,
  List<Koreksi>? koreksi,
  List<Abstrak>? abstrak,
  List<Hadiah>? hadiah,
  List<Skor>? peringkat,
}) {
  const pid = idProgramContoh;
  const uid = uidPesertaContoh;
  repo.isiPertemuan(pid, pertemuan ?? pertemuanLengkap());
  repo.isiMeet(pid, meet ?? [const Meet(id: 'A_pu_1', tautan: meetA), const Meet(id: 'B_pu_1', tautan: meetB)]);
  repo.isiSlot(pid, slot ?? [
    const Slot(
      id: 'A_pu',
      kelas: 'A',
      mapel: 'pu',
      tentor: [Orang(uid: 't1', nama: 'Budi Contoh')],
      tentorUid: ['t1'],
      fasilitator: [Orang(uid: 'f1', nama: 'Citra Contoh')],
      fasilitatorUid: ['f1'],
    ),
    const Slot(id: 'A_ppu', kelas: 'A', mapel: 'ppu'),
    const Slot(id: 'B_pu', kelas: 'B', mapel: 'pu', tentor: [Orang(uid: 't2', nama: 'Dewi Lain')], tentorUid: ['t2']),
  ]);
  repo.isiSkorSaya(pid, uid, tanpaSkor ? null : (skor ?? skorUji(uid, 'Rani C.', 'A', 30, hadir: 3, lintas: 1)));
  repo.isiAbsenSaya(pid, uid, absen ?? [absenUji('pu', 1, 'A', bonus: 2), absenUji('ppu', 1, 'B', lintas: true, waktu: DateTime.utc(2027, 3, 1, 5))]);
  repo.isiKoreksiSaya(pid, uid, koreksi ?? [Koreksi(id: 'k1', uid: uid, delta: 5, alasan: 'Bonus aktif bertanya', waktu: DateTime.utc(2027, 3, 1, 8))]);
  repo.isiAbstrakSaya(pid, uid, abstrak ?? const []);
  repo.isiHadiahSaya(pid, uid, hadiah ?? const []);
  repo.isiPeringkat(pid, peringkat ?? [
    skorUji('u1', 'Ayu P.', 'B', 50, hadir: 5),
    skorUji(uid, 'Rani C.', 'A', 30, hadir: 3),
    skorUji('u3', 'Dito S.', 'A', 30, hadir: 2),
    skorUji('u4', 'Eka W.', 'B', 20),
  ]);
}

/// Perekam tautan yang akan dibuka: menggantikan `url_launcher`.
class PerekamTautan {
  final List<Uri> dibuka = [];

  /// Hasil yang dikembalikan pembuka; false mensimulasikan gagal membuka.
  bool berhasil = true;

  Future<bool> buka(Uri uri) async {
    dibuka.add(uri);
    return berhasil;
  }
}

Pengguna penggunaUji() => const Pengguna(uid: uidPesertaContoh, nama: 'Rani Contoh', email: 'rani@contoh.id', peran: Peran.siswa);

Widget Function(BuildContext, Widget?) skalaBuilder(double skala) => (context, child) =>
    MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!);

Widget _halamanPalsu(String nama) => Scaffold(body: Text('Halaman $nama'));

/// Router kecil: beranda (dengan [BerandaPeserta]), absen, dan halaman tujuan tautan sebagai teks palsu.
GoRouter routerPeserta({required Widget beranda, String lokasi = '/beranda', Widget Function(Uri uri)? absen}) => GoRouter(
  initialLocation: lokasi,
  routes: [
    GoRoute(path: '/beranda', builder: (context, state) => Scaffold(body: beranda)),
    GoRoute(path: '/jadwal', builder: (context, state) => _halamanPalsu('jadwal')),
    GoRoute(path: '/peringkat', builder: (context, state) => _halamanPalsu('peringkat')),
    GoRoute(path: '/peringkat/riwayat', builder: (context, state) => _halamanPalsu('riwayat poin')),
    GoRoute(path: '/perpustakaan', builder: (context, state) => _halamanPalsu('perpustakaan')),
    GoRoute(path: '/konsultasi', builder: (context, state) => _halamanPalsu('konsultasi')),
    GoRoute(path: '/daftar', builder: (context, state) => _halamanPalsu('daftar')),
    GoRoute(path: '/masuk', builder: (context, state) => _halamanPalsu('masuk')),
    GoRoute(path: '/pertemuan/:p/:id', builder: (context, state) => _halamanPalsu('pertemuan ${state.pathParameters['id']}')),
    GoRoute(
      path: '/absen',
      builder: (context, state) => absen != null
          ? absen(state.uri)
          : HalamanAbsen(key: ValueKey(state.uri.toString()), programId: state.uri.queryParameters['p'], pertemuanId: state.uri.queryParameters['s'], token: state.uri.queryParameters['k']),
    ),
  ],
);

/// Pasang [router] di dalam `ProviderScope` dengan [overrides] dan skala teks.
Future<void> pasangRouter(
  WidgetTester tester,
  GoRouter router,
  List<Override> overrides, {
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
}) async {
  aturLayar(tester, lebar, tinggi);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MaterialApp.router(theme: temaUji, routerConfig: router, builder: skalaBuilder(skala)),
    ),
  );
  if (tunggu) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Pasang [BerandaPeserta] untuk [konteks] dengan data dari [repo]. Mengembalikan router untuk memeriksa alamat.
Future<GoRouter> pasangBeranda(
  WidgetTester tester, {
  required FakeRepoBimbel repo,
  FakeFungsiBimbel? fungsi,
  KonteksSaya? konteks,
  DateTime? sekarang,
  PerekamTautan? pembuka,
  List<Override> tambahan = const [],
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
}) async {
  addTearDown(repo.tutup);
  final router = routerPeserta(beranda: BerandaPeserta(konteks: konteks ?? konteksUji()));
  await pasangRouter(
    tester,
    router,
    [
      ...overrideBimbel(repo: repo, fungsi: fungsi ?? FakeFungsiBimbel(), uid: uidPesertaContoh, sekarang: tambahan.isEmpty ? (sekarang ?? sekarangUji) : null),
      pembukaTautanProvider.overrideWithValue((pembuka ?? PerekamTautan()).buka),
      ...tambahan,
    ],
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
    tunggu: tunggu,
  );
  return router;
}

/// Pasang halaman absen lewat router dengan alamat [lokasi] (mis. `/absen?p=...&s=...&k=...`).
Future<GoRouter> pasangAbsen(
  WidgetTester tester, {
  required String lokasi,
  FakeFungsiBimbel? fungsi,
  FakeRepoBimbel? repo,
  String? uid = uidPesertaContoh,
  Pengguna? pengguna,
  String agen = '',
  DateTime? sekarang,
  List<Override> tambahan = const [],
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
}) async {
  final r = repo ?? FakeRepoBimbel();
  addTearDown(r.tutup);
  final router = routerPeserta(beranda: const Text('Beranda palsu'), lokasi: lokasi);
  await pasangRouter(
    tester,
    router,
    [
      ...overrideBimbel(repo: r, fungsi: fungsi ?? FakeFungsiBimbel(), uid: uid, sekarang: tambahan.isEmpty ? (sekarang ?? sekarangUji) : null),
      penggunaProvider.overrideWith((ref) => Stream<Pengguna?>.value(uid == null ? null : pengguna ?? penggunaUji())),
      agenPenggunaProvider.overrideWithValue(agen),
      jedaUlangAbsenProvider.overrideWithValue((n) => Duration.zero),
      ...tambahan,
    ],
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
    tunggu: tunggu,
  );
  return router;
}

/// Gulir [target] ke dalam layar lalu ketuk.
Future<void> ketuk(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target.first);
  await tester.pump();
  await tester.tap(target.first);
  await tester.pumpAndSettle();
}

/// Jawaban `absen` yang berhasil.
Map<String, Object?> jawabanAbsen({String status = 'berhasil', int poin = 10, bool lintas = false, int totalPoin = 40, int peringkat = 3}) => {
  'status': status,
  'poin': poin,
  'lintas': lintas,
  'totalPoin': totalPoin,
  'peringkat': peringkat,
  'waktuMs': DateTime.utc(2027, 3, 2, 1, 5).millisecondsSinceEpoch,
  'sekarangMs': DateTime.utc(2027, 3, 2, 1, 5).millisecondsSinceEpoch,
};

/// Token QR contoh (16 karakter) dan kode contoh.
const String tokenUji = 'AbCdEfGh12345678';
const String lokasiAbsenToken = '/absen?p=$idProgramContoh&s=A_pu_1&k=$tokenUji';
const String lokasiAbsenKode = '/absen?p=$idProgramContoh&s=A_pu_1';

/// Jam yang bisa digeser dan detak yang dikendalikan tes (untuk hitung mundur).
class JamGeser {
  JamGeser(this.sekarang);

  DateTime sekarang;
  final StreamController<DateTime> detak = StreamController<DateTime>.broadcast();

  List<Override> get overrides => [jamServerProvider.overrideWith(() => JamServerTetap(() => sekarang)), detakDetikProvider.overrideWith((ref) => detak.stream)];

  /// Majukan jam lalu kirim satu detak.
  Future<void> maju(WidgetTester tester, Duration d) async {
    sekarang = sekarang.add(d);
    detak.add(sekarang);
    await tester.pump();
    await tester.pump();
  }

  void tutup() => detak.close();
}
