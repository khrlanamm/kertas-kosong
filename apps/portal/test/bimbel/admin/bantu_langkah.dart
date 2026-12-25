import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/admin/admin_shell.dart';
import 'package:portal/halaman/bimbel/admin/daftar_program.dart';
import 'package:portal/halaman/bimbel/admin/editor_program.dart';
import 'package:portal/halaman/bimbel/admin/widget_program.dart';
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart' show tutupLapisanAtauTanya;
import 'package:portal/util/tutup_popup.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';

// Pembantu bersama tes layar admin program: ukuran layar, skala teks, router kecil, dan program contoh yang bisa diubah.

/// Empat ukuran layar wajib (lebar, tinggi) dan dua skala teks.
const List<(double, double)> ukuranLayar = [(360, 640), (390, 844), (768, 1024), (1280, 800)];
const List<double> skalaTeks = [1.0, 2.0];

Future<void> siapkanLokal() => initializeDateFormatting('id_ID');

void aturLayar(WidgetTester tester, double lebar, double tinggi) {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Program contoh dengan kolom tingkat atas yang ditimpa. [nama] memilih kasus fixture (bawaan: terbit, uji, 42 pertemuan).
ProgramBimbel programUbah({String? nama, String? id, Map<String, Object?> timpa = const {}}) {
  final kasus = kasusSah('program').firstWhere((k) => nama == null || k.nama == nama);
  final data = Map<String, dynamic>.from(kasus.data)..addAll(timpa);
  return ProgramBimbel.dariMap(id ?? kasus.id, data);
}

/// Program draf bimbel lengkap (struktur, tiga fase, belum ada pendaftar), tanpa status uji.
ProgramBimbel programDraf({Map<String, Object?> timpa = const {}}) => programUbah(timpa: {'status': 'draf', 'uji': false, ...timpa});

ProgramBimbel programSeminar() => programUbah(nama: 'seminar lama dengan kuota besar');

/// Jam bawaan [pasangAdmin]: masa pendaftaran program contoh, sebelum fase pertamanya. Editor draf memperingatkan tanggal yang
/// sudah lewat, jadi hasil tesnya tidak boleh bergantung pada tanggal komputer.
final DateTime sekarangAdmin = DateTime.utc(2027, 1, 10, 3);

Timestamp ts(DateTime t) => Timestamp.fromDate(t);

/// Jawaban `kesiapan` tanpa penghalang dan peringatan.
Map<String, Object?> kesiapanSiap() => {'tahap': Kontrak.tahapKesiapanMulaiKelas, 'blokir': <Object?>[], 'peringatan': <Object?>[]};

/// Fungsi palsu untuk tes yang memasang editor program utuh: editor memanggil `kesiapan` saat dibuka dan sesudah menyimpan
/// (panel kesiapan) dan langkah Sertifikat memuat calon serta daftar sertifikat, dan fungsi palsu bawaan menolak callable yang belum diprogram, jadi jawabannya diprogram siap di sini.
/// [fungsi] (bila diberikan) menambahkan program kesiapan di atas yang sudah ada; program jawaban lain sesudah ini.
FakeFungsiBimbel fungsiEditor([FakeFungsiBimbel? fungsi]) => (fungsi ?? FakeFungsiBimbel())
  ..atur(Kontrak.callableKelolaProgram, kesiapanSiap(), aksi: Kontrak.aksiKelolaProgramKesiapan)
  // Langkah Sertifikat memuat calon dan daftar sertifikat lewat kelolaKabar; editor contoh belum punya keduanya.
  ..atur(Kontrak.callableKelolaKabar, {'jenis': 'bimbel', 'terpotong': false, 'calon': <Object?>[]}, aksi: Kontrak.aksiKelolaKabarSertifikatCalon)
  ..atur(Kontrak.callableKelolaKabar, {'terpotong': false, 'sertifikat': <Object?>[]}, aksi: Kontrak.aksiKelolaKabarSertifikatDaftar);

/// Fungsi palsu editor yang juga menjawab `simpan` dengan sukses polos (tanpa peringatan dan tanpa hitung ulang).
FakeFungsiBimbel fungsiEditorSimpan([String programId = idProgramContoh]) =>
    fungsiEditor()..atur(Kontrak.callableKelolaProgram, {'programId': programId}, aksi: Kontrak.aksiKelolaProgramSimpan);

/// Aplikasi kecil dengan router: daftar program, editor, dan halaman siswa palsu.
/// [lokasi] = alamat awal. Mengembalikan router supaya tes bisa memeriksa alamat. Penjaga suntingan dan penutup dialog sama
/// dengan `rute.dart`.
GoRouter routerAdmin({String lokasi = '/admin/program', bool shell = false}) {
  final program = GoRoute(
    path: '/admin/program',
    builder: (context, state) => const HalamanDaftarProgram(),
    routes: [
      GoRoute(
        path: ':id',
        onExit: tutupLapisanAtauTanya,
        builder: (context, state) =>
            HalamanEditorProgram(programId: state.pathParameters['id']!, tab: state.uri.queryParameters['tab'], bagian: state.uri.queryParameters['bagian']),
      ),
    ],
  );
  return GoRouter(
    initialLocation: lokasi,
    routes: [
      // [shell]: di dalam AdminShell seperti aplikasi asli (Scaffold induk membuang viewInsets dari MediaQuery editor).
      if (shell) ShellRoute(builder: (context, state, child) => AdminShell(lokasi: state.matchedLocation, child: child), routes: [program]) else program,
      GoRoute(path: '/program/:id', builder: (context, state) => const Scaffold(body: Text('Halaman siswa'))),
    ],
  );
}

/// Pasang aplikasi dengan router admin di [tester]. [tambahan]: penggantian provider di luar [overrideBimbel].
Future<GoRouter> pasangAdmin(
  WidgetTester tester, {
  required FakeRepoBimbel repo,
  FakeFungsiBimbel? fungsi,
  String lokasi = '/admin/program',
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
  bool shell = false,
  DateTime? sekarang,
  List<Override> tambahan = const [],
}) async {
  aturLayar(tester, lebar, tinggi);
  final router = routerAdmin(lokasi: lokasi, shell: shell);
  addTearDown(router.dispose);
  addTearDown(tutupPopupSaatPindah(router));
  addTearDown(repo.tutup);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [...overrideBimbel(repo: repo, fungsi: fungsi ?? FakeFungsiBimbel(), uid: uidAdminContoh, sekarang: sekarang ?? sekarangAdmin), ...tambahan],
      child: MaterialApp.router(
        theme: temaUji,
        routerConfig: router,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      ),
    ),
  );
  // Keadaan memuat menjalankan animasi tanpa akhir: cukup beberapa bingkai.
  if (tunggu) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return router;
}

