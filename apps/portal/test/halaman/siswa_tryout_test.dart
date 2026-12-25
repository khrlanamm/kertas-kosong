import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart' show konteksSayaProvider, KonteksSaya;
import 'package:portal/data/model.dart';
import 'package:portal/data/providers.dart';
import 'package:portal/halaman/siswa/daftar_tryout.dart';
import 'package:portal/halaman/siswa/detail_ujian.dart';
import 'package:portal/halaman/siswa/pembahasan.dart';
import 'package:portal/halaman/siswa/pengerjaan.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/layanan/fungsi.dart';
import 'package:portal/layanan/repo.dart';
import 'package:portal/util/bimbel/suntingan_belum_disimpan.dart' show tanyaTinggalkanPengerjaan;
import 'package:portal/util/pengawas.dart' show Pengawas;

// Halaman tryout siswa: galat ramah dengan Coba lagi, subtes tanpa soal yang punya jalan kembali, Kumpulkan dari daftar soal,
// dan penanda gagal simpan yang ringkas di ponsel.

const _galatFirestore = 'unavailable';

class _Fungsi implements LayananFungsi {
  _Fungsi(this.data);

  DataPengerjaan data;
  final List<String> dikumpulkan = [];
  bool gagalKumpul = false;

  /// Penolakan server atas [mulaiSubtes] dan [pembahasan]; null = berhasil.
  GalatBimbel? galat;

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
    if (tolakSubtes.contains(subtesId)) throw const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
    bantuan.add((uid, subtesId, aksi));
    return (batas: null, menit: 0);
  }

  /// Jumlah yang dikirim server saat hasil segera tampil; null = tidak dikirim.
  ({int benar, int jumlah, int? kosong})? hasil;

  @override
  Future<DataPengerjaan> mulaiSubtes(String ujianId, String subtesId) async {
    if (galat case final g?) throw g;
    return data;
  }

  @override
  Future<({List<SoalPembahasan> soal, Map<String, StimulusPeserta> stimulus})> pembahasan(String ujianId) async {
    if (galat case final g?) throw g;
    return (soal: const <SoalPembahasan>[], stimulus: const <String, StimulusPeserta>{});
  }

  @override
  Future<({bool semuaSelesai, int? benar, int? jumlah, int? kosong})> kumpulkanSubtes(String ujianId, String subtesId) async {
    if (gagalKumpul) throw const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
    dikumpulkan.add(subtesId);
    return (semuaSelesai: false, benar: hasil?.benar, jumlah: hasil?.jumlah, kosong: hasil?.kosong);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Repo implements Repo {
  bool gagalSimpan = false;
  final List<String> disimpan = [];

  /// Nilai yang sampai ke server, sesuai urutan.
  final List<Object?> nilai = [];

  /// Bila diisi, penyimpanan menunggu ini dulu: seperti tulisan Firestore saat luring atau koneksi lambat.
  Completer<void>? tahan;
  final StreamController<DateTime?> batas = StreamController<DateTime?>();

  @override
  Stream<DateTime?> pantauBatas(String ujianId, String uid, String subtesId) => batas.stream;

  @override
  Future<void> simpanJawaban(String ujianId, String uid, String subtesId, String soalId, Object? jawaban) async {
    if (gagalSimpan) throw FirebaseException(plugin: 'cloud_firestore', code: _galatFirestore);
    await tahan?.future;
    disimpan.add(soalId);
    nilai.add(jawaban);
  }

  @override
  Future<void> simpanRagu(String ujianId, String uid, String subtesId, String soalId, bool ragu) async {}

  @override
  Future<void> catatPelanggaran(String ujianId, String uid, String subtesId, String jenis) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DataPengerjaan _data({int jumlahSoal = 3, Duration sisa = const Duration(hours: 1), bool isian = false, List<SoalPeserta>? soal, Map<String, Object?> jawaban = const {}}) => DataPengerjaan(
  status: 'baru',
  sekarang: DateTime.now(),
  batas: DateTime.now().add(sisa),
  namaSubtes: 'Penalaran Umum',
  soal: soal ?? [
    if (isian) const SoalPeserta(id: 'isi', tipe: TipeSoal.isian, teks: 'Soal isian', isianAngka: true),
    for (var i = 1; i <= jumlahSoal; i++)
      SoalPeserta(id: 's$i', tipe: TipeSoal.pg, teks: 'Soal nomor $i', opsi: [for (final k in ['A', 'B']) Opsi(k, 'Pilihan $k')]),
  ],
  stimulus: const {},
  jawaban: jawaban,
  ragu: const {},
  pengawasan: false,
);

/// Jawaban `mulaiSubtes` untuk subtes yang diawasi, seperti dikirim server; [lain] menimpa kolom tingkat atas.
DataPengerjaan _diawasi({required int pelanggaran, int batas = 3, Map<String, Object?> lain = const {}}) => DataPengerjaan.dariMap({
  'status': 'lanjut',
  'sekarang': DateTime.now().millisecondsSinceEpoch,
  'batas': DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch,
  'subtes': {'nama': 'Penalaran Umum'},
  'soal': [
    {'id': 's1', 'tipe': 'pg', 'teks': 'Soal nomor 1', 'opsi': [{'id': 'a', 'teks': 'Pilihan A'}]},
  ],
  'pelanggaran': pelanggaran,
  'pengawasan': {'aktif': true, 'batasPelanggaran': batas, 'layarPenuh': false},
  ...lain,
});

final _ujian = Ujian(
  id: 'u1',
  judul: 'Tryout Contoh',
  terbit: true,
  buka: DateTime.utc(2027, 1, 1),
  tutup: DateTime.utc(2027, 12, 31),
  subtes: const [Subtes(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU', durasiDetik: 1200)],
);

Future<GoRouter> _pasang(
  WidgetTester tester, {
  required String lokasi,
  _Fungsi? fungsi,
  _Repo? repo,
  Stream<List<Ujian>>? daftar,
  Stream<Ujian?>? ujian,
  Stream<List<Sesi>>? sesi,
  Pengguna? pengguna,
  double lebar = 390,
  bool tunggu = true,
}) async {
  tester.view.physicalSize = Size(lebar, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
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
        authProvider.overrideWith((ref) => Stream.value(null)),
        penggunaProvider.overrideWith((ref) => Stream.value(pengguna)),
        sesiSayaProvider.overrideWith((ref) => sesi ?? Stream.value(const <Sesi>[])),
        konteksSayaProvider.overrideWithValue(const AsyncData<KonteksSaya?>(null)),
        detakProvider.overrideWith((ref) => Stream.value(DateTime.utc(2027, 6, 1))),
        ujianTerbitProvider.overrideWith((ref) => daftar ?? Stream.value(const <Ujian>[])),
        ujianProvider.overrideWith((ref, id) => ujian ?? Stream.value(_ujian)),
        fungsiProvider.overrideWithValue(fungsi ?? _Fungsi(_data())),
        repoProvider.overrideWithValue(repo ?? _Repo()),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  // Lingkaran memuat tidak pernah berhenti berputar.
  await (tunggu ? tester.pumpAndSettle() : tester.pump());
  return router;
}

Stream<T> _gagal<T>() => Stream<T>.error(FirebaseException(plugin: 'cloud_firestore', code: _galatFirestore));

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('galat ramah', () {
    testWidgets('daftar tryout: pesan Indonesia tanpa galat mentah, dan Coba lagi', (tester) async {
      await _pasang(tester, lokasi: '/ujian', daftar: _gagal());
      expect(find.text(GalatBimbel.pesanPerKode[_galatFirestore] ?? GalatBimbel.pesanUmum), findsOneWidget);
      expect(find.textContaining('FirebaseException'), findsNothing);
      expect(find.textContaining('cloud_firestore'), findsNothing);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('detail tryout: pesan Indonesia tanpa galat mentah, dan Coba lagi', (tester) async {
      await _pasang(tester, lokasi: '/ujian/u1', ujian: _gagal());
      expect(find.text(GalatBimbel.pesanPerKode[_galatFirestore] ?? GalatBimbel.pesanUmum), findsOneWidget);
      expect(find.textContaining('cloud_firestore'), findsNothing);
      expect(find.text('Coba lagi'), findsOneWidget);
    });
  });

  testWidgets('daftar dan detail tryout selama luring: apa yang dimuat, lalu koneksinya disebut, lalu datanya', (tester) async {
    final belumTersambung = find.textContaining('Belum tersambung ke server.');
    for (final (lokasi, isi) in [('/ujian', 'Tryout Contoh'), ('/ujian/u1', 'Penalaran Umum')]) {
      final daftar = StreamController<List<Ujian>>();
      final ujian = StreamController<Ujian?>();
      final sesi = StreamController<List<Sesi>>();
      await _pasang(tester, lokasi: lokasi, daftar: daftar.stream, ujian: ujian.stream, sesi: sesi.stream, tunggu: false);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Memuat tryout'), findsOneWidget, reason: lokasi);
      expect(belumTersambung, findsNothing);
      await tester.pump(const Duration(seconds: 10));
      expect(belumTersambung, findsOneWidget, reason: lokasi);

      // Tryoutnya sudah terbaca, sesinya belum: masih memuat hal yang sama.
      daftar.add([_ujian]);
      ujian.add(_ujian);
      await tester.pump();
      await tester.pump();
      expect(find.text('Memuat tryout'), findsOneWidget, reason: lokasi);

      sesi.add(const []);
      await tester.pumpAndSettle();
      expect(find.text('Memuat tryout'), findsNothing);
      expect(belumTersambung, findsNothing);
      expect(find.textContaining(isi), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      // Tidak ditunggu: aliran yang tidak pernah didengar halaman ini tidak pernah selesai ditutup.
      for (final aliran in [daftar, ujian, sesi]) {
        unawaited(aliran.close());
      }
    }
  });

  testWidgets('tryout ditutup: pembahasan hanya bisa dibuka setelah dirilis admin', (tester) async {
    for (final dirilis in [false, true]) {
      final ujian = Ujian(
        id: 'u1',
        judul: 'Tryout Contoh',
        terbit: true,
        buka: DateTime.utc(2027, 1, 1),
        tutup: DateTime.utc(2027, 2, 1),
        pengaturan: PengaturanUjian(tampilkanPembahasan: dirilis),
      );
      await _pasang(tester, lokasi: '/ujian/u1', ujian: Stream.value(ujian), sesi: Stream.value(const [Sesi(id: 'u1_x', uid: 'x', ujianId: 'u1', selesai: true)]));
      expect(find.text('Lihat pembahasan'), dirilis ? findsOneWidget : findsNothing);
      expect(find.text('Kunci dan pembahasan belum dirilis panitia.'), dirilis ? findsNothing : findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  group('skor dan jumlah benar', () {
    const tutupLalu = 2;
    const tutupNanti = 7;
    const diproses = 'Skor sedang diproses panitia.';

    Ujian tryout({required int bulanTutup, MetodeSkor metode = MetodeSkor.irt, bool terbit = false, bool hasilSegera = true}) => Ujian(
      id: 'u1',
      judul: 'Tryout Contoh',
      terbit: true,
      buka: DateTime.utc(2027, 1, 1),
      tutup: DateTime.utc(2027, bulanTutup, 1),
      subtes: _ujian.subtes,
      jumlahSoal: const {'pu': 20},
      pengaturan: PengaturanUjian(hasilSegera: hasilSegera, metodeSkor: metode),
      skorDihitung: terbit ? DateTime.utc(2027, 2, 2) : null,
      skorMetode: metode,
    );

    Sesi sesi({double? skor, double? rata, int? kosong = 3}) => Sesi(
      id: 'u1_x',
      uid: 'x',
      ujianId: 'u1',
      selesai: true,
      subtesSelesai: const ['pu'],
      hasil: {'pu': HasilSubtes(benar: 12, jumlah: 20, kosong: kosong, skor: skor)},
      totalBenar: 12,
      skorRata: rata,
    );

    Future<void> pasang(WidgetTester tester, Ujian u, Sesi s) async {
      await tester.pumpWidget(const SizedBox());
      await _pasang(tester, lokasi: '/ujian/u1', ujian: Stream.value(u), sesi: Stream.value([s]));
    }

    testWidgets('IRT sebelum tutup: jumlah tampil, skor diproses setelah tutup', (tester) async {
      await pasang(tester, tryout(bulanTutup: tutupNanti), sesi());
      expect(find.text('12 benar, 5 salah, 3 kosong'), findsOneWidget);
      expect(find.text('Skor diproses setelah tryout ditutup.'), findsOneWidget);
      expect(find.text(diproses), findsNothing);
    });

    testWidgets('IRT sesudah tutup, belum terbit: diproses panitia, juga saat hasil segera tampil', (tester) async {
      for (final segera in [true, false]) {
        await pasang(tester, tryout(bulanTutup: tutupLalu, hasilSegera: segera), sesi());
        expect(find.text(diproses), findsOneWidget);
        expect(find.textContaining('Skor 6'), findsNothing);
      }
    });

    testWidgets('IRT terbit: skor, jumlahnya, dan label estimasi', (tester) async {
      await pasang(tester, tryout(bulanTutup: tutupLalu, terbit: true), sesi(skor: 612.4, rata: 612.4));
      expect(find.text('Skor 612'), findsOneWidget);
      expect(find.text('12 benar, 5 salah, 3 kosong'), findsOneWidget);
      expect(find.text('Estimasi skala UTBK, bukan skor resmi SNPMB.'), findsOneWidget);
      expect(find.text(diproses), findsNothing);
      expect(find.textContaining('berbobot'), findsNothing);
    });

    testWidgets('IRT terbit tanpa skor rata-rata: dijelaskan', (tester) async {
      await pasang(tester, tryout(bulanTutup: tutupLalu, terbit: true), sesi());
      expect(
        find.text(
          'Skor rata-rata tidak tersedia. Ini terjadi bila ada subtes yang pesertanya terlalu sedikit, atau bila ada subtes yang '
          'kamu kerjakan sesudah skor dihitung dan panitia belum menghitungnya lagi.',
        ),
        findsOneWidget,
      );
      expect(find.text('12/20 benar'), findsOneWidget);
    });

    testWidgets('bobot tanpa skor rata-rata, karena ada subtes yang dikerjakan sesudah skor dihitung: dijelaskan', (tester) async {
      await pasang(tester, tryout(bulanTutup: tutupLalu, metode: MetodeSkor.bobot, terbit: true), sesi(skor: 700));
      expect(
        find.text('Skor rata-rata tidak tersedia. Ada subtes yang kamu kerjakan sesudah skor dihitung, dan panitia belum menghitungnya lagi.'),
        findsOneWidget,
      );
      expect(find.text('Skor 700'), findsOneWidget);
    });

    testWidgets('tryout dibuka lagi: skor lama tidak tampil, kedua metode', (tester) async {
      for (final metode in MetodeSkor.values) {
        await pasang(tester, tryout(bulanTutup: tutupNanti, metode: metode, terbit: true), sesi(skor: 612.4, rata: 612.4));
        expect(find.textContaining('612'), findsNothing, reason: metode.name);
        expect(find.text('12/20 benar'), findsOneWidget, reason: metode.name);
      }
    });

    testWidgets('bobot: kalimat lama tetap', (tester) async {
      await pasang(tester, tryout(bulanTutup: tutupLalu, metode: MetodeSkor.bobot, hasilSegera: false), sesi());
      expect(find.text('Hasil tryout sedang diproses panitia.'), findsOneWidget);
      await pasang(tester, tryout(bulanTutup: tutupLalu, metode: MetodeSkor.bobot, terbit: true), sesi(skor: 700, rata: 700, kosong: null));
      expect(find.text('Skor berbobot tingkat kesulitan, skala 200-1000.'), findsOneWidget);
      expect(find.text('12 dari 20 benar'), findsOneWidget, reason: 'hasil lama tanpa jumlah kosong');
    });

    testWidgets('pesan sesudah mengumpulkan: benar, salah, kosong, dan kapan skornya diproses', (tester) async {
      Future<void> kumpulkan(MetodeSkor metode, ({int benar, int jumlah, int? kosong})? hasil) async {
        await tester.pumpWidget(const SizedBox());
        await _pasang(
          tester,
          lokasi: '/ujian/u1/kerjakan/pu',
          fungsi: _Fungsi(_data())..hasil = hasil,
          ujian: Stream.value(tryout(bulanTutup: tutupNanti, metode: metode)),
          lebar: 1280,
        );
        await tester.tap(find.byKey(const ValueKey('kumpulkan-dari-daftar')));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Kumpulkan').last);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
      }

      await kumpulkan(MetodeSkor.irt, (benar: 12, jumlah: 20, kosong: 3));
      expect(find.textContaining('Hasil: 12 benar, 5 salah, 3 kosong. Skor diproses setelah tryout ditutup.'), findsOneWidget);
      await kumpulkan(MetodeSkor.bobot, (benar: 12, jumlah: 20, kosong: 3));
      expect(find.textContaining('Hasil: 12 benar, 5 salah, 3 kosong.'), findsOneWidget);
      expect(find.textContaining('Skor diproses setelah'), findsNothing);
      await kumpulkan(MetodeSkor.irt, null);
      expect(find.textContaining('Hasil:'), findsNothing);
    });
  });

  group('percobaan admin', () {
    const admin = Pengguna(uid: 'x', nama: 'Bu Sari', email: 'sari@contoh.id', peran: Peran.admin);
    const siswa = Pengguna(uid: 'x', nama: 'Dewi', email: 'dewi@contoh.id', peran: Peran.siswa);
    final tombol = find.widgetWithText(OutlinedButton, 'Ulangi percobaan');
    Sesi sesi({bool uji = true, List<String> selesai = const [], String? aktif}) =>
        Sesi(id: 'u1_x', uid: 'x', ujianId: 'u1', uji: uji, subtesSelesai: selesai, subtesAktif: aktif);

    testWidgets('bisa diulang dari awal: jawaban tiap subtes yang sudah dimulai dihapus sesudah dikonfirmasi', (tester) async {
      final aliran = StreamController<List<Sesi>>();
      addTearDown(aliran.close);
      aliran.add([sesi(selesai: ['pu', 'pbm'], aktif: 'pk')]);
      final fungsi = _Fungsi(_data())..tolakSubtes.add('pbm');
      await _pasang(tester, lokasi: '/ujian/u1', pengguna: admin, sesi: aliran.stream, fungsi: fungsi);

      await tester.tap(tombol);
      await tester.pumpAndSettle();
      expect(find.text('Ulangi percobaan?'), findsOneWidget);
      expect(find.text('Jawaban percobaanmu di tryout ini dihapus. Data peserta tidak berubah.'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(fungsi.bantuan, isEmpty);

      // Gagal di tengah: alasannya tampil, dan menekan lagi melanjutkan sisanya.
      await tester.tap(tombol);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Ulangi'));
      await tester.pump();
      expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed, isNull, reason: 'tidak bisa ditekan dua kali');
      await tester.pumpAndSettle(const Duration(milliseconds: 60));
      expect(fungsi.bantuan, [('x', 'pu', AksiPengerjaan.ulangAwal)]);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);

      fungsi.tolakSubtes.clear();
      aliran.add([sesi(selesai: ['pbm'], aktif: 'pk')]);
      await tester.pumpAndSettle();
      await tester.tap(tombol);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Ulangi'));
      await tester.pumpAndSettle(const Duration(milliseconds: 60));
      expect([for (final b in fungsi.bantuan) b.$2], ['pu', 'pbm', 'pk']);

      aliran.add([sesi()]);
      await tester.pumpAndSettle();
      expect(find.text('Ulangi percobaan'), findsNothing, reason: 'tidak ada lagi yang bisa diulang');
    });

    testWidgets('tidak ditawarkan ke peserta, ke admin yang belum mencoba, dan untuk pengerjaan yang ikut dinilai', (tester) async {
      for (final (akun, daftar) in [
        (siswa, [sesi(uji: false, selesai: ['pu'])]),
        (admin, const <Sesi>[]),
        (admin, [sesi(uji: false, selesai: ['pu'])]),
      ]) {
        await _pasang(tester, lokasi: '/ujian/u1', pengguna: akun, sesi: Stream.value(daftar));
        expect(find.textContaining('Mode uji admin'), akun.admin ? findsOneWidget : findsNothing);
        expect(find.text('Ulangi percobaan'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  // Tanpa sesi, tryout yang sudah selesai tampil dengan tombol Mulai.
  group('sesi peserta belum terbaca', () {
    testWidgets('gagal: galat dengan Coba lagi, bukan tombol Mulai', (tester) async {
      for (final lokasi in ['/ujian', '/ujian/u1']) {
        await _pasang(tester, lokasi: lokasi, daftar: Stream.value([_ujian]), sesi: _gagal());
        expect(find.text('Coba lagi'), findsOneWidget, reason: lokasi);
        expect(find.text('Mulai'), findsNothing, reason: lokasi);
        expect(find.text('Tryout Contoh'), findsNothing, reason: lokasi);
      }
    });

    testWidgets('tryout draf ditolak rules: dibaca "tidak ditemukan"', (tester) async {
      await _pasang(
        tester,
        lokasi: '/ujian/draf',
        ujian: Stream.error(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied')),
      );
      expect(find.text('Tryout tidak ditemukan atau belum dibuka.'), findsOneWidget);
    });
  });

  // Mengulang permintaan yang ditolak server tidak menolong; halaman tryout menjelaskan keadaannya.
  group('ditolak server', () {
    for (final (nama, lokasi) in [('pengerjaan', '/ujian/u1/kerjakan/pu'), ('pembahasan', '/ujian/u1/pembahasan')]) {
      testWidgets('$nama: tombol ke halaman tryout, bukan Coba lagi', (tester) async {
        for (final kode in ['failed-precondition', 'permission-denied', 'not-found']) {
          final router = await _pasang(tester, lokasi: lokasi, fungsi: _Fungsi(_data())..galat = GalatBimbel(kode: kode, pesan: 'Tryout ini belum dibuka.'));
          expect(find.text('Tryout ini belum dibuka.'), findsOneWidget, reason: kode);
          expect(find.text('Coba lagi'), findsNothing, reason: kode);
          await tester.tap(find.text('Ke halaman tryout'));
          await tester.pumpAndSettle();
          expect(router.state.uri.path, '/ujian/u1', reason: kode);
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('$nama: gangguan jaringan bisa dicoba lagi', (tester) async {
        final fungsi = _Fungsi(_data())..galat = const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
        final router = await _pasang(tester, lokasi: lokasi, fungsi: fungsi);
        expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
        expect(find.text('Ke halaman tryout'), findsNothing);
        fungsi.galat = null;
        await tester.tap(find.text('Coba lagi'));
        await tester.pumpAndSettle();
        expect(find.text(GalatBimbel.pesanTakTerjangkau), findsNothing);
        expect(router.state.uri.path, lokasi);
      });
    }

    testWidgets('pembahasan tryout yang dokumennya tidak ada: tombol ke halaman tryout', (tester) async {
      final router = await _pasang(tester, lokasi: '/ujian/u1/pembahasan', ujian: Stream.value(null));
      expect(find.text('Tryout tidak ditemukan.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsNothing);
      await tester.tap(find.text('Ke halaman tryout'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/ujian/u1');
    });
  });

  group('pengerjaan', () {
    testWidgets('subtes tanpa soal: bilah atas dengan tombol kembali ke detail tryout', (tester) async {
      final router = await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', fungsi: _Fungsi(_data(jumlahSoal: 0)));
      expect(find.text('Subtes ini belum memiliki soal.'), findsOneWidget);
      expect(find.byType(AppBar), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/ujian/u1');
    });

    testWidgets('ponsel: Kumpulkan dari daftar soal menutup laci dan meminta konfirmasi yang sama', (tester) async {
      final fungsi = _Fungsi(_data());
      final router = await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', fungsi: fungsi);
      // Soal pertama: tombol Kumpulkan di bilah bawah belum ada.
      expect(find.text('Kumpulkan'), findsNothing);
      await tester.tap(find.byTooltip('Daftar soal'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('kumpulkan-dari-daftar')));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      expect(find.text('Kumpulkan Penalaran Umum?'), findsOneWidget);
      expect(find.textContaining('Belum dijawab: 3 soal.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Kumpulkan'));
      await tester.pumpAndSettle();
      expect(fungsi.dikumpulkan, ['pu']);
      expect(router.state.uri.path, '/ujian/u1');
    });

    testWidgets('ponsel: memilih nomor di daftar soal menutup laci tanpa pesan tombol Kumpulkan', (tester) async {
      await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu');
      await tester.tap(find.byTooltip('Daftar soal'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(Drawer), matching: find.text('3')));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      expect(find.text('Soal nomor 3'), findsOneWidget);
      expect(find.text('Gunakan tombol Kumpulkan untuk menyelesaikan subtes.'), findsNothing);
    });

    testWidgets('layar lebar: Kumpulkan di panel daftar soal, Batal tidak mengumpulkan', (tester) async {
      final fungsi = _Fungsi(_data());
      await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', fungsi: fungsi, lebar: 1280);
      await tester.tap(find.byKey(const ValueKey('kumpulkan-dari-daftar')));
      await tester.pumpAndSettle();
      expect(find.text('Kumpulkan Penalaran Umum?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(fungsi.dikumpulkan, isEmpty);
    });

    testWidgets('Kumpulkan menyebut nomor isian angka yang belum terbaca, bukan isian kata, dan tidak menahannya (A-221)', (tester) async {
      SoalPeserta isian(String id, {bool angka = true}) => SoalPeserta(id: id, tipe: TipeSoal.isian, teks: 'Soal $id', isianAngka: angka);
      final soal = [isian('kata', angka: false), isian('dua'), isian('ribuan'), isian('kosong'), isian('satuan'), isian('pecahan')];
      final fungsi = _Fungsi(_data(soal: soal, jawaban: const {'kata': 'dua', 'dua': 'dua', 'ribuan': '1.250', 'satuan': '5 cm', 'pecahan': '3 1/2'}));
      await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', fungsi: fungsi, lebar: 1280);
      await tester.tap(find.byKey(const ValueKey('kumpulkan-dari-daftar')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Belum terbaca sebagai angka: soal nomor 2 dan 5. Jawaban itu akan dinilai salah.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Kumpulkan').last);
      await tester.pumpAndSettle();
      expect(fungsi.dikumpulkan, ['pu']);

      await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', fungsi: _Fungsi(_data(soal: soal, jawaban: const {'kata': 'dua', 'dua': '2'})), lebar: 1280);
      await tester.tap(find.byKey(const ValueKey('kumpulkan-dari-daftar')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Terjawab: 2 dari 6 soal.'), findsOneWidget);
      expect(find.textContaining('Belum terbaca'), findsNothing);
    });

    testWidgets('ponsel: gagal simpan berupa ikon bertooltip, bukan tombol teks panjang; ketuk mencoba lagi', (tester) async {
      final repo = _Repo()..gagalSimpan = true;
      await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', repo: repo);
      await tester.tap(find.text('Pilihan A'));
      await tester.pumpAndSettle();
      final penanda = find.byKey(const ValueKey('gagal-simpan'));
      expect(penanda, findsOneWidget);
      expect(tester.widget(penanda), isA<IconButton>());
      expect(find.byTooltip('Gagal menyimpan. Coba lagi'), findsOneWidget);
      expect(find.text('Gagal menyimpan. Coba lagi'), findsNothing);
      expect(tester.takeException(), isNull);
      repo.gagalSimpan = false;
      await tester.tap(penanda);
      await tester.pumpAndSettle();
      expect(repo.disimpan, ['s1']);
      expect(penanda, findsNothing);
    });

    testWidgets('layar lebar: gagal simpan tetap tombol berlabel', (tester) async {
      final repo = _Repo()..gagalSimpan = true;
      await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', repo: repo, lebar: 1280);
      await tester.tap(find.text('Pilihan A'));
      await tester.pumpAndSettle();
      expect(find.text('Gagal menyimpan. Coba lagi'), findsOneWidget);
    });
  });

  group('batas pelanggaran', () {
    const terkumpul = 'Subtes dikumpulkan otomatis karena catatan pelanggaran mencapai batas.';

    Future<void> kejadian(WidgetTester tester) async {
      Pengawas.terakhir!.onPelanggaran('salin');
      await tester.pumpAndSettle();
    }

    testWidgets('subtes yang dibuka ulang: hitungannya mulai lagi dari nol, satu kejadian tidak mengumpulkan', (tester) async {
      final fungsi = _Fungsi(_diawasi(pelanggaran: 3, lain: {'pelanggaranAwal': 3}));
      await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', fungsi: fungsi);
      expect(find.byTooltip('Catatan pengawasan: 0 dari batas 3'), findsOneWidget);
      await kejadian(tester);
      expect(fungsi.dikumpulkan, isEmpty);
      expect(find.byTooltip('Catatan pengawasan: 1 dari batas 3'), findsOneWidget);
      expect(find.text('Tercatat: Mencoba menyalin (1 dari 3, subtes dikumpulkan otomatis jika mencapai batas).'), findsOneWidget);
      await kejadian(tester);
      expect(fungsi.dikumpulkan, isEmpty);
      await kejadian(tester);
      expect(fungsi.dikumpulkan, ['pu']);
      expect(find.textContaining(terkumpul), findsOneWidget);
    });

    testWidgets('belum pernah dibuka ulang: hitungan yang lama dilanjutkan', (tester) async {
      final fungsi = _Fungsi(_diawasi(pelanggaran: 2));
      await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', fungsi: fungsi);
      expect(find.byTooltip('Catatan pengawasan: 2 dari batas 3'), findsOneWidget);
      await kejadian(tester);
      expect(fungsi.dikumpulkan, ['pu']);
    });

    testWidgets('tanpa batas: semua catatan tetap disebut', (tester) async {
      await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', fungsi: _Fungsi(_diawasi(pelanggaran: 5, batas: 0, lain: {'pelanggaranAwal': 5})));
      expect(find.byTooltip('Catatan pengawasan: 5'), findsOneWidget);
    });

    testWidgets('ditutup server saat dilanjutkan: sebabnya disebut', (tester) async {
      for (final (lain, pesan) in [
        ({'status': 'waktuHabis', 'sebab': 'pelanggaran'}, terkumpul),
        ({'status': 'waktuHabis'}, 'Waktu subtes ini sudah habis. Jawaban yang tersimpan sudah dikumpulkan.'),
      ]) {
        final router = await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', fungsi: _Fungsi(_diawasi(pelanggaran: 3, lain: lain)));
        expect(router.state.uri.path, '/ujian/u1');
        expect(find.text(pesan), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('jawaban tidak hilang diam-diam', () {
    final spanduk = find.byKey(const ValueKey('koneksi-terputus'));

    Future<void> kumpulkan(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('kumpulkan-dari-daftar')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Kumpulkan').last);
      await tester.pump();
    }

    testWidgets('ketikan yang lebih baru tetap terkirim walau penyimpanan lama baru selesai', (tester) async {
      final repo = _Repo()..tahan = Completer<void>();
      final fungsi = _Fungsi(_data(isian: true));
      await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', repo: repo, fungsi: fungsi, lebar: 1280);
      await tester.enterText(find.byType(TextField), '1');
      await tester.pump(const Duration(milliseconds: 800)); // penyimpanan "1" berjalan
      await tester.enterText(find.byType(TextField), '12');
      repo.tahan!.complete(); // "1" selesai saat "12" masih menunggu jeda ketik
      await tester.pump(const Duration(milliseconds: 100));
      expect(repo.nilai, ['1']);
      await kumpulkan(tester);
      await tester.pumpAndSettle();
      expect(repo.nilai.last, '12');
      expect(fungsi.dikumpulkan, ['pu']);
    });

    testWidgets('luring: peserta diberi tahu, Kumpulkan ditahan, dan semuanya pulih saat tersambung', (tester) async {
      final repo = _Repo()..tahan = Completer<void>();
      final fungsi = _Fungsi(_data());
      final router = await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', repo: repo, fungsi: fungsi, lebar: 1280);
      await tester.tap(find.text('Pilihan A'));
      await tester.pump(const Duration(seconds: 2));
      expect(spanduk, findsNothing, reason: 'jeda pendek belum dianggap putus');
      await tester.pump(const Duration(seconds: 7));
      expect(spanduk, findsOneWidget);

      await kumpulkan(tester);
      await tester.pump(const Duration(seconds: 9));
      await tester.pump(const Duration(milliseconds: 500));
      expect(fungsi.dikumpulkan, isEmpty);
      expect(find.textContaining('Subtes belum dikumpulkan: 1 jawaban belum terkirim'), findsOneWidget);
      expect(find.text('Soal nomor 1'), findsOneWidget, reason: 'kembali ke soal, tidak membeku');

      repo.tahan!.complete();
      await tester.pumpAndSettle();
      expect(spanduk, findsNothing);
      await kumpulkan(tester);
      await tester.pumpAndSettle();
      expect(fungsi.dikumpulkan, ['pu']);
      expect(router.state.uri.path, '/ujian/u1');
    });

    testWidgets('waktu habis saat luring: dicoba lagi, dan waktu tambahan dari panitia membatalkannya', (tester) async {
      final repo = _Repo();
      final fungsi = _Fungsi(_data(sisa: Duration.zero))..gagalKumpul = true;
      await _pasangTanpaTunggu(tester, repo: repo, fungsi: fungsi);
      expect(find.textContaining('Pengumpulan dicoba lagi otomatis'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      expect(find.textContaining('Pengumpulan dicoba lagi otomatis'), findsOneWidget);

      repo.batas.add(DateTime.now().add(const Duration(minutes: 10)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Soal nomor 1'), findsOneWidget);
      fungsi.gagalKumpul = false;
      await tester.pump(const Duration(seconds: 5));
      expect(fungsi.dikumpulkan, isEmpty, reason: 'waktunya masih ada');
    });

    testWidgets('Back peramban bertanya dulu; Batal tetap di soal', (tester) async {
      final router = await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu');
      router.go('/ujian');
      await tester.pumpAndSettle();
      expect(find.text('Tinggalkan pengerjaan?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/ujian/u1/kerjakan/pu');
      router.go('/ujian');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tinggalkan'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/ujian');
    });
  });

  testWidgets('daftar soal: status tiap nomor terbaca pembaca layar', (tester) async {
    final pegangan = tester.ensureSemantics();
    await _pasang(tester, lokasi: '/ujian/u1/kerjakan/pu', lebar: 1280);
    await tester.tap(find.text('Pilihan A'));
    await tester.tap(find.widgetWithText(FilterChip, 'Ragu-ragu'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Soal 1, terjawab, ragu-ragu'), findsOneWidget);
    expect(find.bySemanticsLabel('Soal 2, belum dijawab'), findsOneWidget);
    pegangan.dispose();
  });
}

/// Seperti [_pasang] tanpa `pumpAndSettle`: layar menunggu memuat cincin yang tidak pernah diam.
Future<void> _pasangTanpaTunggu(WidgetTester tester, {required _Repo repo, required _Fungsi fungsi}) async {
  tester.view.physicalSize = const Size(1280, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        authProvider.overrideWith((ref) => Stream.value(null)),
        penggunaProvider.overrideWith((ref) => Stream<Pengguna?>.value(null)),
        fungsiProvider.overrideWithValue(fungsi),
        repoProvider.overrideWithValue(repo),
      ],
      child: const MaterialApp(home: HalamanPengerjaan(ujianId: 'u1', subtesId: 'pu')),
    ),
  );
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
