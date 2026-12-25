import 'dart:ui' show Tristate;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show JenisProgram;
import 'package:portal/halaman/bimbel/admin/panel_kesiapan.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/tema.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';

const pid = idProgramContoh;

Map<String, Object?> butir(String kode, String pesan, String langkah) => {'kode': kode, 'pesan': pesan, 'langkah': langkah};

Map<String, Object?> hasilSiap() => {'tahap': Kontrak.tahapKesiapanMulaiKelas, 'blokir': <Object?>[], 'peringatan': <Object?>[]};

Map<String, Object?> hasilBlokir() => {
  'tahap': Kontrak.tahapKesiapanTerbit,
  'blokir': [
    butir('pertemuanBelumDibuat', 'Pertemuan belum dibuat. Buat dulu di langkah Struktur.', 'struktur'),
    butir('berakhirTidakSah', 'Tanggal berakhir belum diatur.', 'info'),
  ],
  'peringatan': [
    butir('jadwalFase1Kosong', 'Ada pertemuan Fase 1 yang belum berjadwal.', 'jadwal'),
    butir('slotTanpaTentor', 'Ada slot tanpa tentor atau fasilitator.', 'penempatan'),
  ],
};

/// Butir Pendaftaran per peran, ditambah satu penghalang supaya panel terbuka sendiri.
Map<String, Object?> hasilPeran() => {
  'tahap': Kontrak.tahapKesiapanTerbit,
  'blokir': [butir('berakhirTidakSah', 'Tanggal berakhir belum diatur.', 'info')],
  'peringatan': [
    butir('waktuDaftarTentor', 'Pendaftaran tentor belum punya tanggal buka dan tutup.', 'pendaftaran'),
    butir('panduanFasilitator', 'Panduan untuk fasilitator belum diisi.', 'pendaftaran'),
  ],
};

/// Dua belas penghalang di beberapa langkah: isi panel lebih tinggi dari batasnya.
Map<String, Object?> hasilBanyak() => {
  'tahap': Kontrak.tahapKesiapanTerbit,
  'blokir': [for (var i = 1; i <= 12; i++) butir('blokir$i', 'Penghalang nomor $i yang cukup panjang supaya barisnya terbungkus di layar sempit.', ['info', 'struktur', 'jadwal', 'penempatan'][i % 4])],
  'peringatan': <Object?>[],
};

Map<String, Object?> hasilPeringatan() => {
  'tahap': Kontrak.tahapKesiapanMulaiKelas,
  'blokir': <Object?>[],
  'peringatan': [butir('jadwalFase1Kosong', 'Ada pertemuan Fase 1 yang belum berjadwal.', 'jadwal')],
};

ProgramBimbel programContohPanel({
  JenisProgram jenis = JenisProgram.bimbel,
  List<String> jenjang = const ['sma'],
  StatusProgram status = StatusProgram.draf,
  DateTime? berakhir,
}) => ProgramBimbel(
  id: pid,
  jenis: jenis,
  status: status,
  judul: 'Program Uji',
  pertemuanDibuat: true,
  mapel: const [Mapel(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU')],
  fase: const [Fase(no: 1, nama: 'Fase 1')],
  aturanPerPeran: {PeranProgram.peserta: AturanPeran(jenjang: jenjang)},
  berakhir: berakhir,
);

class Suasana {
  Suasana(this.repo, this.fungsi);

  final FakeRepoBimbel repo;
  final FakeFungsiBimbel fungsi;

  int get jumlahPanggilan => fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramKesiapan).length;
}

Suasana siapkan(
  Map<String, Object?>? hasil, {
  JenisProgram jenis = JenisProgram.bimbel,
  List<String> jenjang = const ['sma'],
  StatusProgram status = StatusProgram.draf,
}) {
  final repo = FakeRepoBimbel();
  addTearDown(repo.tutup);
  repo.isiProgram(pid, programContohPanel(jenis: jenis, jenjang: jenjang, status: status));
  repo.isiPertemuan(pid, const []);
  final fungsi = FakeFungsiBimbel();
  if (hasil != null) fungsi.atur(Kontrak.callableKelolaProgram, hasil, aksi: Kontrak.aksiKelolaProgramKesiapan);
  return Suasana(repo, fungsi);
}

/// Perekam `padaLangkah`: (langkah, bagian).
class PerekamLangkah {
  final List<(String, String?)> dibuka = [];

  void call(String langkah, {String? bagian}) => dibuka.add((langkah, bagian));
}

/// Wadah panel. Tanpa [batas]: di dalam halaman bergulir (tinggi tanpa batas). Dengan [batas]: seperti di header editor,
/// tingginya dibatasi dan panel di dalam Flexible.
Widget wadah(Widget panel, {double? batas}) => Scaffold(
  body: batas == null
      ? SingleChildScrollView(padding: const EdgeInsets.all(12), child: panel)
      : Padding(
          padding: const EdgeInsets.all(12),
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: batas),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [Flexible(child: panel)]),
            ),
          ),
        ),
);

