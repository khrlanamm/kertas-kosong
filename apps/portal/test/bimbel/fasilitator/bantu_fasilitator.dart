import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart';
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart' show penggunaProvider;
import 'package:portal/halaman/bimbel/fasilitator/beranda_fasilitator.dart';
import 'package:portal/halaman/bimbel/fasilitator/halaman_qr_absen.dart';
import 'package:portal/halaman/bimbel/fasilitator/penyedia_fasilitator.dart';
import 'package:portal/layanan/bimbel/tulis_pertemuan.dart';
import 'package:portal/util/bimbel/layar_nyala.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';

// Pembantu tes layar fasilitator: jam server yang bisa digerakkan, penulis dan wake lock palsu, data contoh, dan aplikasi
// kecil dengan router (beranda, layar QR, dan halaman detail palsu).

const List<(double, double)> ukuranLayar = [(360, 640), (390, 844), (768, 1024), (1280, 800)];
const List<double> skalaTeks = [1.0, 2.0];

const String asalUji = 'https://portal.contoh.id';

/// Awal pertemuan contoh (01.00 UTC = 08.00 WIB) dan akhirnya; selaras dengan batas menit.
final DateTime mulaiUji = DateTime.utc(2027, 3, 1, 1);
final DateTime selesaiUji = DateTime.utc(2027, 3, 1, 3);

/// Jam server tes: bisa dimajukan, dan menyiarkan detak seperti `detakDetikProvider` asli.
class JamUji {
  JamUji(this.sekarang);

  DateTime sekarang;
  final StreamController<DateTime> _detak = StreamController<DateTime>.broadcast();

  int get ms => sekarang.millisecondsSinceEpoch;

  /// Majukan jam dan siarkan satu detak. Panggil `await tester.pump()` sesudahnya.
  void maju(Duration d) {
    sekarang = sekarang.add(d);
    _detak.add(sekarang);
  }

  List<Override> get override => [
    jamServerProvider.overrideWith(() => JamServerTetap(() => sekarang)),
    detakDetikProvider.overrideWith((ref) async* {
      yield sekarang;
      yield* _detak.stream;
    }),
  ];

  void tutup() => _detak.close();
}

/// Penulis pertemuan palsu: mencatat panggilan, bisa gagal, dan bisa ditahan.
class PenulisPalsu implements PenulisPertemuan {
  final List<({String programId, String pertemuanId, String uid, String tautan})> meet = [];
  final List<({String programId, String pertemuanId, String uid, String? linkRekaman, String? catatan})> rekaman = [];
  final List<({String programId, String pertemuanId})> hapus = [];
  Object? galat;
  Completer<void>? tahan;

  @override
  Future<void> simpanMeet({required String programId, required String pertemuanId, required String uid, required String tautan}) async {
    meet.add((programId: programId, pertemuanId: pertemuanId, uid: uid, tautan: tautan));
    if (tahan != null) await tahan!.future;
    if (galat != null) throw galat!;
  }

  @override
  Future<void> simpanRekamanCatatan({
    required String programId,
    required String pertemuanId,
    required String uid,
    String? linkRekaman,
    String? catatan,
  }) async {
    rekaman.add((programId: programId, pertemuanId: pertemuanId, uid: uid, linkRekaman: linkRekaman, catatan: catatan));
    if (tahan != null) await tahan!.future;
    if (galat != null) throw galat!;
  }

  @override
  Future<void> hapusMeet({required String programId, required String pertemuanId}) async {
    hapus.add((programId: programId, pertemuanId: pertemuanId));
    if (tahan != null) await tahan!.future;
    if (galat != null) throw galat!;
  }
}

class LayarNyalaPalsu implements LayarNyala {
  int dinyalakan = 0;
  int dimatikan = 0;

  @override
  Future<bool> nyalakan() async {
    dinyalakan++;
    return true;
  }

  @override
  Future<void> matikan() async => dimatikan++;
}

Pertemuan buatPertemuan({
  String kelas = 'A',
  String mapel = 'pu',
  int fase = 1,
  String judul = 'Pengantar Penalaran Umum',
  DateTime? mulai,
  DateTime? selesai,
  bool jadwal = true,
  bool absenDibuka = false,
  DateTime? absenSampai,
  int bukaKe = 0,
  String linkRekaman = '',
  String catatan = '',
}) => Pertemuan(
  id: Pertemuan.buatId(kelas, mapel, fase),
  kelas: kelas,
  mapel: mapel,
  fase: fase,
  judul: judul,
  mulai: jadwal ? (mulai ?? mulaiUji) : null,
  selesai: jadwal ? (selesai ?? selesaiUji) : null,
  absenDibuka: absenDibuka,
  absenSampai: absenSampai,
  bukaKe: bukaKe,
  linkRekaman: linkRekaman,
  catatan: catatan,
);

