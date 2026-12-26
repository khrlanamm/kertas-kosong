import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart' show PendaftarProgram;
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/providers_bimbel.dart' show pembacaPendaftarDitolakProvider;
import 'package:portal/halaman/bimbel/admin/langkah_pemantauan.dart';
import 'package:portal/halaman/bimbel/admin/pemantauan/baris_pertemuan.dart';
import 'package:portal/halaman/bimbel/admin/pemantauan/penyedia.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/rute_bimbel/rute_path.dart';

import '../bantu/bantu_csv.dart';
import '../bantu/bantu_siklus.dart' show PembacaDitolakPalsu, PenjagaPendengar;
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_langkah.dart';
import '../bantu/bantu_telusur.dart';
import '../rute/bantu_rute.dart' show RiwayatPeramban;
import 'pendaftar/bantu_seleksi.dart' show buatPeserta;

// Tes langkah Pemantauan: hitungan kesiapan, tabel kehadiran (memuat malas, saring, CSV), reset kunci percobaan, keadaan
// memuat dan galat, dan tampilan pada empat ukuran layar dan dua skala teks.

/// 1 Maret 2027 12.00 WIB.
final DateTime _sekarang = DateTime.utc(2027, 3, 1, 5);
const String _pid = idProgramContoh;

Pertemuan _pt(
  String kelas,
  String mapel,
  int fase, {
  bool jadwal = true,
  bool dibuka = false,
  DateTime? absenSampai,
  int bukaKe = 0,
  String rekaman = '',
}) {
  final mulai = _sekarang.add(Duration(days: (fase - 1) * 14, hours: kelas == 'A' ? -1 : 2));
  return Pertemuan.dariMap('${kelas}_${mapel}_$fase', {
    'kelas': kelas,
    'mapel': mapel,
    'fase': fase,
    'judul': '',
    if (jadwal) 'mulai': ts(mulai),
    if (jadwal) 'selesai': ts(mulai.add(const Duration(hours: 2))),
    'linkRekaman': rekaman,
    'absenDibuka': dibuka,
    if (absenSampai != null) 'absenSampai': ts(absenSampai),
    'bukaKe': bukaKe,
  });
}

Absen _absen(String pertemuanId, String uid, {bool lintas = false, bool manual = false, int bonus = 0, int menit = 0}) => Absen.dariMap('${pertemuanId}_$uid', {
  'uid': uid,
  'programId': _pid,
  'pertemuanId': pertemuanId,
  'kelasAsal': lintas ? 'B' : 'A',
  'kelasPertemuan': 'A',
  'lintasKelas': lintas,
  'waktu': ts(_sekarang.add(Duration(minutes: menit))),
  'poinDasar': 10,
  'poinBonus': bonus,
  if (manual) 'manual': true,
});

Skor _skor(String uid, String nama, int poin) => Skor.dariMap(uid, {'nama': nama, 'kelas': 'A', 'poin': poin, 'hadir': 1});

/// Enam pertemuan (kelas A dan B, mapel pu dan ppu, fase 1 dan 2) dengan keadaan berbeda-beda.
List<Pertemuan> _daftar() => [
  _pt('A', 'pu', 1, bukaKe: 1, rekaman: 'https://youtu.be/abcdefghijk'),
  _pt('A', 'ppu', 1, dibuka: true, absenSampai: _sekarang.add(const Duration(hours: 1)), bukaKe: 1),
  _pt('B', 'pu', 1, bukaKe: 2),
  _pt('B', 'ppu', 1, jadwal: false),
  _pt('A', 'pu', 2),
  _pt('B', 'pu', 2, jadwal: false),
];

FakeRepoBimbel _repo({List<Pertemuan>? pertemuan, List<Meet>? meet, bool isiAbsen = true}) {
  final r = FakeRepoBimbel()
    ..isiProgram(_pid, programContoh())
    ..isiPertemuan(_pid, pertemuan ?? _daftar())
    ..isiMeet(_pid, meet ?? [Meet.dariMap('A_pu_1', {'tautan': 'https://meet.google.com/abc-defg-hij'}), Meet.dariMap('A_ppu_1', {'tautan': 'https://meet.google.com/xyz-defg-hij'}), Meet.dariMap('B_pu_1', {'tautan': ''})]);
  if (isiAbsen) {
    r
      ..isiAbsenPertemuan(_pid, 'A_pu_1', [_absen('A_pu_1', 'u1', menit: 1), _absen('A_pu_1', 'u2', lintas: true, menit: 2), _absen('A_pu_1', 'u3', manual: true, menit: 3)])
      ..isiAbsenPertemuan(_pid, 'A_ppu_1', [_absen('A_ppu_1', 'u1')])
      ..isiAbsenPertemuan(_pid, 'B_pu_1', const [])
      ..isiAbsenPertemuan(_pid, 'B_ppu_1', const [])
      ..isiAbsenPertemuan(_pid, 'A_pu_2', const [])
      ..isiAbsenPertemuan(_pid, 'B_pu_2', const []);
  }
  return r;
}

class _Unduhan {
  final List<({String nama, String isi, String mime})> berkas = [];

  Future<void> panggil(String nama, String isi, {String mime = 'text/plain'}) async => berkas.add((nama: nama, isi: isi, mime: mime));

  List<String> baris(int i) => berkas[i].isi.split('\n');
}

/// Pembaca pendaftar yang ditolak, berisi [daftar].
PembacaDitolakPalsu _ditolak(List<PendaftarProgram> daftar) {
  final p = PembacaDitolakPalsu(PenjagaPendengar()..akunMasuk = true)..isi(_pid, daftar);
  addTearDown(p.tutup);
  return p;
}

