import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart' show Keanggotaan;
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show Soal, Subtes, Ujian;
import 'package:portal/data/providers.dart' show semuaUjianProvider, soalProvider;
import 'package:portal/halaman/bimbel/admin/halaman_bank_soal.dart';
import 'package:portal/halaman/bimbel/admin/halaman_tinjau_soal.dart';
import 'package:portal/halaman/bimbel/banksoal/halaman_editor_soal_saya.dart';
import 'package:portal/halaman/bimbel/banksoal/halaman_soal_saya.dart';
import 'package:portal/halaman/bimbel/banksoal/modul_bank.dart';
import 'package:portal/halaman/bimbel/banksoal/penyedia_bank.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/bimbel/tulis_bank.dart';
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart';
import 'package:portal/util/tutup_popup.dart';
import 'package:portal/widget/editor_konten.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../rute/bantu_rute.dart';

/// Satu tulisan yang diterima [FakeTulisBank]: aksi, id butir, dan payload persis seperti dikirim ke Firestore.
class TulisanBank {
  const TulisanBank(this.aksi, this.id, this.payload);

  final String aksi;
  final String? id;
  final Map<String, Object?> payload;

  @override
  String toString() => 'TulisanBank($aksi, $id, ${payload.keys.toList()})';
}

/// Pengganti [TulisBank] untuk tes: mencatat tulisan dengan payload dari [PayloadBank] (pembangun yang sama dengan kode asli),
/// bisa dibuat gagal ([galat]) atau ditahan ([tahan]).
class FakeTulisBank implements TulisBank {
  final List<TulisanBank> tulisan = [];
  final List<({String uid, int ukuran})> unggahan = [];

  /// Dilempar oleh semua tulisan bila tidak null.
  Object? galat;

  /// Bila diisi, tulisan menunggu sampai selesai.
  Completer<void>? tahan;

  /// Bila diisi, unggahan gambar menunggu sampai selesai (tulisan lain tidak ikut tertahan).
  Completer<void>? tahanUnggah;

  /// URL yang dikembalikan unggahan gambar.
  String urlGambar = 'https://kertaskosong.id/bank/gambar.png';

  /// Banyaknya panggilan tulis, termasuk yang ditolak.
  int percobaan = 0;

  Future<void> _lalu() async {
    percobaan++;
    final t = tahan;
    if (t != null) await t.future;
    final g = galat;
    if (g != null) throw g;
  }

  Iterable<TulisanBank> untuk(String aksi) => tulisan.where((t) => t.aksi == aksi);

  @override
  Future<String> buat({
    required String uid,
    required String nama,
    required String? programId,
    required String mapel,
    required SoalBank isi,
    required StatusBank status,
  }) async {
    await _lalu();
    tulisan.add(TulisanBank('buat', 'baru-1', PayloadBank.buat(uid: uid, nama: nama, programId: programId, mapel: mapel, isi: isi, status: status)));
    return 'baru-1';
  }

  @override
  Future<void> ubahPenulis(String id, SoalBank isi, StatusBank status) async {
    await _lalu();
    tulisan.add(TulisanBank('ubahPenulis', id, PayloadBank.ubahPenulis(isi, status)));
  }

  @override
  Future<void> hapus(String id) async {
    await _lalu();
    tulisan.add(TulisanBank('hapus', id, const {}));
  }

  @override
  Future<String> unggahGambar(String uid, Uint8List data) async {
    await tahanUnggah?.future;
    await _lalu();
    unggahan.add((uid: uid, ukuran: data.length));
    return urlGambar;
  }

  @override
  Future<void> ubahAdmin(String id, SoalBank isi, {String? disetujuiOleh}) async {
    await _lalu();
    tulisan.add(TulisanBank('ubahAdmin', id, PayloadBank.ubahAdmin(isi, disetujuiOleh: disetujuiOleh)));
  }

  @override
  Future<void> setujui(String id, String uidAdmin) async {
    await _lalu();
    tulisan.add(TulisanBank('setujui', id, PayloadBank.setujui(uidAdmin)));
  }