Slot buatSlot({String kelas = 'A', String mapel = 'pu', List<String> fasilitator = const [uidFasilitatorContoh]}) => Slot(
  id: Slot.buatId(kelas, mapel),
  kelas: kelas,
  mapel: mapel,
  fasilitator: [for (final u in fasilitator) Orang(uid: u, nama: 'Dewi Contoh')],
  fasilitatorUid: fasilitator,
);

Absen buatAbsen(String uid, {String pertemuanId = 'A_pu_1', String kelasAsal = 'A', DateTime? waktu, int dasar = 10, int bonus = 0, bool lintas = false, bool manual = false, bool uji = false}) => Absen(
  id: Absen.buatId(pertemuanId, uid),
  uid: uid,
  programId: idProgramContoh,
  pertemuanId: pertemuanId,
  kelasAsal: kelasAsal,
  kelasPertemuan: 'A',
  lintasKelas: lintas,
  waktu: waktu ?? mulaiUji.add(const Duration(minutes: 5)),
  poinDasar: dasar,
  poinBonus: bonus,
  manual: manual,
  uji: uji,
);

Skor buatSkor(String uid, String nama, {String? kelas = 'A'}) => Skor(uid: uid, nama: nama, kelas: kelas, poin: 10, hadir: 1);

Abstrak buatAbstrak(String uid, {String pertemuanId = 'A_pu_1', StatusAbstrak status = StatusAbstrak.diajukan, String tautan = '', String catatan = '', int poin = 0, String teks = 'Ringkasan materi hari ini: peserta belajar penalaran deduktif dan induktif lewat contoh soal.'}) => Abstrak(
  id: Abstrak.buatId(pertemuanId, uid),
  uid: uid,
  pertemuanId: pertemuanId,
  teks: teks,
  tautan: tautan,
  catatan: catatan,
  status: status,
  poin: poin,
  dibuat: mulaiUji.add(const Duration(hours: 5)),
);

Keanggotaan keanggotaanFasilitator({String uid = uidFasilitatorContoh, StatusPendaftar status = StatusPendaftar.diterima, PeranProgram peran = PeranProgram.fasilitator}) =>
    Keanggotaan(uid: uid, programId: idProgramContoh, peran: peran, status: status, nama: 'Dewi Contoh', kelas: peran == PeranProgram.peserta ? 'A' : null);

Override penggunaPalsu(String uid, {bool admin = false}) => penggunaProvider.overrideWith(
  (ref) => Stream<Pengguna?>.value(Pengguna(uid: uid, nama: 'Dewi Contoh', email: 'dewi@contoh.id', peran: admin ? Peran.admin : Peran.siswa)),
);

/// Jawaban `kodeAbsen`: enam jendela (sekarang dan lima berikutnya) selaras dengan [periode] detik. Kode jendela ke-i
/// adalah `'${kodeDasar + i}'` dan token `Tkn{bukaKe}{i}` diisi hingga 16 karakter.
Map<String, Object?> jawabanKode({required int sekarangMs, int bukaKe = 1, int periode = 60, int jumlah = 6, int kodeDasar = 123456, required int absenSampaiMs}) {
  final p = periode * 1000;
  final awal = (sekarangMs ~/ p) * p;
  return {
    'sekarangMs': sekarangMs,
    'periodeDetik': periode,
    'bukaKe': bukaKe,
    'absenSampaiMs': absenSampaiMs,
    'daftar': [
      for (var i = 0; i < jumlah; i++)
        {
          'mulaiMs': awal + i * p,
          'berlakuSampaiMs': awal + i * p + 2 * p,
          'token': 'Tkn$bukaKe${i}abcdefghijklm'.substring(0, 16),
          'kode': '${kodeDasar + i}',
        },
    ],
  };
}

/// Lingkungan satu tes: fake repo, fungsi, penulis, jam, dan wake lock, serta router aplikasi kecil.
class LingkunganUji {
  LingkunganUji({DateTime? sekarang}) : jam = JamUji(sekarang ?? mulaiUji.add(const Duration(minutes: 10, seconds: 10)));

  final FakeRepoBimbel repo = FakeRepoBimbel();
  final FakeFungsiBimbel fungsi = FakeFungsiBimbel();
  final PenulisPalsu penulis = PenulisPalsu();
  final LayarNyalaPalsu layar = LayarNyalaPalsu();
  final JamUji jam;

  /// Override tambahan untuk tes tertentu (mis. pemilih waktu palsu); dipasang sesudah override bawaan.
  final List<Override> tambahan = [];
  late final GoRouter router;

  /// Majukan jam server dan beri waktu stream detak serta pembangunan ulang menyusul (stream butuh satu putaran).
  Future<void> maju(WidgetTester tester, Duration d) async {
    jam.maju(d);
    await tester.pump();
    await tester.pump();
  }