/// Perekam panggilan `simpan` sebuah langkah. [hasil] null = berhasil; selain itu pesan galat yang dikembalikan.
class PerekamSimpan {
  final List<({Map<String, Object?> perubahan, String? konfirmasi, bool diam})> panggilan = [];
  String? hasil;
  final List<bool> perubahanBerganti = [];

  Future<String?> simpan(Map<String, Object?> perubahan, {String? konfirmasi, bool diam = false}) async {
    panggilan.add((perubahan: perubahan, konfirmasi: konfirmasi, diam: diam));
    return hasil;
  }

  KonteksLangkah konteks(ProgramBimbel program, {bool bacaSaja = false, PermintaanBagian? bagian, Map<String, int> peringatanBagian = const {}}) => KonteksLangkah(
    program: program,
    bacaSaja: bacaSaja,
    simpan: simpan,
    padaBerubah: perubahanBerganti.add,
    padaTulisSendiri: (_) {},
    bagian: bagian,
    peringatanBagian: peringatanBagian,
  );
}

/// Pasang satu langkah langsung (tanpa kerangka editor) di dalam Scaffold.
Future<PerekamSimpan> pasangLangkah(
  WidgetTester tester,
  Widget Function(PerekamSimpan perekam) bangun, {
  FakeFungsiBimbel? fungsi,
  FakeRepoBimbel? repo,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  PerekamSimpan? perekam,
  DateTime? sekarang,
  List<Override> tambahan = const [],
}) async {
  aturLayar(tester, lebar, tinggi);
  final r = perekam ?? PerekamSimpan();
  final fakeRepo = repo ?? FakeRepoBimbel();
  addTearDown(fakeRepo.tutup);
  final router = GoRouter(
    initialLocation: '/uji',
    routes: [
      GoRoute(path: '/uji', builder: (context, state) => Scaffold(body: bangun(r))),
      GoRoute(path: '/admin/program', builder: (context, state) => const Scaffold(body: Text('Daftar program palsu'))),
      GoRoute(path: '/admin/program/:id', builder: (context, state) => Scaffold(body: Text('Editor palsu ${state.pathParameters['id']}'))),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [...overrideBimbel(repo: fakeRepo, fungsi: fungsi ?? FakeFungsiBimbel(), uid: uidAdminContoh, sekarang: sekarang), ...tambahan],
      child: MaterialApp.router(
        theme: temaUji,
        routerConfig: router,
        builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(skala)), child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return r;
}

/// Gulir [target] ke dalam layar lalu ketuk.
Future<void> ketuk(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
  await tester.tap(target.first);
  await tester.pumpAndSettle();
}

/// Gulir [target] ke dalam layar lalu isi teksnya.
Future<void> isi(WidgetTester tester, Finder target, String teks) async {
  await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
  await tester.enterText(target.first, teks);
  await tester.pumpAndSettle();
}