  @override
  Future<void> mintaRevisi(String id, String uidAdmin, String catatan) async {
    if (catatan.trim().isEmpty) throw const GalatBimbel(kode: 'invalid-argument', pesan: 'Catatan revisi wajib diisi.');
    await _lalu();
    tulisan.add(TulisanBank('mintaRevisi', id, PayloadBank.mintaRevisi(uidAdmin, catatan.trim())));
  }

  @override
  Future<void> kembalikanKeDiajukan(String id) async {
    await _lalu();
    tulisan.add(TulisanBank('kembalikanKeDiajukan', id, PayloadBank.kembalikanKeDiajukan()));
  }
}

/// Butir bank dari fixture [nama] dengan kolom yang ditimpa. [id] baru bila diberikan.
SoalBank butirBank(String nama, {String? id, Map<String, Object?> timpa = const {}}) {
  final k = kasusSah('bank-soal').firstWhere((x) => x.nama == nama);
  return SoalBank.dariMap(id ?? k.id, {...k.data, ...timpa});
}

/// Butir pilihan ganda yang lengkap dengan id, status, dan teks tertentu (mapel pk, penulis tentor contoh).
SoalBank butirLengkap(String id, StatusBank status, {String teks = 'Berapakah 2 + 2?', String? penulisUid, String penulisNama = 'Budi Contoh', Map<String, Object?> timpa = const {}}) => butirBank(
  'pilihan ganda draf',
  id: id,
  timpa: {'status': status.nilai, 'teks': teks, 'penulisUid': penulisUid ?? uidTentorContoh, 'penulisNama': penulisNama, ...timpa},
);

Ujian ujianContoh({String id = 'ujian-1', String judul = 'Tryout UTBK 1'}) => Ujian(
  id: id,
  judul: judul,
  terbit: false,
  buka: DateTime.utc(2027, 5, 1),
  tutup: DateTime.utc(2027, 5, 2),
  subtes: const [
    Subtes(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK', durasiDetik: 1200),
    Subtes(id: 'pm', nama: 'Penalaran Matematika', singkatan: 'PM', durasiDetik: 1200),
  ],
);

/// Gambar PNG 1x1 yang sah (hanya byte awal yang diperiksa kode).
Uint8List pngKecil() => Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0]);

Uint8List jpegKecil() => Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0]);

Uint8List webpKecil() => Uint8List.fromList([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50]);

class HasilPasang {
  HasilPasang(this.router, this.repo, this.fungsi, this.tulis);

  final GoRouter router;
  final FakeRepoBimbel repo;
  final FakeFungsiBimbel fungsi;
  final FakeTulisBank tulis;

  String get lokasi => router.state.uri.toString();

  /// Back atau Forward peramban menuju [alamat].
  Future<void> peramban(String alamat) => router.routeInformationProvider.didPushRouteInformation(RouteInformation(uri: Uri.parse(alamat)));
}

GoRouter routerBank({required String awal}) => GoRouter(
  initialLocation: awal,
  routes: [
    GoRoute(path: '/profil', builder: (context, state) => const Scaffold(body: Text('halaman profil'))),
    // Editor di luar cangkang, daftar di dalam cangkang (di tes: Scaffold sederhana), seperti lib/rute.dart.
    GoRoute(
      path: '/soal-saya/:soalId',
      builder: (context, state) => HalamanEditorSoalSaya(
        key: ValueKey(state.uri.toString()),
        soalId: state.pathParameters['soalId']!,
        dari: state.uri.queryParameters['dari'],
      ),
    ),
    GoRoute(path: '/soal-saya', builder: (context, state) => const Scaffold(body: HalamanSoalSaya())),
    // Navigator bersarang seperti kerangka admin: popup yang dibuka di sini tidak ikut tertutup kecuali memakai navigator akar.
    ShellRoute(
      builder: (context, state, child) => child,
      routes: [
        GoRoute(
          path: '/admin/bank-soal',
          builder: (context, state) => HalamanBankSoalAdmin(mapel: state.uri.queryParameters['mapel']),
          routes: [
            GoRoute(
              path: ':soalId',
              onExit: tanyaBuangSuntingan,
              builder: (context, state) => HalamanTinjauSoal(
                soalId: state.pathParameters['soalId']!,
                mapel: state.uri.queryParameters['mapel'],
                filter: FilterBank.dariQuery(state.uri.queryParameters),
              ),
            ),
          ],
        ),
      ],
    ),
    // Editor tryout palsu: tujuan ketukan "Dipakai di".
    GoRoute(
      path: '/admin/ujian/:id/soal/:soal',
      builder: (context, state) => Scaffold(body: Text('editor ${state.pathParameters['id']} ${state.pathParameters['soal']}')),
    ),
  ],
);