Future<GoRouter> _pasang(
  WidgetTester tester, {
  required FakeRepoBimbel repo,
  FakeFungsiBimbel? fungsi,
  PembacaDitolakPalsu? ditolak,
  _Unduhan? unduhan,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
  DateTime? sekarang,
  bool semuaFase = true,
}) async {
  aturLayar(tester, lebar, tinggi);
  addTearDown(repo.tutup);
  final pembacaDitolak = ditolak ?? _ditolak(const []);
  // Seperti di `rute.dart`: Pemantauan ada di navigator cangkang admin, layar QR dan halaman pertemuan di atas cangkang itu.
  final router = GoRouter(
    initialLocation: '/uji',
    routes: [
      ShellRoute(
        builder: (context, state, child) => child,
        routes: [GoRoute(path: '/uji', builder: (context, state) => const Scaffold(body: LangkahPemantauan(programId: _pid)))],
      ),
      GoRoute(path: '/pertemuan/:p/:s', builder: (context, state) => Scaffold(body: Text('Pertemuan palsu ${state.pathParameters['s']}'))),
      GoRoute(path: '/pertemuan/:p/:s/qr', builder: (context, state) => Scaffold(body: Text('Layar QR palsu ${state.pathParameters['s']}'))),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...overrideBimbel(repo: repo, fungsi: fungsi ?? FakeFungsiBimbel(), uid: uidAdminContoh, sekarang: sekarang ?? _sekarang),
        pembacaPendaftarDitolakProvider.overrideWithValue(pembacaDitolak),
        if (unduhan != null) pengunduhProvider.overrideWithValue(unduhan.panggil),
      ],
      child: MaterialApp.router(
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
  // Tabel mulai di fase hari ini (fase 1 pada [_sekarang]). Kebanyakan tes memeriksa semua pertemuan: pilih Semua fase.
  final saringFase = find.byType(DropdownButtonFormField<int?>);
  if (tunggu && semuaFase && saringFase.evaluate().isNotEmpty && find.byKey(const ValueKey('saring-fase-null')).evaluate().isEmpty) {
    await ketuk(tester, saringFase);
    await tester.tap(find.text('Semua fase').last);
    await tester.pumpAndSettle();
  }
  return router;
}

Finder _baris(String id) => find.byKey(ValueKey('baris-$id'));
Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

Future<void> _buka(WidgetTester tester, String id) => ketuk(tester, find.descendant(of: _baris(id), matching: find.byType(ListTile)));

void main() {
  setUpAll(siapkanLokal);

  group('ringkasan kesiapan', () {
    testWidgets('menghitung terjadwal, Meet, rekaman, dan absen pernah dibuka', (tester) async {
      await _pasang(tester, repo: _repo());
      expect(find.text('Kesiapan operasional'), findsOneWidget);
      expect(find.text('4 dari 6'), findsOneWidget, reason: 'terjadwal');
      expect(find.text('2 dari 6'), findsOneWidget, reason: 'Meet terisi (satu dokumen Meet kosong tidak dihitung)');
      expect(find.text('1 dari 6'), findsOneWidget, reason: 'rekaman');
      expect(find.text('3 dari 6'), findsOneWidget, reason: 'absen pernah dibuka');
    });

    testWidgets('galat membaca Meet tidak menghalangi layar: angka Meet tampil "-"', (tester) async {
      final repo = _repo();
      repo.gagal(KunciRepo.meet(_pid), GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
      await _pasang(tester, repo: repo);
      expect(find.text('-'), findsOneWidget);
      expect(find.text('4 dari 6'), findsOneWidget);
      expect(find.byType(BarisPertemuan), findsNWidgets(6));
    });

    testWidgets('program berakhir: hitungan Meet tidak tampil, karena tautannya sudah dihapus otomatis (A-219)', (tester) async {
      await _pasang(tester, repo: _repo(meet: const []), sekarang: DateTime.utc(2028));
      expect(find.text('Sudah ada tautan Meet'), findsNothing);
      expect(find.text('0 dari 6'), findsNothing);
      expect(find.text('Sudah ada rekaman'), findsOneWidget);

      await _pasang(tester, repo: _repo(meet: const []));
      expect(find.text('Sudah ada tautan Meet'), findsOneWidget, reason: 'program masih berjalan');
      expect(find.text('0 dari 6'), findsOneWidget);
    });
  });

  group('tabel kehadiran', () {
    testWidgets('yang berlangsung dan hari ini di atas, yang belum dijadwalkan di bawah (A-215); belum ada hitungan dimuat', (tester) async {
      await _pasang(tester, repo: _repo(pertemuan: _daftar().reversed.toList()));
      final judul = [for (final t in tester.widgetList<ListTile>(find.byType(ListTile))) (t.title as Text).data];
      expect(judul, [
        'Kelas A · Penalaran Umum · Fase 1',
        'Kelas A · Pengetahuan dan Pemahaman Umum · Fase 1',
        'Kelas B · Penalaran Umum · Fase 1',
        'Kelas A · Penalaran Umum · Fase 2',
        'Kelas B · Pengetahuan dan Pemahaman Umum · Fase 1',
        'Kelas B · Penalaran Umum · Fase 2',
      ]);
      expect(find.text('Hari ini'), findsNWidgets(3));
      for (final (id, status) in [('A_pu_1', 'Sedang berlangsung'), ('A_ppu_1', 'Absen terbuka'), ('B_pu_1', 'Terjadwal')]) {
        expect(find.descendant(of: _baris(id), matching: find.text(status)), findsOneWidget);
      }
      expect(find.text('Hitungan belum dimuat'), findsNWidgets(6));
      expect(find.text('Belum dijadwalkan'), findsNWidgets(4), reason: 'teks jadwal dan label status, dua pertemuan');
    });

    testWidgets('membuka baris memuat hitungan hanya untuk baris itu', (tester) async {
      await _pasang(tester, repo: _repo());
      await _buka(tester, 'A_pu_1');
      expect(find.text('Hadir 3 · Lintas kelas 1 · Manual 1'), findsOneWidget);
      expect(find.text('Dicatat manual'), findsOneWidget);
      expect(find.text('Hitungan belum dimuat'), findsNWidgets(5));
    });

    testWidgets('rincian baris pertemuan yang digeser memuat jadwal semula dan alasannya (A-207)', (tester) async {
      final mulai = _sekarang.add(const Duration(days: 3));
      final semula = _sekarang.add(const Duration(days: 1));
      final digeser = Pertemuan.dariMap('A_pu_1', {
        'kelas': 'A',
        'mapel': 'pu',
        'fase': 1,
        'mulai': ts(mulai),
        'selesai': ts(mulai.add(const Duration(hours: 2))),
        'riwayatJadwal': [
          {
            'mulaiLama': ts(semula),
            'selesaiLama': ts(semula.add(const Duration(hours: 2))),
            'mulaiBaru': ts(mulai),
            'selesaiBaru': ts(mulai.add(const Duration(hours: 2))),
            'alasan': 'Tentor sakit.',
            'olehPeran': 'fasilitator',
            'pada': ts(_sekarang),
          },
        ],
      });
      await _pasang(tester, repo: _repo(pertemuan: [digeser, _pt('B', 'pu', 1)]));
      await _buka(tester, 'A_pu_1');
      Finder diBaris(String id, String teks) => find.descendant(of: _baris(id), matching: find.textContaining(teks));
      expect(diBaris('A_pu_1', 'Jadwal digeser'), findsOneWidget);
      expect(diBaris('A_pu_1', 'Semula Selasa, 2 Maret 2027, 12.00 sampai 14.00'), findsOneWidget);
      expect(diBaris('A_pu_1', 'Alasan: Tentor sakit.'), findsOneWidget);
      await _buka(tester, 'B_pu_1');
      expect(diBaris('B_pu_1', 'Jadwal digeser'), findsNothing);
    });

    testWidgets('Muat hitungan membaca semua pertemuan berurutan dengan kemajuan; yang macet kena batas waktu', (tester) async {
      // B_pu_1 (urutan ke-3) tidak pernah dijawab: pembacaan berikutnya menunggu, jadi bacaan memang berurutan.
      final repo = _repo(isiAbsen: false)
        ..isiAbsenPertemuan(_pid, 'A_pu_1', [_absen('A_pu_1', 'u1')])
        ..isiAbsenPertemuan(_pid, 'A_ppu_1', [_absen('A_ppu_1', 'u1'), _absen('A_ppu_1', 'u2')])
        ..isiAbsenPertemuan(_pid, 'B_ppu_1', const [])
        ..isiAbsenPertemuan(_pid, 'A_pu_2', const [])
        ..isiAbsenPertemuan(_pid, 'B_pu_2', const []);
      await _pasang(tester, repo: repo);
      await ketuk(tester, _tombol('Muat hitungan'));
      await tester.pump();
      expect(find.text('Memuat hitungan: 2 dari 6 pertemuan'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(_tombol('Muat hitungan')).onPressed, isNull, reason: 'tombol mati selama proses');
      expect(find.text('Hadir 1 · Lintas kelas 0 · Manual 0'), findsOneWidget);
      await tester.pump(const Duration(seconds: 26));
      await tester.pumpAndSettle();
      expect(find.textContaining('Memuat hitungan:'), findsNothing);
      expect(find.text('Hitungan gagal dimuat'), findsOneWidget);
      expect(find.text('Hadir 2 · Lintas kelas 0 · Manual 0'), findsOneWidget);
      expect(find.text('Hadir 0 · Lintas kelas 0 · Manual 0'), findsNWidgets(3));
      expect(find.textContaining('Sebagian hitungan belum bisa dimuat'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(_tombol('Muat hitungan')).onPressed, isNotNull);
    });

    testWidgets('galat membaca satu baris tampil di baris itu dengan Coba lagi', (tester) async {
      final repo = _repo();
      repo.gagal(KunciRepo.absenPertemuan(_pid, 'A_pu_1'), GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
      await _pasang(tester, repo: repo);
      await _buka(tester, 'A_pu_1');
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      repo.isiAbsenPertemuan(_pid, 'A_pu_1', [_absen('A_pu_1', 'u1')]);
      await ketuk(tester, find.text('Coba lagi'));
      expect(find.text('Hadir 1 · Lintas kelas 0 · Manual 0'), findsOneWidget);
    });

    testWidgets('saring menurut fase, kelas, dan mapel', (tester) async {
      await _pasang(tester, repo: _repo());
      Future<void> pilih(String kunci, String teks) async {
        await ketuk(tester, find.byKey(ValueKey(kunci)));
        await tester.tap(find.text(teks).last);
        await tester.pumpAndSettle();
      }

      await pilih('saring-fase-null', 'Fase 2');
      expect(find.byType(BarisPertemuan), findsNWidgets(2));
      await pilih('saring-kelas-null', 'Kelas A');
      expect(find.byType(BarisPertemuan), findsOneWidget);
      expect(find.text('Kelas A · Penalaran Umum · Fase 2'), findsOneWidget);
      await pilih('saring-fase-2', 'Semua fase');
      expect(find.byType(BarisPertemuan), findsNWidgets(3));
      await pilih('saring-mapel-null', 'Pengetahuan dan Pemahaman Umum');
      expect(find.byType(BarisPertemuan), findsOneWidget);
      await pilih('saring-kelas-A', 'Kelas B');
      expect(find.byType(BarisPertemuan), findsOneWidget);
      expect(find.text('Kelas B · Pengetahuan dan Pemahaman Umum · Fase 1'), findsOneWidget);
      await pilih('saring-mapel-ppu', 'Semua mapel');
      await pilih('saring-fase-null', 'Fase 2');
      expect(find.byType(BarisPertemuan), findsOneWidget);
      expect(find.text('Kelas B · Penalaran Umum · Fase 2'), findsOneWidget);
    });

    testWidgets('pilihan Mapel memakai urutan mapel program, bukan abjad kodenya (A-215)', (tester) async {
      await _pasang(tester, repo: _repo(pertemuan: [for (final m in ['lbe', 'ppu', 'pu']) _pt('A', m, 1)]));
      final pilihan = tester.widget<DropdownButton<String?>>(find.descendant(of: find.byKey(const ValueKey('saring-mapel-null')), matching: find.byType(DropdownButton<String?>)));
      expect([for (final i in pilihan.items!) i.value], [null, 'pu', 'ppu', 'lbe']);
    });

    group('yang belum lengkap (A-215)', () {
      Finder diBaris(String id, String teks) => find.descendant(of: _baris(id), matching: find.text(teks));
      // 3 Maret 2027 12.00 WIB: semua fase 1 sudah selesai, fase 2 belum mulai.
      final lusa = _sekarang.add(const Duration(days: 2));

      testWidgets('ditulis di barisnya, dan filternya menghitung yang tampil', (tester) async {
        await _pasang(tester, repo: _repo(), sekarang: lusa);
        expect(diBaris('A_pu_1', 'Rekaman belum ada. Absen belum pernah dibuka.'), findsNothing, reason: 'sudah lengkap');
        expect(diBaris('A_ppu_1', 'Rekaman belum ada.'), findsOneWidget);
        expect(diBaris('B_pu_1', 'Rekaman belum ada.'), findsOneWidget);
        expect(diBaris('A_pu_2', 'Meet belum ada.'), findsOneWidget);

        await ketuk(tester, find.text('Belum lengkap (3)'));
        expect(find.byType(BarisPertemuan), findsNWidgets(3));
        expect(_baris('A_pu_1'), findsNothing);
        expect(_baris('B_ppu_1'), findsNothing, reason: 'belum dijadwalkan sudah tertulis di statusnya');

        await ketuk(tester, find.byKey(const ValueKey('saring-kelas-null')));
        await tester.tap(find.text('Kelas B').last);
        await tester.pumpAndSettle();
        expect(find.text('Belum lengkap (1)'), findsOneWidget, reason: 'jumlahnya mengikuti filter lain');
        expect(find.byType(BarisPertemuan), findsOneWidget);
        await ketuk(tester, find.text('Belum lengkap (1)'));
        expect(find.byType(BarisPertemuan), findsNWidgets(3));
      });

      testWidgets('tautan Meet belum terbaca, atau program sudah berakhir: Meet tidak disebut kurang', (tester) async {
        final repo = _repo();
        repo.gagal(KunciRepo.meet(_pid), GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
        await _pasang(tester, repo: repo, sekarang: lusa);
        expect(find.textContaining('Meet belum ada'), findsNothing);
        expect(find.text('Belum lengkap (2)'), findsOneWidget);

        // Ditandai selesai sebelum pertemuan terakhirnya: semua tautan Meet sudah dihapus otomatis.
        final selesai = _repo(meet: const [])..isiProgram(_pid, programUbah(timpa: {'status': 'selesai'}));
        await _pasang(tester, repo: selesai, sekarang: lusa);
        expect(find.textContaining('Meet belum ada'), findsNothing);
        expect(find.text('Belum lengkap (2)'), findsOneWidget, reason: 'A_pu_2 yang belum mulai tidak ikut dihitung');
      });
    });

    group('fase awal', () {
      List<String?> judul(WidgetTester tester) => [for (final t in tester.widgetList<ListTile>(find.byType(ListTile))) (t.title as Text).data];

      testWidgets('mulai di fase hari ini (WIB), ditandai di pilihan; Semua fase menampilkan semuanya', (tester) async {
        await _pasang(tester, repo: _repo(), semuaFase: false);
        expect(find.byKey(const ValueKey('saring-fase-1')), findsOneWidget);
        expect(find.byType(BarisPertemuan), findsNWidgets(4));
        expect(judul(tester).every((j) => j!.endsWith('Fase 1')), isTrue);
        expect(find.text('Fase 1 (hari ini)'), findsOneWidget);
        await ketuk(tester, find.byKey(const ValueKey('saring-fase-1')));
        await tester.tap(find.text('Semua fase').last);
        await tester.pumpAndSettle();
        expect(find.byType(BarisPertemuan), findsNWidgets(6));
      });

      testWidgets('batas hari memakai WIB: 15 Maret 00.10 WIB (14 Maret UTC) sudah fase 2', (tester) async {
        await _pasang(tester, repo: _repo(), semuaFase: false, sekarang: DateTime.utc(2027, 3, 14, 17, 10));
        expect(find.byKey(const ValueKey('saring-fase-2')), findsOneWidget);
        expect(find.byType(BarisPertemuan), findsNWidgets(2));
      });

      testWidgets('14 Maret 23.50 WIB masih fase 1', (tester) async {
        await _pasang(tester, repo: _repo(), semuaFase: false, sekarang: DateTime.utc(2027, 3, 14, 16, 50));
        expect(find.byKey(const ValueKey('saring-fase-1')), findsOneWidget);
      });

      testWidgets('di luar semua fase, atau fase hari ini tanpa pertemuan: semua fase', (tester) async {
        await _pasang(tester, repo: _repo(), semuaFase: false, sekarang: DateTime.utc(2027, 5, 1, 5));
        expect(find.byKey(const ValueKey('saring-fase-null')), findsOneWidget);
        expect(find.byType(BarisPertemuan), findsNWidgets(6));
        expect(find.textContaining('(hari ini)'), findsNothing);

        await _pasang(tester, repo: _repo(), semuaFase: false, sekarang: DateTime.utc(2027, 4, 1, 5));
        expect(find.byKey(const ValueKey('saring-fase-null')), findsOneWidget, reason: 'fase 3 berjalan tetapi tidak punya pertemuan di tabel');
        expect(find.byType(BarisPertemuan), findsNWidgets(6));
      });
    });

    testWidgets('saringan tanpa hasil menampilkan keadaan kosong dan mematikan tombol', (tester) async {
      final repo = _repo(pertemuan: [_pt('A', 'pu', 1), _pt('B', 'ppu', 2)]);
      await _pasang(tester, repo: repo);
      await ketuk(tester, find.byKey(const ValueKey('saring-kelas-null')));
      await tester.tap(find.text('Kelas A').last);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const ValueKey('saring-fase-null')));
      await tester.tap(find.text('Fase 2').last);
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada pertemuan yang cocok'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(_tombol('Muat hitungan')).onPressed, isNull);
    });

    group('jalan ke layar QR dan halaman pertemuan (A-215)', () {
      Finder tombolDi(String id, String teks) => find.descendant(of: _baris(id), matching: _tombol(teks));

      testWidgets('Buka layar QR ada di setiap pertemuan yang sudah dijadwalkan, apa pun keadaan absennya', (tester) async {
        final lewat = _pt('B', 'ppu', 1, dibuka: true, absenSampai: _sekarang.subtract(const Duration(minutes: 5)), bukaKe: 1);
        final router = await _pasang(tester, repo: _repo(pertemuan: [..._daftar().where((p) => p.id != 'B_ppu_1'), lewat]));
        expect(find.text('Absen terbuka'), findsOneWidget, reason: 'yang batas absennya sudah lewat dianggap tertutup');
        expect(find.text('Absen terbuka sekarang'), findsOneWidget, reason: 'ringkasan');
        for (final id in ['A_pu_1', 'B_pu_1', 'B_ppu_1', 'A_pu_2', 'B_pu_2', 'A_ppu_1']) {
          await _buka(tester, id);
        }
        for (final id in ['A_pu_1', 'B_pu_1', 'B_ppu_1', 'A_pu_2']) {
          expect(tester.widget(tombolDi(id, 'Buka layar QR')), isA<OutlinedButton>(), reason: id);
        }
        expect(tester.widget(tombolDi('A_ppu_1', 'Buka layar QR')), isA<FilledButton>(), reason: 'absennya sedang terbuka');
        expect(tombolDi('B_pu_2', 'Buka layar QR'), findsNothing, reason: 'belum dijadwalkan');
        expect(tombolDi('B_pu_2', 'Lihat pertemuan'), findsOneWidget);

        await ketuk(tester, tombolDi('B_pu_1', 'Buka layar QR'));
        expect(router.state.uri.path, Rute.qrAbsen(_pid, 'B_pu_1'));
        expect(find.text('Layar QR palsu B_pu_1'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        await ketuk(tester, tombolDi('B_pu_2', 'Lihat pertemuan'));
        expect(router.state.uri.path, Rute.pertemuan(_pid, 'B_pu_2'));
        expect(find.text('Pertemuan palsu B_pu_2'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
        await ketuk(tester, tombolDi('B_pu_2', 'Kelola materi'));
        expect(router.state.uri.path, Rute.kelolaMateri(_pid, 'B_pu_2'));
      });

      for (final lewatBrowser in [false, true]) {
        testWidgets('kembali dari layar QR ${lewatBrowser ? 'lewat Back browser' : 'lewat panah kembali'} memuat ulang hitungan yang sudah tampil, dan hanya itu', (tester) async {
          final riwayat = RiwayatPeramban(tester);
          final repo = _repo()..gagal(KunciRepo.absenPertemuan(_pid, 'B_pu_1'), GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
          final router = await _pasang(tester, repo: repo);
          Future<void> pulangPergi(String id) async {
            await ketuk(tester, tombolDi(id, 'Buka layar QR'));
            expect(find.text('Layar QR palsu $id'), findsOneWidget);
            repo
              ..isiAbsenPertemuan(_pid, 'A_pu_1', [_absen('A_pu_1', 'u1')])
              ..isiAbsenPertemuan(_pid, 'B_pu_1', [_absen('B_pu_1', 'u1')]);
            if (lewatBrowser) {
              await riwayat.kembali(router);
            } else {
              router.pop();
            }
            await tester.pumpAndSettle();
            expect(find.text('Layar QR palsu $id'), findsNothing);
          }

          await _buka(tester, 'A_pu_1');
          await _buka(tester, 'B_pu_1');
          expect(find.text('Hadir 3 · Lintas kelas 1 · Manual 1'), findsOneWidget);
          await pulangPergi('A_pu_1');
          expect(find.text('Hadir 1 · Lintas kelas 0 · Manual 0'), findsOneWidget);
          await pulangPergi('B_pu_1');
          expect(find.text('Hitungan gagal dimuat'), findsOneWidget, reason: 'yang gagal menunggu Coba lagi');

          // Perubahan sesudah itu tidak dibaca sendiri: hanya sepulang dari layar QR.
          repo.isiAbsenPertemuan(_pid, 'A_pu_1', const []);
          await ketuk(tester, tombolDi('A_pu_1', 'Lihat pertemuan'));
          router.pop();
          await tester.pumpAndSettle();
          expect(find.text('Hadir 1 · Lintas kelas 0 · Manual 0'), findsOneWidget);
        });
      }
    });

    testWidgets('lebih dari 300 absen: hitungan ditandai terpotong', (tester) async {
      final banyak = [for (var i = 0; i < 300; i++) _absen('A_pu_1', 'u$i')];
      final repo = _repo(pertemuan: [_pt('A', 'pu', 1)], isiAbsen: false)..isiAbsenPertemuan(_pid, 'A_pu_1', banyak);
      await _pasang(tester, repo: repo);
      await _buka(tester, 'A_pu_1');
      expect(find.text('300+'), findsOneWidget);
      expect(find.textContaining('Hanya 300 absen pertama'), findsOneWidget);
    });
  });

  group('ekspor CSV', () {
    testWidgets('CSV pertemuan: satu baris per pertemuan dengan hitungan', (tester) async {
      final unduh = _Unduhan();
      await _pasang(tester, repo: _repo(), unduhan: unduh);
      await ketuk(tester, _tombol('Unduh CSV pertemuan'));
      expect(unduh.berkas, hasLength(1));
      expect(unduh.berkas.single.nama, 'pertemuan-Bimbel-UTBK-Angkatan-Contoh.csv');
      expect(unduh.berkas.single.mime, 'text/csv');
      final baris = unduh.baris(0);
      expect(baris, hasLength(7));
      expect(baris.first, 'Kelas;Mapel;Fase;Judul;Mulai (WIB);Selesai (WIB);Status;Absen pernah dibuka;Hadir;Lintas kelas;Manual');
      expect(baris[1], startsWith('A;Penalaran Umum;1;;2027-03-01 11:00;2027-03-01 13:00;'), reason: 'tanggal yang bisa diurutkan di Excel');
      expect(baris[1], endsWith(';Ya;3;1;1'));
      expect(baris[2], contains(';Absen terbuka;Ya;1;0;0'));
      expect(baris[3], endsWith(';Ya;0;0;0'));
      expect(baris[4], contains(';Terjadwal;Tidak;0;0;0'));
      expect(baris[5], contains(';Belum dijadwalkan;Tidak;0;0;0'));
    });

    testWidgets('kedua berkas diurut menurut waktu mulai, tidak bergantung pada jam mengunduh (A-215)', (tester) async {
      final unduh = _Unduhan();
      await _pasang(tester, repo: _repo(pertemuan: _daftar().reversed.toList()), unduhan: unduh, sekarang: _sekarang.add(const Duration(days: 2)));
      await ketuk(tester, _tombol('Unduh CSV pertemuan'));
      await ketuk(tester, _tombol('Unduh CSV kehadiran'));
      List<String> kunci(int i) => [for (final b in unduh.baris(i).skip(1)) b.split(';').take(3).join(' ')];
      const ppu = 'Pengetahuan dan Pemahaman Umum';
      expect(kunci(0), ['A Penalaran Umum 1', 'A $ppu 1', 'B Penalaran Umum 1', 'A Penalaran Umum 2', 'B $ppu 1', 'B Penalaran Umum 2']);
      expect(kunci(1), ['A Penalaran Umum 1', 'A Penalaran Umum 1', 'A Penalaran Umum 1', 'A $ppu 1']);
    });

    testWidgets('CSV pertemuan mengikuti saringan dan memuat yang belum terbaca lebih dulu', (tester) async {
      final unduh = _Unduhan();
      await _pasang(tester, repo: _repo(), unduhan: unduh);
      await ketuk(tester, find.byKey(const ValueKey('saring-fase-null')));
      await tester.tap(find.text('Fase 2').last);
      await tester.pumpAndSettle();
      await ketuk(tester, _tombol('Unduh CSV pertemuan'));
      expect(unduh.baris(0), hasLength(3));
      expect(unduh.baris(0).skip(1).every((b) => b.contains(';2;')), isTrue);
    });

    testWidgets('Unduh CSV kehadiran: per peserta per pertemuan dengan identitas, waktu yang bisa diurutkan, dan sel berbahaya diberi tanda petik', (tester) async {
      final unduh = _Unduhan();
      final repo = _repo()
        ..isiPeringkat(_pid, [_skor('u1', 'Siti A.', 30), _skor('u2', '=HYPERLINK("x")', 20)])
        ..isiPendaftarProgram(_pid, [
          buatPeserta('u1', nama: 'Siti Aminah', status: 'diterima', kelas: 'A', sekolah: 'SMAN 1 Contoh'),
          buatPeserta('u2', nama: '=HYPERLINK("x")', status: 'diterima', kelas: 'B'),
          buatPeserta('u3', nama: 'Siti Anjani', status: 'menunggu'),
        ]);
      await _pasang(tester, repo: repo, unduhan: unduh);
      await ketuk(tester, _tombol('Unduh CSV kehadiran'));
      expect(unduh.berkas.single.nama, 'kehadiran-Bimbel-UTBK-Angkatan-Contoh.csv');
      final baris = unduh.baris(0);
      expect(
        baris.first,
        'Kelas pertemuan;Mapel;Fase;Nama lengkap;Email;Sekolah atau kampus;Nama di papan;Kelas peserta;Lintas kelas;Cara hadir;Waktu hadir (WIB);Poin dasar;Poin bonus',
      );
      // 3 absen A_pu_1 + 1 absen A_ppu_1.
      expect(baris, hasLength(5));
      // Catatan absen kelas tidak menyimpan apakah orangnya memindai QR atau mengetik kode.
      expect(baris[1], 'A;Penalaran Umum;1;Siti Aminah;u1@contoh.id;SMAN 1 Contoh;Siti A.;A;Tidak;QR atau kode;2027-03-01 12:01;10;0');
      expect(baris[2], contains(';"\'=HYPERLINK(""x"")";u2@contoh.id;SMA Contoh 1;"\'=HYPERLINK(""x"")";B;Ya;QR atau kode;'));
      expect(
        baris[3],
        'A;Penalaran Umum;1;Siti Anjani;u3@contoh.id;SMA Contoh 1;Bukan peserta lagi;A;Tidak;Dicatat panitia;2027-03-01 12:03;10;0',
        reason: 'kembali menunggu, jadi skornya sudah dihapus server',
      );
      expect(baris[4], contains('Pengetahuan dan Pemahaman Umum;1;Siti Aminah;'));
      expect(baris.join('\n'), isNot(contains('uid')), reason: 'uid tidak ikut diekspor');
    });

    testWidgets('yang ditolak sesudah hadir tetap bernama lengkap; daftar yang ditolak hanya dibaca bila ada yang belum dikenal (A-217)', (tester) async {
      final unduh = _Unduhan();
      final ditolak = _ditolak([buatPeserta('u3', nama: 'Siti Anjani', status: 'ditolak'), buatPeserta('u9', nama: 'Tidak Pernah Hadir', status: 'ditolak')]);
      final repo = _repo()
        ..isiPeringkat(_pid, [_skor('u1', 'Siti A.', 30), _skor('u2', 'Budi S.', 20)])
        ..isiPendaftarProgram(_pid, [
          buatPeserta('u1', nama: 'Siti Aminah', status: 'diterima', kelas: 'A'),
          buatPeserta('u2', nama: 'Budi Santoso', status: 'diterima', kelas: 'B'),
        ]);
      await _pasang(tester, repo: repo, ditolak: ditolak, unduhan: unduh);
      await ketuk(tester, _tombol('Unduh CSV kehadiran'));
      List<(String?, String?, String?)> isi(int i) => [for (final b in petaCsv(unduh.berkas[i].isi)) (b['Nama lengkap'], b['Email'], b['Nama di papan'])];
      const anjani = ('Siti Anjani', 'u3@contoh.id', 'Bukan peserta lagi');
      expect(isi(0), [
        ('Siti Aminah', 'u1@contoh.id', 'Siti A.'),
        ('Budi Santoso', 'u2@contoh.id', 'Budi S.'),
        anjani,
        ('Siti Aminah', 'u1@contoh.id', 'Siti A.'),
      ]);
      expect(ditolak.penjaga.dibuka, ['ditolak:$_pid']);

      // Semua yang hadir sudah dikenal: tanpa pembacaan tambahan.
      repo.isiPendaftarProgram(_pid, [
        for (final (i, nama) in const ['Siti Aminah', 'Budi Santoso', 'Siti Anjani'].indexed) buatPeserta('u${i + 1}', nama: nama, status: 'diterima', kelas: 'A'),
      ]);
      await ketuk(tester, _tombol('Unduh CSV kehadiran'));
      expect(isi(1)[2], ('Siti Anjani', 'u3@contoh.id', '(tanpa nama)'), reason: 'diterima lagi, skornya belum dihitung ulang');
      expect(ditolak.penjaga.dibuka, hasLength(1));
    });

    testWidgets('nama lengkap yang gagal dimuat: kehadiran tetap diunduh dengan nama papan, dan admin diberi tahu', (tester) async {
      final unduh = _Unduhan();
      final repo = _repo()
        ..isiPeringkat(_pid, [_skor('u1', 'Siti A.', 30)])
        ..gagal(KunciRepo.pendaftarProgram(_pid), GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      await _pasang(tester, repo: repo, unduhan: unduh);
      await ketuk(tester, _tombol('Unduh CSV kehadiran'));
      final pertama = petaCsv(unduh.berkas.single.isi).first;
      expect([pertama['Nama lengkap'], pertama['Email'], pertama['Sekolah atau kampus'], pertama['Nama di papan']], ['', '', '', 'Siti A.']);
      expect(find.text('Berkas diunduh, tetapi nama peserta belum bisa dimuat.'), findsOneWidget);
    });

    testWidgets('hadir pada menit yang sama diurut menurut nama lengkap', (tester) async {
      final unduh = _Unduhan();
      final repo = _repo(pertemuan: [_pt('A', 'pu', 1)], isiAbsen: false)
        ..isiAbsenPertemuan(_pid, 'A_pu_1', [_absen('A_pu_1', 'u1'), _absen('A_pu_1', 'u2')])
        ..isiPeringkat(_pid, [_skor('u1', 'Muhammad R.', 30), _skor('u2', 'Muhammad R.', 20)])
        ..isiPendaftarProgram(_pid, [
          buatPeserta('u1', nama: 'Muhammad Rizky', status: 'diterima', kelas: 'A'),
          buatPeserta('u2', nama: 'Muhammad Rafi', status: 'diterima', kelas: 'A'),
        ]);
      await _pasang(tester, repo: repo, unduhan: unduh);
      await ketuk(tester, _tombol('Unduh CSV kehadiran'));
      expect([for (final b in petaCsv(unduh.berkas.single.isi)) b['Email']], ['u2@contoh.id', 'u1@contoh.id']);
    });

    testWidgets('Unduh CSV kehadiran tanpa satu pun absen tidak mengunduh', (tester) async {
      final unduh = _Unduhan();
      final repo = _repo(pertemuan: [_pt('A', 'pu', 1)], isiAbsen: false)..isiAbsenPertemuan(_pid, 'A_pu_1', const []);
      await _pasang(tester, repo: repo, unduhan: unduh);
      await ketuk(tester, _tombol('Unduh CSV kehadiran'));
      expect(unduh.berkas, isEmpty);
      expect(find.text('Belum ada kehadiran untuk diunduh.'), findsOneWidget);
    });

    testWidgets('unduh yang tidak didukung menampilkan pesan, bukan crash', (tester) async {
      // Tanpa override pengunduh: di tes (bukan web) fungsi asli melempar UnsupportedError.
      await _pasang(tester, repo: _repo());
      await ketuk(tester, _tombol('Unduh CSV pertemuan'));
      expect(find.text('Unduh berkas hanya tersedia di versi web.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('reset kunci percobaan', () {
    testWidgets('setelah konfirmasi, semua peserta di pertemuan itu direset; tidak ada isian ID (A-215)', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPresensi, {'direset': 3}, aksi: Kontrak.aksiKelolaPresensiResetCoba);
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      await _buka(tester, 'A_pu_1');
      await ketuk(tester, find.text('Reset kunci percobaan'));
      expect(find.text('Reset kunci percobaan?'), findsOneWidget);
      expect(
        find.text('Kelas A · Penalaran Umum · Fase 1. Semua peserta yang terkunci karena terlalu banyak salah memasukkan kode bisa langsung mencoba lagi.'),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
      expect(fungsi.panggilanUntuk(Kontrak.callableKelolaPresensi, aksi: Kontrak.aksiKelolaPresensiResetCoba), isEmpty, reason: 'belum dikirim sebelum konfirmasi');
      await ketuk(tester, find.text('Reset kunci'));
      final p = fungsi.panggilanUntuk(Kontrak.callableKelolaPresensi, aksi: Kontrak.aksiKelolaPresensiResetCoba).single;
      expect(p.data['programId'], _pid);
      expect(p.data['pertemuanId'], 'A_pu_1');
      expect(p.data.containsKey('uid'), isFalse, reason: 'kunci opsional kosong dihilangkan');
      expect(fungsi.kunciPanggilan, ['${Kontrak.callableKelolaPresensi}.${Kontrak.aksiKelolaPresensiResetCoba}'], reason: 'hanya reset kunci; tidak ada tutup, hapus hadir, atau callable lain');
      expect(find.text('Kunci percobaan direset. Peserta yang terkunci bisa mencoba lagi.'), findsOneWidget);
    });

    testWidgets('tidak ada yang direset: pesan jelas', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPresensi, {'direset': 0}, aksi: Kontrak.aksiKelolaPresensiResetCoba);
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      await _buka(tester, 'A_pu_1');
      await ketuk(tester, find.text('Reset kunci percobaan'));
      await ketuk(tester, find.text('Reset kunci'));
      expect(find.text('Tidak ada kunci percobaan yang perlu direset.'), findsOneWidget);
    });

    testWidgets('Batal tidak mengirim apa pun', (tester) async {
      final fungsi = FakeFungsiBimbel();
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      await _buka(tester, 'A_pu_1');
      await ketuk(tester, find.text('Reset kunci percobaan'));
      await ketuk(tester, find.text('Batal'));
      expect(fungsi.panggilanUntuk(Kontrak.callableKelolaPresensi), isEmpty);
    });

    testWidgets('galat server ditampilkan dan tombol aktif kembali; tombol mati selama proses', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableKelolaPresensi, aksi: Kontrak.aksiKelolaPresensiResetCoba);
      await _pasang(tester, repo: _repo(), fungsi: fungsi);
      await _buka(tester, 'A_pu_1');
      await ketuk(tester, find.text('Reset kunci percobaan'));
      await tester.tap(find.text('Reset kunci'));
      await tester.pump();
      await tester.pump();
      expect(tester.widget<ButtonStyleButton>(_tombol('Reset kunci percobaan')).onPressed, isNull);
      expect(tester.widget<ButtonStyleButton>(_tombol('Muat hitungan')).onPressed, isNull);
      tahan.completeError(const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
      await tester.pumpAndSettle();
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(_tombol('Reset kunci percobaan')).onPressed, isNotNull);
    });
  });

  group('keadaan memuat, galat, dan kosong', () {
    testWidgets('memuat program', (tester) async {
      final repo = FakeRepoBimbel();
      await _pasang(tester, repo: repo, tunggu: false);
      expect(find.text('Memuat pemantauan...'), findsOneWidget);
    });

    testWidgets('memuat pertemuan', (tester) async {
      final repo = FakeRepoBimbel()..isiProgram(_pid, programContoh());
      await _pasang(tester, repo: repo, tunggu: false);
      expect(find.text('Memuat pertemuan...'), findsOneWidget);
    });

    testWidgets('galat program dengan Coba lagi yang memuat ulang', (tester) async {
      final repo = FakeRepoBimbel()..isiPertemuan(_pid, _daftar());
      repo.gagal(KunciRepo.program(_pid), GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
      await _pasang(tester, repo: repo);
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('galat pertemuan', (tester) async {
      final repo = FakeRepoBimbel()..isiProgram(_pid, programContoh());
      repo.gagal(KunciRepo.pertemuan(_pid), GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      await _pasang(tester, repo: repo);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
    });

    testWidgets('program tidak ada', (tester) async {
      final repo = FakeRepoBimbel()
        ..isiProgram(_pid, null)
        ..isiPertemuan(_pid, const []);
      await _pasang(tester, repo: repo);
      expect(find.text('Program tidak ditemukan'), findsOneWidget);
    });

    testWidgets('belum ada pertemuan', (tester) async {
      await _pasang(tester, repo: _repo(pertemuan: const []));
      expect(find.text('Belum ada pertemuan'), findsOneWidget);
      expect(find.byType(BarisPertemuan), findsNothing);
    });
  });

  for (final (lebar, tinggi) in ukuranLayar) {
    for (final skala in skalaTeks) {
      testWidgets('tanpa overflow pada $lebar x $tinggi, skala teks $skala', (tester) async {
        final unduh = _Unduhan();
        final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaPresensi, {'direset': 1}, aksi: Kontrak.aksiKelolaPresensiResetCoba);
        final repo = _repo()..isiPeringkat(_pid, [_skor('u1', 'Siti Aminah Rahmawati Sekali Panjangnya', 30)]);
        await _pasang(tester, repo: repo, fungsi: fungsi, unduhan: unduh, lebar: lebar, tinggi: tinggi, skala: skala);
        // Telusuri bertahap: ringkasan kesiapan, lalu pertemuan pertama sampai terakhir.
        final h = await telusuriSemua(tester);
        expect(h.teks, containsAll([
          'Kesiapan operasional',
          'Pertemuan terjadwal',
          'Kehadiran per pertemuan',
          'Muat hitungan',
          'Unduh CSV pertemuan',
          'Unduh CSV kehadiran',
          'Kelas A · Penalaran Umum · Fase 1',
          'Kelas B · Pengetahuan dan Pemahaman Umum · Fase 1',
          'Kelas B · Penalaran Umum · Fase 2',
        ]));
        await gulirKeAwal(tester);
        await ketuk(tester, _tombol('Muat hitungan'));
        // Biarkan pesan di bawah layar hilang supaya tidak menutupi baris yang diketuk berikutnya.
        await tester.pump(const Duration(seconds: 8));
        await tester.pumpAndSettle();
        await _buka(tester, 'A_pu_1');
        await _buka(tester, 'A_ppu_1');
        expect(find.text('Buka layar QR'), findsNWidgets(2));
        expect(tester.takeException(), isNull);
        await ketuk(tester, find.text('Reset kunci percobaan').first);
        expect(tester.takeException(), isNull);
        await ketuk(tester, find.text('Batal'));
        await ketuk(tester, _tombol('Unduh CSV kehadiran'));
        expect(unduh.berkas, isNotEmpty);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('sasaran sentuh tombol aksi minimal 48 dp', (tester) async {
    await _pasang(tester, repo: _repo());
    for (final teks in ['Muat hitungan', 'Unduh CSV pertemuan', 'Unduh CSV kehadiran']) {
      final ukuran = tester.getSize(_tombol(teks));
      expect(ukuran.height, greaterThanOrEqualTo(48), reason: teks);
    }
  });
}