void aturLayarPanel(WidgetTester tester, double lebar, double tinggi, double skala) {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = skala;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

List<Override> overridePanel(Suasana s) => overrideBimbel(repo: s.repo, fungsi: s.fungsi, uid: uidAdminContoh, sekarang: DateTime.utc(2027));

/// Menunggu jeda pemeriksaan ulang otomatis lewat.
Future<void> lewatiJeda(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 800));
  await tester.pumpAndSettle();
}

Pertemuan pertemuanPu(int fase, {int hari = 1, String judul = ''}) => Pertemuan(
  id: 'A_pu_$fase',
  kelas: 'A',
  mapel: 'pu',
  fase: fase,
  mulai: DateTime.utc(2027, 3, hari, 1),
  selesai: DateTime.utc(2027, 3, hari, 3),
  judul: judul,
);

Future<void> tampil(
  WidgetTester tester,
  Suasana s, {
  BukaLangkah? padaLangkah,
  String? langkahAktif,
  double lebar = 1280,
  double tinggi = 900,
  double skala = 1.0,
  double? batas,
}) async {
  aturLayarPanel(tester, lebar, tinggi, skala);
  await tester.pumpWidget(
    ProviderScope(
      // Seperti ProviderScope aplikasi (main.dart): tanpa percobaan ulang otomatis. Tanpa ini Riverpod 3 mengulang pembacaan yang
      // gagal sesudah 200 ms, dan hitungan panggilan tes bergantung pada berapa lama `pumpAndSettle` berjalan.
      retry: (jumlah, galat) => null,
      overrides: overridePanel(s),
      child: MaterialApp(
        theme: buatTema(),
        home: wadah(PanelKesiapan(programId: pid, langkahAktif: langkahAktif, padaLangkah: padaLangkah ?? (l, {bagian}) {}), batas: batas),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// Pemeriksaan berikutnya gagal karena server tidak terjangkau.
void gagalkan(Suasana s) => s.fungsi.aturGalat(
  Kontrak.callableKelolaProgram,
  const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau),
  aksi: Kontrak.aksiKelolaProgramKesiapan,
);

final lipat = find.byKey(const Key('lipat-kesiapan'));
Finder grup(String langkah) => find.byKey(Key('grup-kesiapan-$langkah'));

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('keadaan', () {
    testWidgets('siap: status siap terbit, ringkas (terlipat), bisa dibuka', (tester) async {
      final s = siapkan(hasilSiap());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.text('Kesiapan program'), findsOneWidget);
      expect(find.byKey(const Key('status-kesiapan')), findsOneWidget);
      expect(find.text('Siap terbit'), findsOneWidget);
      expect(find.byKey(const Key('hitungan-kesiapan')), findsNothing);
      expect(find.byKey(const Key('kesiapan-siap')), findsNothing);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      await tester.tap(find.byKey(const Key('lipat-kesiapan')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('kesiapan-siap')), findsOneWidget);
      expect(find.text('Semua pemeriksaan sudah terpenuhi. Program siap diterbitkan.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('lipat-kesiapan')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('kesiapan-siap')), findsNothing);
    });

    testWidgets('ada yang memblokir: terbuka sendiri, hitungan, ringkasan, dan grup per langkah dengan penghalang lebih dulu', (tester) async {
      final s = siapkan(hasilBlokir());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget);
      expect(find.text('2 penghalang, 2 peringatan'), findsOneWidget);
      expect(find.text('Info 1 · Struktur 1 · Penempatan 1 · Jadwal 1'), findsOneWidget);
      expect(find.byKey(const Key('ringkasan-kesiapan')), findsOneWidget);
      expect(find.textContaining('Harus diperbaiki: '), findsNWidgets(2));
      expect(find.textContaining('Sebaiknya diperbaiki: '), findsNWidgets(2));
      expect(find.textContaining('Pertemuan belum dibuat. Buat dulu di langkah Struktur.'), findsOneWidget);
      // Satu grup per langkah yang punya butir; langkah tanpa butir tidak punya grup.
      for (final l in ['info', 'struktur', 'penempatan', 'jadwal']) {
        expect(grup(l), findsOneWidget, reason: l);
      }
      expect(grup('poin'), findsNothing);
      expect(find.text('Struktur · 1'), findsOneWidget);
      // Penanda tidak hanya warna: ikon penghalang di kepala panel, kepala grup, dan butir.
      expect(find.descendant(of: grup('struktur'), matching: find.byIcon(Icons.block)), findsNWidgets(2));
      expect(find.descendant(of: grup('jadwal'), matching: find.byIcon(Icons.warning_amber_rounded)), findsNWidgets(2));
      // Grup yang menghalangi lebih dulu (Info, Struktur), lalu menurut urutan langkah editor (Penempatan sebelum Jadwal).
      final y = [for (final l in ['info', 'struktur', 'penempatan', 'jadwal']) tester.getTopLeft(grup(l)).dy];
      expect(y, orderedEquals([...y]..sort()));
      expect(find.byKey(const Key('perbaiki-pertemuanBelumDibuat-struktur')), findsOneWidget);
      expect(find.text('Tahap berikutnya: Siap diterbitkan'), findsOneWidget);
    });

    testWidgets('kuota peserta kosong menghalangi terbit: panel tidak menulis "Siap terbit" (A-209)', (tester) async {
      final r = PerekamLangkah();
      final s = siapkan({
        'tahap': Kontrak.tahapKesiapanTerbit,
        'blokir': [butir('kuotaPeserta', 'Kuota peserta harus bilangan bulat 1 sampai 300.', 'pendaftaran')],
        'peringatan': <Object?>[],
      });
      await tampil(tester, s, padaLangkah: r.call);
      await tester.pumpAndSettle();
      expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget);
      expect(find.textContaining('Siap terbit'), findsNothing);
      await tester.tap(find.text('Buka tab Peserta'));
      expect(r.dibuka, [('pendaftaran', 'peserta')]);
    });

    testWidgets('hanya peringatan: terlipat sampai kepalanya diketuk', (tester) async {
      final s = siapkan(hasilPeringatan());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.text('Siap terbit, ada peringatan'), findsOneWidget);
      expect(find.text('1 peringatan'), findsOneWidget);
      expect(find.text('Jadwal 1'), findsOneWidget, reason: 'ringkasan per langkah tetap tampil di kepala yang terlipat');
      expect(find.textContaining('Sebaiknya diperbaiki'), findsNothing);
      expect(find.byKey(const Key('segarkan-kesiapan')), findsNothing);
      await tester.tap(lipat);
      await tester.pumpAndSettle();
      expect(find.textContaining('Harus diperbaiki'), findsNothing);
      expect(find.textContaining('Sebaiknya diperbaiki: Ada pertemuan Fase 1'), findsOneWidget);
      expect(find.byKey(const Key('segarkan-kesiapan')), findsOneWidget);
    });

    for (final (hasil, status, kaki) in [
      (hasilSiap(), 'Tidak ada masalah', 'Semua pemeriksaan sudah terpenuhi.'),
      (hasilPeringatan(), 'Ada peringatan', 'Tahap berikutnya: Siap memulai kelas'),
      (hasilBlokir(), 'Ada yang perlu diperbaiki', 'Program sudah terbit.'),
    ]) {
      testWidgets('program yang sudah terbit tidak disebut siap terbit: $status', (tester) async {
        final s = siapkan(hasil, status: StatusProgram.terbit);
        await tampil(tester, s);
        await tester.pumpAndSettle();
        if (find.byKey(const Key('segarkan-kesiapan')).evaluate().isEmpty) {
          await tester.tap(lipat);
          await tester.pumpAndSettle();
        }
        expect(find.text(status), findsOneWidget);
        expect(find.text(kaki), findsOneWidget);
        expect(find.textContaining('Siap terbit'), findsNothing);
        expect(find.textContaining('iap diterbitkan'), findsNothing);
      });
    }

    testWidgets('memuat: pesan kecil tanpa memblokir', (tester) async {
      final s = siapkan(null);
      final tahan = s.fungsi.tahan(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramKesiapan);
      await tampil(tester, s);
      expect(find.text('Memeriksa kesiapan program...'), findsOneWidget);
      tahan.complete(hasilSiap());
      await tester.pumpAndSettle();
      expect(find.text('Memeriksa kesiapan program...'), findsNothing);
      expect(find.text('Siap terbit'), findsOneWidget);
    });

    testWidgets('galat memuat: pesan kecil dengan Coba lagi yang memanggil ulang', (tester) async {
      final s = siapkan(null);
      s.fungsi.aturGalat(Kontrak.callableKelolaProgram, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiKelolaProgramKesiapan);
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.textContaining('Kesiapan program belum bisa diperiksa.'), findsOneWidget);
      expect(find.textContaining(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(find.byKey(const Key('coba-lagi-kesiapan')), findsOneWidget);
      expect(s.jumlahPanggilan, 1);
      s.fungsi.atur(Kontrak.callableKelolaProgram, hasilBlokir(), aksi: Kontrak.aksiKelolaProgramKesiapan);
      await tester.tap(find.byKey(const Key('coba-lagi-kesiapan')));
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 2);
      expect(find.textContaining('Kesiapan program belum bisa diperiksa.'), findsNothing);
      expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget);
    });

    testWidgets('seminar: panel tidak tampil dan server tidak dipanggil', (tester) async {
      final s = siapkan(hasilBlokir(), jenis: JenisProgram.seminar);
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.text('Kesiapan program'), findsNothing);
      expect(find.byKey(const Key('panel-kesiapan')), findsNothing);
      expect(find.byType(Card), findsNothing);
      expect(s.jumlahPanggilan, 0);
    });
  });

  testWidgets('draf yang tanggalnya sudah lewat: diperingatkan walaupun server bilang siap', (tester) async {
    final s = siapkan(hasilSiap());
    s.repo.isiProgram(pid, programContohPanel(berakhir: DateTime.utc(2020, 3, 2)));
    final r = PerekamLangkah();
    await tampil(tester, s, padaLangkah: r.call);
    await tester.pumpAndSettle();
    expect(find.text('Siap terbit, ada peringatan'), findsOneWidget);
    await tester.tap(lipat);
    await tester.pumpAndSettle();
    expect(find.textContaining('Program sudah berakhir sejak 2 Maret 2020, jadi tidak ada yang bisa mendaftar atau absen. Periksa tahunnya.', findRichText: true), findsOneWidget);
    await tester.tap(find.text('Buka Info'));
    expect(r.dibuka, [('info', null)]);
  });

  // `kesiapan` di server tidak memuat jenjang, padahal tanpa jenjang program tidak bisa diterbitkan (A-164).
  group('jenjang belum dipilih', () {
    testWidgets('bimbel: ditambahkan sebagai penghalang walaupun server bilang siap, tautan ke tab peran', (tester) async {
      final r = PerekamLangkah();
      final s = siapkan(hasilSiap(), jenjang: const []);
      await tampil(tester, s, padaLangkah: r.call);
      await tester.pumpAndSettle();
      expect(find.text('Siap terbit'), findsNothing);
      expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget);
      expect(find.textContaining('Centang status yang boleh mendaftar sebagai peserta sebelum program diterbitkan.'), findsOneWidget);
      await tester.tap(find.text('Buka tab Peserta'));
      final tombol = find.text('Buka Pendaftaran');
      await tester.ensureVisible(tombol);
      await tester.tap(tombol);
      expect(r.dibuka, [('pendaftaran', 'peserta'), ('pendaftaran', 'peserta')]);
    });

    testWidgets('seminar: hanya peringatan jenjang, tanpa memanggil server', (tester) async {
      final r = PerekamLangkah();
      final s = siapkan(null, jenis: JenisProgram.seminar, jenjang: const []);
      await tampil(tester, s, padaLangkah: r.call);
      await tester.pumpAndSettle();
      expect(find.text('Kesiapan program'), findsNothing);
      expect(find.byKey(const Key('peringatan-jenjang')), findsOneWidget);
      expect(s.jumlahPanggilan, 0);
      await tester.tap(find.byKey(const Key('perbaiki-jenjang')));
      expect(r.dibuka, [('pendaftaran', 'peserta')]);
    });

    test('staf bimbel wajib hanya bila periodenya diisi; staf seminar tidak pernah', () {
      final buka = DateTime.utc(2027);
      ProgramBimbel p(JenisProgram jenis) => ProgramBimbel(
        id: pid,
        jenis: jenis,
        aturanPerPeran: {
          PeranProgram.peserta: const AturanPeran(jenjang: ['sma']),
          PeranProgram.tentor: AturanPeran(buka: buka, tutup: buka.add(const Duration(days: 1))),
        },
      );
      expect(p(JenisProgram.bimbel).peranTanpaJenjang, [PeranProgram.tentor]);
      expect(p(JenisProgram.seminar).peranTanpaJenjang, isEmpty);
    });
  });

  group('aksi', () {
    testWidgets('tombol Buka di tiap grup memanggil padaLangkah dengan nama langkah', (tester) async {
      final s = siapkan(hasilBlokir());
      final r = PerekamLangkah();
      await tampil(tester, s, padaLangkah: r.call);
      await tester.pumpAndSettle();
      for (final label in ['Struktur', 'Jadwal', 'Penempatan', 'Info']) {
        final tombol = find.text('Buka $label');
        expect(tombol, findsOneWidget, reason: label);
        await tester.ensureVisible(tombol);
        await tester.pumpAndSettle();
        await tester.tap(tombol);
      }
      expect(r.dibuka, [('struktur', null), ('jadwal', null), ('penempatan', null), ('info', null)]);
      expect(find.byKey(const Key('buka-langkah-jadwal')), findsOneWidget);
      expect(find.text('Sedang dibuka'), findsNothing);
    });

    testWidgets('langkah yang sedang dibuka diberi label Sedang dibuka, tanpa tombol Buka', (tester) async {
      final s = siapkan(hasilBlokir());
      await tampil(tester, s, langkahAktif: 'jadwal');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sedang-dibuka-jadwal')), findsOneWidget);
      expect(find.descendant(of: grup('jadwal'), matching: find.text('Sedang dibuka')), findsOneWidget);
      expect(find.byKey(const Key('buka-langkah-jadwal')), findsNothing);
      expect(find.byKey(const Key('buka-langkah-info')), findsOneWidget);
      expect(find.text('Sedang dibuka'), findsOneWidget);
    });

    testWidgets('butir Pendaftaran berperan membuka tab perannya, juga saat langkahnya sedang dibuka', (tester) async {
      final s = siapkan(hasilPeran());
      final r = PerekamLangkah();
      await tampil(tester, s, padaLangkah: r.call, langkahAktif: 'pendaftaran');
      await tester.pumpAndSettle();
      expect(find.text('Buka tab Tentor'), findsOneWidget);
      expect(find.text('Buka tab Fasilitator'), findsOneWidget);
      expect(find.byKey(const Key('sedang-dibuka-pendaftaran')), findsOneWidget);
      await tester.tap(find.byKey(const Key('perbaiki-waktuDaftarTentor-pendaftaran')));
      await tester.tap(find.text('Buka tab Fasilitator'));
      expect(r.dibuka, [('pendaftaran', 'tentor'), ('pendaftaran', 'fasilitator')]);
      // Butir langkah lain tidak bisa diketuk sendiri: tombolnya di kepala grup.
      expect(find.descendant(of: find.byKey(const Key('perbaiki-berakhirTidakSah-info')), matching: find.byType(InkWell)), findsNothing);
    });

    testWidgets('tombol Buka Pendaftaran membawa peran butir pertamanya', (tester) async {
      final s = siapkan(hasilPeran());
      final r = PerekamLangkah();
      await tampil(tester, s, padaLangkah: r.call);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('buka-langkah-pendaftaran')));
      await tester.tap(find.byKey(const Key('buka-langkah-pendaftaran')));
      expect(r.dibuka, [('pendaftaran', 'tentor')]);
    });

    testWidgets('slot dan pertemuan disebut dengan mapel, kelas, dan fasenya; peserta tanpa kelas membuka langkah Pendaftar', (tester) async {
      final s = siapkan({
        'tahap': Kontrak.tahapKesiapanMulaiKelas,
        'blokir': <Object?>[],
        'peringatan': [
          butir('slotTanpaTentor', '1 slot belum punya tentor: A_pu.', 'penempatan'),
          butir('pertemuanTanpaMeet', '1 pertemuan fase 1 belum punya tautan Meet: A_pu_1.', 'jadwal'),
          butir('pesertaTanpaKelas', '2 peserta diterima belum mendapat kelas. Tekan Bagi kelas otomatis di langkah Pendaftar.', 'pendaftar'),
        ],
      });
      final r = PerekamLangkah();
      await tampil(tester, s, padaLangkah: r.call);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('lipat-kesiapan')));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 slot belum punya tentor: PU kelas A.', findRichText: true), findsOneWidget);
      expect(find.textContaining('belum punya tautan Meet: PU kelas A Fase 1.', findRichText: true), findsOneWidget);
      expect(find.textContaining('A_pu', findRichText: true), findsNothing);
      await tester.ensureVisible(find.text('Buka Pendaftar'));
      await tester.tap(find.text('Buka Pendaftar'));
      expect(r.dibuka, [('pendaftar', null)]);
    });

    testWidgets('langkah tak dikenal dari server dialihkan ke info', (tester) async {
      final s = siapkan({
        'tahap': Kontrak.tahapKesiapanTerbit,
        'blokir': [butir('baru', 'Sesuatu yang baru.', 'langkahBaru')],
        'peringatan': <Object?>[],
      });
      final r = PerekamLangkah();
      await tampil(tester, s, padaLangkah: r.call);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buka Info'));
      expect(r.dibuka, [('info', null)]);
    });

    testWidgets('Segarkan memanggil server lagi dan menonaktifkan tombol selama memuat', (tester) async {
      final s = siapkan(hasilBlokir());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 1);
      final tahan = s.fungsi.tahan(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramKesiapan);
      await tester.ensureVisible(find.byKey(const Key('segarkan-kesiapan')));
      await tester.tap(find.byKey(const Key('segarkan-kesiapan')));
      await tester.pump();
      expect(s.jumlahPanggilan, 2);
      // Isi lama tetap tampil selama memuat ulang; tombol dinonaktifkan.
      expect(find.text('Memuat...'), findsOneWidget);
      expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget);
      expect(tester.widget<TextButton>(find.byKey(const Key('segarkan-kesiapan'))).onPressed, isNull);
      tahan.complete(hasilSiap());
      await tester.pumpAndSettle();
      expect(find.text('Siap terbit'), findsOneWidget);
    });

    testWidgets('dimuat ulang otomatis saat jadwal pertemuan berubah', (tester) async {
      final s = siapkan(hasilBlokir());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 1);
      s.repo.isiPertemuan(pid, [pertemuanPu(1)]);
      await lewatiJeda(tester);
      expect(s.jumlahPanggilan, 2);
      // Snapshot yang sama (tidak ada perubahan jadwal) tidak memicu panggilan baru.
      s.repo.isiPertemuan(pid, [pertemuanPu(1, judul: 'Baru')]);
      await lewatiJeda(tester);
      expect(s.jumlahPanggilan, 2);
      // Jadwal berubah lagi.
      s.repo.isiPertemuan(pid, [pertemuanPu(1, hari: 2)]);
      await lewatiJeda(tester);
      expect(s.jumlahPanggilan, 3);
    });

    testWidgets('perubahan yang datang bertahap hanya memeriksa ulang sekali, sesudah yang terakhir', (tester) async {
      final s = siapkan(hasilBlokir());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      // Buat pertemuan menulis dokumennya satu per satu.
      for (var jumlah = 1; jumlah <= 10; jumlah++) {
        s.repo.isiPertemuan(pid, [for (var fase = 1; fase <= jumlah; fase++) pertemuanPu(fase)]);
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(s.jumlahPanggilan, 1, reason: 'perubahannya masih berdatangan');
      await lewatiJeda(tester);
      expect(s.jumlahPanggilan, 2);
      await lewatiJeda(tester);
      expect(s.jumlahPanggilan, 2);
    });

    testWidgets('Segarkan selama jeda langsung memanggil server, dan jedanya tidak memanggil lagi', (tester) async {
      final s = siapkan(hasilBlokir());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      s.repo.isiPertemuan(pid, [pertemuanPu(1)]);
      await tester.pump(const Duration(milliseconds: 100));
      expect(s.jumlahPanggilan, 1);
      await tester.tap(find.byKey(const Key('segarkan-kesiapan')));
      await tester.pump();
      expect(s.jumlahPanggilan, 2);
      await lewatiJeda(tester);
      expect(s.jumlahPanggilan, 2);
    });

    testWidgets('panel ditutup selama jeda: server tidak dipanggil', (tester) async {
      final s = siapkan(hasilBlokir());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      s.repo.isiPertemuan(pid, [pertemuanPu(1)]);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const SizedBox());
      await lewatiJeda(tester);
      expect(s.jumlahPanggilan, 1);
    });

    testWidgets('dimuat ulang otomatis saat program diperbarui', (tester) async {
      final s = siapkan(hasilBlokir());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 1);
      s.repo.isiProgram(
        pid,
        ProgramBimbel(id: pid, judul: 'Program Uji', pertemuanDibuat: true, diperbarui: DateTime.utc(2027, 1, 2)),
      );
      await lewatiJeda(tester);
      expect(s.jumlahPanggilan, 2);
    });
  });

  group('lipat', () {
    testWidgets('membuka panel yang terlipat memeriksa ulang sekali; melipatnya tidak', (tester) async {
      final s = siapkan(hasilPeringatan());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 1);
      // Sudah dibereskan orang lain, mis. fasilitator memasang tautan Meet.
      s.fungsi.atur(Kontrak.callableKelolaProgram, hasilSiap(), aksi: Kontrak.aksiKelolaProgramKesiapan);
      await tester.tap(lipat);
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 2);
      expect(find.text('Siap terbit'), findsOneWidget);
      await tester.tap(lipat);
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 2);
    });

    testWidgets('kepala panel satu tombol bagi pembaca layar: nama, keadaan terlipat, dan aksinya di simpul yang sama', (tester) async {
      final semantik = tester.ensureSemantics();
      final s = siapkan(hasilPeringatan());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      final kepala = find.semantics.byPredicate((n) => !n.isMergedIntoParent && n.getSemanticsData().label.startsWith('Kesiapan program.'));
      Tristate terbuka() => kepala.evaluate().single.getSemanticsData().flagsCollection.isExpanded;
      expect(terbuka(), Tristate.isFalse);
      for (final sesudah in [Tristate.isTrue, Tristate.isFalse]) {
        tester.semantics.tap(kepala);
        await tester.pumpAndSettle();
        expect(terbuka(), sesudah);
      }
      semantik.dispose();
    });

    testWidgets('pemeriksaan ulang yang gagal: butir terakhir tetap terbaca dengan tandanya, dan hilang begitu berhasil (A-210)', (tester) async {
      final s = siapkan(hasilPeringatan());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      final tanda = find.text('Pemeriksaan ulang gagal');
      final semantik = tester.ensureSemantics();
      gagalkan(s);
      await tester.tap(lipat);
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 2);
      expect(find.textContaining('Ada pertemuan Fase 1 yang belum berjadwal.', findRichText: true), findsOneWidget);
      expect(find.textContaining('Kesiapan program belum bisa diperiksa.'), findsNothing);
      expect(tanda, findsOneWidget);
      expect(find.text('Ini hasil pemeriksaan sebelumnya. ${GalatBimbel.pesanTakTerjangkau}'), findsOneWidget);
      expect(tester.widget<TextButton>(find.byKey(const Key('segarkan-kesiapan'))).onPressed, isNotNull);

      // Terlipat: kepalanya tetap memuat status terakhir dan tandanya, juga untuk pembaca layar.
      await tester.tap(lipat);
      await tester.pumpAndSettle();
      expect(find.text('Siap terbit, ada peringatan'), findsOneWidget);
      expect(tanda, findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Kesiapan program\. Siap terbit, ada peringatan\. 1 peringatan\. .*Pemeriksaan ulang gagal\.')), findsOneWidget);

      s.fungsi.atur(Kontrak.callableKelolaProgram, hasilSiap(), aksi: Kontrak.aksiKelolaProgramKesiapan);
      await tester.tap(lipat);
      await tester.pumpAndSettle();
      expect(s.jumlahPanggilan, 3);
      expect(find.text('Siap terbit'), findsOneWidget);
      expect(tanda, findsNothing);
      expect(find.byKey(const Key('kesiapan-siap')), findsOneWidget);
      semantik.dispose();
    });

    testWidgets('pemeriksaan otomatis yang gagal sesudah jadwal berubah juga hanya ditandai (A-210)', (tester) async {
      final s = siapkan(hasilBlokir());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      gagalkan(s);
      s.repo.isiPertemuan(pid, [pertemuanPu(1)]);
      await lewatiJeda(tester);
      expect(s.jumlahPanggilan, 2);
      expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget);
      expect(grup('struktur'), findsOneWidget);
      expect(find.text('Pemeriksaan ulang gagal'), findsOneWidget);
    });

    testWidgets('pilihan admin diingat saat panel dipasang ulang, dan terpisah per program', (tester) async {
      const pid2 = 'program-kedua';
      final s = siapkan(hasilBlokir());
      s.repo.isiProgram(pid2, ProgramBimbel(id: pid2, judul: 'Program Dua', pertemuanDibuat: true, aturanPerPeran: {PeranProgram.peserta: const AturanPeran(jenjang: ['sma'])}));
      s.repo.isiPertemuan(pid2, const []);
      aturLayarPanel(tester, 1280, 900, 1);
      final c = ProviderContainer(overrides: overridePanel(s), retry: (jumlah, galat) => null);
      addTearDown(c.dispose);
      Future<void> pasang(String? id) async {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: c,
            child: MaterialApp(
              theme: buatTema(),
              home: wadah(id == null ? const Text('Tanpa panel') : PanelKesiapan(key: ValueKey(id), programId: id, padaLangkah: (l, {bagian}) {})),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      final butirBlokir = find.textContaining('Harus diperbaiki: ');
      await pasang(pid);
      expect(butirBlokir, findsWidgets, reason: 'ada penghalang: terbuka sendiri');
      await tester.tap(lipat);
      await tester.pumpAndSettle();
      expect(butirBlokir, findsNothing);

      // Editor ditutup lalu dibuka lagi: tetap terlipat.
      await pasang(null);
      await pasang(pid);
      expect(butirBlokir, findsNothing, reason: 'pilihan melipat diingat');

      // Program lain belum dipilih: bawaannya sendiri (terbuka karena ada penghalang).
      await pasang(pid2);
      expect(butirBlokir, findsWidgets);
      await pasang(pid);
      expect(butirBlokir, findsNothing);
    });

    testWidgets('terbuka sendiri begitu muncul penghalang, selama admin belum memilih', (tester) async {
      final s = siapkan(hasilPeringatan());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.textContaining('Sebaiknya diperbaiki'), findsNothing);
      s.fungsi.atur(Kontrak.callableKelolaProgram, hasilBlokir(), aksi: Kontrak.aksiKelolaProgramKesiapan);
      s.repo.isiPertemuan(pid, [pertemuanPu(1)]);
      await lewatiJeda(tester);
      expect(find.textContaining('Harus diperbaiki: '), findsNWidgets(2));
    });

    testWidgets('admin melipat: penghalang baru tidak membukanya lagi', (tester) async {
      final s = siapkan(hasilBlokir());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await tester.tap(lipat);
      await tester.pumpAndSettle();
      s.repo.isiPertemuan(pid, [pertemuanPu(1)]);
      await lewatiJeda(tester);
      expect(s.jumlahPanggilan, 2);
      expect(find.textContaining('Harus diperbaiki: '), findsNothing);
    });

    for (final batas in [null, 360.0]) {
      testWidgets('12 butir${batas == null ? '' : ' dalam header setinggi $batas'}: isi dibatasi, kepala dan Segarkan tetap bisa diketuk', (tester) async {
        final s = siapkan(hasilBanyak());
        await tampil(tester, s, batas: batas);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final panel = find.byKey(const Key('panel-kesiapan'));
        if (batas != null) expect(tester.getSize(panel).height, lessThanOrEqualTo(batas));
        // Daftar butir punya gulirnya sendiri, paling tinggi 320.
        final daftar = find.ancestor(of: grup('info'), matching: find.byType(Scrollable)).first;
        final posisi = tester.state<ScrollableState>(daftar).position;
        expect(posisi.viewportDimension, lessThanOrEqualTo(320));
        expect(posisi.maxScrollExtent, greaterThan(0));
        posisi.jumpTo(posisi.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(tester.getRect(find.byKey(const Key('segarkan-kesiapan'))).bottom, lessThanOrEqualTo(tester.getRect(panel).bottom));
        expect(tester.getRect(lipat).top, greaterThanOrEqualTo(tester.getRect(panel).top));
        await tester.tap(lipat);
        await tester.pumpAndSettle();
        expect(find.textContaining('Harus diperbaiki: '), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('empat ukuran dan dua skala teks', () {
    const ukuran = [(360.0, 640.0), (390.0, 844.0), (768.0, 1024.0), (1280.0, 800.0)];
    for (final (lebar, tinggi) in ukuran) {
      for (final skala in [1.0, 2.0]) {
        final nama = '${lebar.toInt()}x${tinggi.toInt()}, skala $skala';
        testWidgets('blokir dan peringatan, $nama', (tester) async {
          final s = siapkan(hasilBlokir());
          await tampil(tester, s, lebar: lebar, tinggi: tinggi, skala: skala);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Ada yang perlu diperbaiki'), findsOneWidget);
          await tester.tap(find.byKey(const Key('lipat-kesiapan')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });

        testWidgets('siap, $nama', (tester) async {
          final s = siapkan(hasilSiap());
          await tampil(tester, s, lebar: lebar, tinggi: tinggi, skala: skala);
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('lipat-kesiapan')));
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('kesiapan-siap')), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('galat memuat, $nama', (tester) async {
          final s = siapkan(null);
          s.fungsi.aturGalat(Kontrak.callableKelolaProgram, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiKelolaProgramKesiapan);
          await tampil(tester, s, lebar: lebar, tinggi: tinggi, skala: skala);
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('coba-lagi-kesiapan')), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('12 butir dalam header setinggi 40% layar, $nama', (tester) async {
          final s = siapkan(hasilBanyak());
          await tampil(tester, s, lebar: lebar, tinggi: tinggi, skala: skala, batas: tinggi * 0.4 - 60);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.tap(lipat);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.textContaining('Harus diperbaiki: '), findsNothing);
        });

        testWidgets('pemeriksaan ulang gagal dalam header setinggi 40% layar, $nama', (tester) async {
          final s = siapkan(hasilBanyak());
          await tampil(tester, s, lebar: lebar, tinggi: tinggi, skala: skala, batas: tinggi * 0.4 - 60);
          await tester.pumpAndSettle();
          gagalkan(s);
          for (var i = 0; i < 2; i++) {
            await tester.tap(lipat);
            await tester.pumpAndSettle();
          }
          expect(find.textContaining('Ini hasil pemeriksaan sebelumnya.'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('memuat, $nama', (tester) async {
          final s = siapkan(null);
          final tahan = s.fungsi.tahan(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramKesiapan);
          await tampil(tester, s, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(find.text('Memeriksa kesiapan program...'), findsOneWidget);
          expect(tester.takeException(), isNull);
          // Dijawab, supaya tidak ada panggilan yang masih ditunggu saat tes selesai.
          tahan.complete(const {});
          await tester.pumpAndSettle();
        });
      }
    }
  });
}