  /// Jumlah panggilan `kodeAbsen`.
  int get panggilanKode => fungsi.panggilanUntuk(Kontrak.callableKodeAbsen).length;

  List<PanggilanFungsi> presensi(String aksi) => fungsi.panggilanUntuk(Kontrak.callableKelolaPresensi, aksi: aksi);

  /// Isi data dasar: program, slot, pertemuan, keanggotaan. [pertemuan] bawaan satu pertemuan A_pu_1 terjadwal.
  void isiDasar({
    List<Pertemuan>? pertemuan,
    List<Slot>? slot,
    Keanggotaan? keanggotaan,
    bool tanpaKeanggotaan = false,
    ProgramBimbel? program,
    String uid = uidFasilitatorContoh,
  }) {
    repo.isiProgram(idProgramContoh, program ?? programContoh());
    repo.isiSlot(idProgramContoh, slot ?? [buatSlot(), buatSlot(kelas: 'B')]);
    repo.isiPertemuan(idProgramContoh, pertemuan ?? [buatPertemuan()]);
    repo.isiMeet(idProgramContoh, const []);
    repo.isiKeanggotaan(uid, tanpaKeanggotaan ? null : (keanggotaan ?? keanggotaanFasilitator(uid: uid)));
  }

  void isiPertemuanSaya(String pertemuanId, {List<Absen> absen = const [], List<Abstrak> abstrak = const [], List<Skor>? skor}) {
    repo.isiAbsenPertemuan(idProgramContoh, pertemuanId, absen);
    repo.isiAbstrakPertemuan(idProgramContoh, pertemuanId, abstrak);
    if (skor != null) repo.isiPeringkat(idProgramContoh, skor);
  }

  /// `kodeAbsen` dijawab menurut jam server tes. [absenSampai] = batas absen yang dilaporkan.
  void programKode({required DateTime absenSampai, int bukaKe = 1, int periode = 60, int jumlah = 6, int kodeDasar = 123456}) {
    fungsi.aturDengan(
      Kontrak.callableKodeAbsen,
      (_) => jawabanKode(sekarangMs: jam.ms, bukaKe: bukaKe, periode: periode, jumlah: jumlah, kodeDasar: kodeDasar, absenSampaiMs: absenSampai.millisecondsSinceEpoch),
    );
  }

  List<Override> overrides({required String uid, bool admin = false}) => [
    ...overrideBimbel(repo: repo, fungsi: fungsi, uid: uid),
    penggunaPalsu(uid, admin: admin),
    ...jam.override,
    penulisPertemuanProvider.overrideWithValue(penulis),
    layarNyalaProvider.overrideWithValue(layar),
    asalAplikasiProvider.overrideWithValue(asalUji),
    ...tambahan,
  ];

  /// Pasang aplikasi kecil di [lokasi] (`/beranda` atau jalur QR).
  Future<void> pasang(
    WidgetTester tester, {
    String lokasi = '/pertemuan/$idProgramContoh/A_pu_1/qr',
    String uid = uidFasilitatorContoh,
    bool admin = false,
    double lebar = 390,
    double tinggi = 844,
    double skala = 1.0,
    bool tunggu = true,
  }) async {
    tester.view.physicalSize = Size(lebar, tinggi);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(repo.tutup);
    addTearDown(jam.tutup);
    router = GoRouter(
      initialLocation: lokasi,
      routes: [
        GoRoute(
          path: '/beranda',
          builder: (context, state) => Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                final k = ref.watch(konteksSayaProvider);
                return k.when(
                  loading: () => const Center(child: Text('Memuat konteks')),
                  error: (e, _) => Text('Galat $e'),
                  data: (c) => c == null ? const Text('Tanpa konteks') : BerandaFasilitator(konteks: c),
                );
              },
            ),
          ),
        ),
        GoRoute(
          path: '/pertemuan/:p/:s',
          builder: (context, state) => Scaffold(body: Text('Detail palsu ${state.pathParameters['s']}')),
          routes: [
            GoRoute(
              path: 'qr',
              builder: (context, state) => HalamanQrAbsen(programId: state.pathParameters['p']!, pertemuanId: state.pathParameters['s']!),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: overrides(uid: uid, admin: admin),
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
  }
}

Future<void> siapkanLokal() => initializeDateFormatting('id_ID');

/// Gulir [target] ke dalam layar lalu ketuk.
Future<void> ketuk(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
  await tester.tap(target.first);
  await tester.pumpAndSettle();
}

/// Gulir [target] ke dalam layar lalu isi teksnya.
Future<void> isiTeks(WidgetTester tester, Finder target, String teks) async {
  await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
  await tester.enterText(target.first, teks);
  await tester.pumpAndSettle();
}