/// Pasang layar bank soal pada [awal]. [anggota] null berarti akun admin. [aliranUjian] menggantikan daftar tryout [ujian] dengan
/// aliran buatan tes, mis. yang belum datang atau gagal.
Future<HasilPasang> pasangBank(
  WidgetTester tester, {
  required String awal,
  Keanggotaan? anggota,
  ProgramBimbel? program,
  bool admin = false,
  FakeRepoBimbel? repo,
  FakeFungsiBimbel? fungsi,
  FakeTulisBank? tulis,
  List<Ujian>? ujian,
  Stream<List<Ujian>> Function()? aliranUjian,
  Map<String, List<Soal>> soalUjian = const {},
  PemilihGambar? pemilih,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
  void Function(FakeRepoBimbel repo)? isi,
  DateTime? waktu,
}) async {
  final uid = anggota?.uid ?? (admin ? uidAdminContoh : uidTentorContoh);
  final r = repo ?? FakeRepoBimbel();
  addTearDown(r.tutup);
  if (repo == null) {
    if (anggota != null) {
      r.isiKeanggotaan(uid, anggota);
      if (anggota.programId.isNotEmpty) r.isiProgram(anggota.programId, program ?? programContoh());
    }
    if (admin) r.isiProgramAdmin([programContoh()]);
  }
  isi?.call(r);
  final f = fungsi ?? FakeFungsiBimbel();
  final t = tulis ?? FakeTulisBank();
  final router = routerBank(awal: awal);
  addTearDown(tutupPopupSaatPindah(router));
  final List<Override> override = [
    ...overrideBimbel(repo: r, fungsi: f, uid: uid, sekarang: waktu ?? waktuAktif),
    penggunaPalsu(penggunaContoh(admin: admin, uid: uid, nama: anggota?.nama ?? 'Admin Contoh')),
    tulisBankProvider.overrideWithValue(t),
    semuaUjianProvider.overrideWith((ref) => aliranUjian?.call() ?? Stream.value(ujian ?? [ujianContoh()])),
    // Tryout tanpa isi di sini gagal dimuat, seperti saat jaringan putus: letak soal tidak diketahui.
    soalProvider.overrideWith((ref, id) => soalUjian[id] == null ? Stream.error(StateError('soal $id tidak disiapkan')) : Stream.value(soalUjian[id]!)),
    if (pemilih != null) pemilihGambarBankProvider.overrideWithValue(pemilih),
  ];
  await pasangRouter(tester, router, override, lebar: lebar, tinggi: tinggi, skala: skala, tunggu: tunggu);
  return HasilPasang(router, r, f, t);
}

/// Tombol (apa pun jenisnya) yang bertuliskan [teks].
Finder tombolBank(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

/// Isi satu kolom teks berlabel [label] (pada InputDecoration).
Future<void> isiKolom(WidgetTester tester, String label, String teks) async {
  final kolom = find.widgetWithText(TextField, label);
  expect(kolom, findsWidgets, reason: 'kolom "$label" tidak ditemukan');
  await tester.ensureVisible(kolom.first);
  await tester.enterText(kolom.first, teks);
  await tester.pump();
}

/// Gulir sampai [f] terlihat lalu ketuk.
Future<void> ketuk(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pump();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}
