import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show JenisProgram;
import 'package:portal/halaman/bimbel/admin/jadwal/kerangka_dialog.dart' show TombolIsian;
import 'package:portal/halaman/bimbel/admin/jadwal/pemilih_waktu.dart';
import 'package:portal/halaman/bimbel/admin/jadwal/pindah_langkah.dart';
import 'package:portal/halaman/bimbel/admin/langkah_jadwal.dart';
import 'package:portal/halaman/bimbel/admin/widget_program.dart' show SaluranBerubah, hurufJudulTanggalMaks;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/tema.dart';
import 'package:portal/util/bimbel/jadwal_grid.dart';
import 'package:portal/util/waktu.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../bantu/bantu_telusur.dart';

const pid = idProgramContoh;

/// 2027-03-01 adalah hari Senin; jam WIB.
DateTime wib(int bulan, int hari, int jam, [int menit = 0]) => dariWib(DateTime.utc(2027, bulan, hari), TimeOfDay(hour: jam, minute: menit));

Pertemuan pertemuan(String kelas, String mapel, int fase, {DateTime? mulai, DateTime? selesai, String judul = '', int bukaKe = 0, bool absenDibuka = false, List<GeserJadwal> riwayat = const []}) =>
    Pertemuan(
      id: idPertemuan(kelas, mapel, fase),
      kelas: kelas,
      mapel: mapel,
      fase: fase,
      mulai: mulai,
      selesai: selesai,
      judul: judul,
      bukaKe: bukaKe,
      absenDibuka: absenDibuka,
      riwayatJadwal: riwayat,
    );

const mapelId = ['pu', 'ppu', 'pbm', 'pk', 'lbi', 'lbe', 'pm'];

/// 42 pertemuan (2 kelas x 7 mapel x 3 fase). [isi] memberi jadwal per id; tanpa jadwal bila null.
List<Pertemuan> semuaPertemuan({(DateTime, DateTime)? Function(String id)? isi, Map<String, String> judul = const {}}) => [
  for (final f in [1, 2, 3])
    for (final m in mapelId)
      for (final k in ['A', 'B'])
        pertemuan(k, m, f, mulai: isi?.call(idPertemuan(k, m, f))?.$1, selesai: isi?.call(idPertemuan(k, m, f))?.$2, judul: judul[idPertemuan(k, m, f)] ?? ''),
];

ProgramBimbel program({
  StatusProgram status = StatusProgram.terbit,
  bool pertemuanDibuat = true,
  JenisProgram jenis = JenisProgram.bimbel,
  String mulaiFase1 = '2027-03-01',
}) =>
    ProgramBimbel(
      id: pid,
      jenis: jenis,
      judul: 'Program Uji',
      status: status,
      pertemuanDibuat: pertemuanDibuat,
      kelas: const ['A', 'B'],
      mapel: [for (final m in mapelId) Mapel(id: m, nama: 'Mapel ${m.toUpperCase()}', singkatan: m.toUpperCase())],
      fase: [
        Fase(no: 1, nama: 'Fase 1', mulai: mulaiFase1, selesai: '2027-03-14'),
        const Fase(no: 2, nama: 'Fase 2', mulai: '2027-03-15', selesai: '2027-03-28'),
        const Fase(no: 3, nama: 'Fase 3', mulai: '2027-03-29', selesai: '2027-04-11'),
      ],
    );

class Suasana {
  Suasana({this.fungsi, this.repo, required this.overrides});

  final FakeFungsiBimbel? fungsi;
  final FakeRepoBimbel? repo;
  final List<Override> overrides;
}

/// Pemilih palsu: tanggal dan jam dijawab antrean (bisa melampaui rentang, untuk menguji validasi lokal).
PemilihWaktu pemilihPalsu({List<DateTime?> tanggal = const [], List<TimeOfDay?> jam = const []}) {
  final t = [...tanggal];
  final j = [...jam];
  return PemilihWaktu(
    pilihTanggal: (context, {required pertama, required terakhir, required awal, bantuan}) async {
      expect(bantuan!.length, lessThanOrEqualTo(hurufJudulTanggalMaks), reason: bantuan);
      return t.isEmpty ? null : t.removeAt(0);
    },
    pilihJam: (context, {required awal, bantuan}) async => j.isEmpty ? null : j.removeAt(0),
  );
}

Suasana siapkan({
  ProgramBimbel? p,
  List<Pertemuan>? daftar,
  List<Slot>? slot,
  PemilihWaktu? pemilih,
  FakeFungsiBimbel? fungsi,
}) {
  final repo = FakeRepoBimbel();
  addTearDown(repo.tutup);
  repo.isiProgram(pid, p ?? program());
  repo.isiPertemuan(pid, daftar ?? semuaPertemuan());
  repo.isiSlot(pid, slot ?? const []);
  final f = fungsi ?? FakeFungsiBimbel();
  return Suasana(
    fungsi: f,
    repo: repo,
    overrides: [...overrideBimbel(repo: repo, fungsi: f, uid: uidAdminContoh), if (pemilih != null) pemilihWaktuProvider.overrideWithValue(pemilih)],
  );
}

Widget bungkus(Suasana s, {Widget? isi, void Function(String)? padaPindah}) => ProviderScope(
  overrides: s.overrides,
  child: MaterialApp(
    theme: buatTema(),
    home: Scaffold(
      body: NotificationListener<PindahLangkahNotification>(
        onNotification: (n) {
          padaPindah?.call(n.langkah);
          return true;
        },
        child: Padding(padding: const EdgeInsets.all(12), child: isi ?? const LangkahJadwal(programId: pid)),
      ),
    ),
  ),
);

Future<void> atur(WidgetTester tester, double lebar, double tinggi, {double skala = 1.0}) async {
  tester.view.physicalSize = Size(lebar, tinggi);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = skala;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> tampil(WidgetTester tester, Suasana s, {double lebar = 1280, double tinggi = 1800, double skala = 1.0, Widget? isi, void Function(String)? padaPindah}) async {
  await atur(tester, lebar, tinggi, skala: skala);
  await tester.pumpWidget(bungkus(s, isi: isi, padaPindah: padaPindah));
  await tester.pump();
  await tester.pump();
}

Future<void> ketuk(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

Finder sel(String id) => find.byKey(Key('sel-$id'));

/// Label [teks] di sel [id].
Finder labelSel(String id, String teks) => find.descendant(of: sel(id), matching: find.text(teks));

/// Item yang dikirim panggilan `aturJadwal` terakhir.
List<Object?> itemTerkirim(FakeFungsiBimbel f) =>
    f.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramAturJadwal).last.data['pertemuan']! as List<Object?>;

/// Slot Mapel PU kelas A dan B dengan fasilitator yang sama.
final slotSefasilitator = [
  for (final k in ['A', 'B'])
    Slot(id: '${k}_pu', kelas: k, mapel: 'pu', fasilitator: const [Orang(uid: 'f1', nama: 'Bu Rina')], fasilitatorUid: const ['f1']),
];

/// Satu jadwal dua jam dari jam 8 pada tanggal [hari] Maret.
(DateTime, DateTime) duaJam(int hari, {int jam = 8}) => (wib(3, hari, jam), wib(3, hari, jam + 2));

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('keadaan dasar', () {
    testWidgets('memuat lalu menampilkan grid kosong dengan ringkasan nol', (tester) async {
      final repo = FakeRepoBimbel();
      addTearDown(repo.tutup);
      final s = Suasana(repo: repo, overrides: overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uidAdminContoh));
      await tampil(tester, s);
      expect(find.text('Memuat jadwal...'), findsOneWidget);
      repo.isiProgram(pid, program());
      repo.isiPertemuan(pid, semuaPertemuan());
      await tester.pumpAndSettle();
      expect(find.text('Memuat jadwal...'), findsNothing);
      expect(find.text('0 dari 42 pertemuan sudah berjadwal.'), findsOneWidget);
      expect(find.text('Belum dijadwalkan'), findsNWidgets(14));
      expect(find.text('Fase 1: 1 Maret 2027 sampai 14 Maret 2027'), findsOneWidget);
      expect(find.byKey(const Key('fase-1')), findsOneWidget);
      expect(find.text('Fase 1 (0/14)'), findsOneWidget);
    });

    testWidgets('galat memuat program menampilkan pesan dan Coba lagi', (tester) async {
      final repo = FakeRepoBimbel();
      addTearDown(repo.tutup);
      repo.gagal(KunciRepo.program(pid), const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
      repo.isiPertemuan(pid, semuaPertemuan());
      final s = Suasana(repo: repo, overrides: overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uidAdminContoh));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('program tidak ditemukan', (tester) async {
      final s = siapkan();
      s.repo!.isiProgram(pid, null);
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.text('Program tidak ditemukan'), findsOneWidget);
    });

    testWidgets('pertemuan belum dibuat: arahan ke langkah Struktur', (tester) async {
      final s = siapkan(p: program(pertemuanDibuat: false), daftar: const []);
      String? tujuan;
      await tampil(tester, s, padaPindah: (l) => tujuan = l);
      await tester.pumpAndSettle();
      expect(find.text('Pertemuan belum dibuat'), findsOneWidget);
      expect(find.byKey(const Key('simpan-jadwal')), findsNothing);
      await tester.tap(find.text('Ke langkah Struktur'));
      await tester.pump();
      expect(tujuan, 'struktur');
    });

    testWidgets('seminar tidak punya jadwal pertemuan', (tester) async {
      final s = siapkan(p: program(jenis: JenisProgram.seminar));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.text('Jadwal hanya untuk program bimbel'), findsOneWidget);
    });

    testWidgets('grid terisi menampilkan tanggal, jam, judul, dan ringkasan per fase', (tester) async {
      final s = siapkan(
        daftar: semuaPertemuan(
          isi: (id) => id == 'A_mapel' ? null : (id == 'A_pu_1' ? duaJam(1) : (id == 'B_pu_1' ? duaJam(1, jam: 10) : (id == 'A_pu_2' ? (wib(3, 15, 9), wib(3, 15, 11)) : null))),
          judul: {'A_pu_1': 'Pembuka'},
        ),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.text('3 dari 42 pertemuan sudah berjadwal.'), findsOneWidget);
      expect(find.text('Fase 1 (2/14)'), findsOneWidget);
      expect(find.text('Fase 2 (1/14)'), findsOneWidget);
      expect(find.descendant(of: sel('A_pu_1'), matching: find.text('Sen, 1 Mar 2027')), findsOneWidget);
      expect(find.descendant(of: sel('A_pu_1'), matching: find.text('08.00 sampai 10.00\u00a0WIB')), findsOneWidget);
      expect(find.descendant(of: sel('B_pu_1'), matching: find.text('10.00 sampai 12.00\u00a0WIB')), findsOneWidget);
      expect(find.descendant(of: sel('A_pu_1'), matching: find.text('Pembuka')), findsOneWidget);
      expect(find.descendant(of: sel('A_ppu_1'), matching: find.text('Belum dijadwalkan')), findsOneWidget);
      await ketuk(tester, find.byKey(const Key('fase-2')));
      expect(find.text('Fase 2: 15 Maret 2027 sampai 28 Maret 2027'), findsOneWidget);
      expect(find.descendant(of: sel('A_pu_2'), matching: find.text('Sen, 15 Mar 2027')), findsOneWidget);
    });

    testWidgets('ponsel memakai kartu per mapel dengan label kelas', (tester) async {
      final s = siapkan();
      await tampil(tester, s, lebar: 360, tinggi: 640);
      await tester.pumpAndSettle();
      expect(find.text('Kelas A'), findsNWidgets(7));
      expect(find.text('Kelas B'), findsNWidgets(7));
      expect(tester.takeException(), isNull);
    });

    testWidgets('dipakai di dalam penggulir tanpa tinggi terbatas tidak melempar galat', (tester) async {
      final s = siapkan();
      await tampil(tester, s, isi: const SingleChildScrollView(child: LangkahJadwal(programId: pid)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ringkasan-jadwal')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('mengubah dan menyimpan', () {
    testWidgets('editor sel mengisi jadwal, ditandai belum disimpan, dan Simpan hanya mengirim sel yang berubah', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'diterapkan': 1, 'peringatan': <Object?>[]}, aksi: Kontrak.aksiKelolaProgramAturJadwal);
      final s = siapkan(
        fungsi: fungsi,
        daftar: semuaPertemuan(isi: (id) => id == 'B_pu_1' ? duaJam(2) : null),
        pemilih: pemilihPalsu(tanggal: [DateTime.utc(2027, 3, 1)], jam: [const TimeOfDay(hour: 8, minute: 0), const TimeOfDay(hour: 10, minute: 0)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.byKey(const Key('simpan-jadwal'))).onPressed, isNull);
      await ketuk(tester, sel('A_pu_1'));
      expect(find.text('Kelas A, Mapel PU, Fase 1'), findsOneWidget);
      final isian = find.byType(TombolIsian);
      await tester.tap(isian.at(0));
      await tester.pumpAndSettle();
      await tester.tap(isian.at(1));
      await tester.pumpAndSettle();
      await tester.tap(isian.at(2));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('durasi-sel')), findsOneWidget);
      expect(find.text('Durasi: 2 jam'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Pembuka');
      await tester.tap(find.text('Terapkan'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: sel('A_pu_1'), matching: find.text('Belum disimpan')), findsOneWidget);
      expect(find.text('Simpan (1 perubahan)'), findsOneWidget);
      expect(find.descendant(of: sel('B_pu_1'), matching: find.text('Belum disimpan')), findsNothing);

      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      final panggilan = fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramAturJadwal);
      expect(panggilan, hasLength(1));
      final kirim = panggilan.single.data['pertemuan'] as List;
      expect(kirim, hasLength(1));
      final item = kirim.single as Map;
      expect(item['id'], 'A_pu_1');
      expect(item['mulaiMs'], wib(3, 1, 8).millisecondsSinceEpoch);
      expect(item['selesaiMs'], wib(3, 1, 10).millisecondsSinceEpoch);
      expect(item['judul'], 'Pembuka');
      expect(find.text('Jadwal tersimpan (1 pertemuan).'), findsOneWidget);
      expect(find.descendant(of: sel('A_pu_1'), matching: find.text('Belum disimpan')), findsNothing);
      expect(find.text('Simpan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sel di luar rentang fase ditolak dengan pesan server dan tidak bisa diterapkan', (tester) async {
      final s = siapkan(
        pemilih: pemilihPalsu(tanggal: [DateTime.utc(2027, 3, 20)], jam: [const TimeOfDay(hour: 8, minute: 0), const TimeOfDay(hour: 10, minute: 0)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      final isian = find.byType(TombolIsian);
      for (var i = 0; i < 3; i++) {
        await tester.tap(isian.at(i));
        await tester.pumpAndSettle();
      }
      expect(find.byKey(const Key('galat-sel')), findsOneWidget);
      expect(find.text('Waktu di luar rentang Fase 1.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Terapkan')).onPressed, isNull);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(find.text('Simpan'), findsOneWidget);
    });

    testWidgets('jam selesai sebelum mulai ditolak dan durasi terlalu pendek ditolak', (tester) async {
      final s = siapkan(
        pemilih: pemilihPalsu(
          tanggal: [DateTime.utc(2027, 3, 1)],
          jam: [const TimeOfDay(hour: 10, minute: 0), const TimeOfDay(hour: 9, minute: 0), const TimeOfDay(hour: 10, minute: 5)],
        ),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      final isian = find.byType(TombolIsian);
      for (var i = 0; i < 3; i++) {
        await tester.tap(isian.at(i));
        await tester.pumpAndSettle();
      }
      expect(find.text('Jam selesai harus setelah jam mulai.'), findsOneWidget);
      await tester.tap(isian.at(2));
      await tester.pumpAndSettle();
      expect(find.text('Durasi pertemuan harus 15 menit sampai 6 jam.'), findsOneWidget);
    });

    testWidgets('jam selesai mengikuti jam mulai dengan lama yang sama, sampai dipilih sendiri (A-207)', (tester) async {
      final s = siapkan(
        daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? (wib(3, 1, 19), wib(3, 1, 21)) : null),
        pemilih: pemilihPalsu(jam: [for (final j in [10, 13, 9, 8]) TimeOfDay(hour: j, minute: 0)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      Finder selesai(String nilai) => find.descendant(of: find.widgetWithText(OutlinedButton, 'Jam selesai (WIB)'), matching: find.text(nilai));
      await ketuk(tester, sel('A_pu_1'));
      await ketuk(tester, find.text('Jam mulai (WIB)'));
      expect(selesai('12.00'), findsOneWidget);
      expect(find.byKey(const Key('galat-sel')), findsNothing);
      await ketuk(tester, find.text('Jam selesai (WIB)'));
      await ketuk(tester, find.text('Jam mulai (WIB)'));
      expect(selesai('13.00'), findsOneWidget, reason: 'sudah dipilih sendiri');
      await ketuk(tester, find.text('Batal'));
      // Sel yang belum berjadwal tidak punya lama yang bisa diikuti.
      await ketuk(tester, sel('B_pu_1'));
      await ketuk(tester, find.text('Jam mulai (WIB)'));
      expect(selesai('Pilih'), findsOneWidget);
    });

    testWidgets('Kosongkan pada pertemuan yang absennya pernah dibuka bertanya dulu (A-207)', (tester) async {
      for (final (bukaKe, absenDibuka) in [(2, false), (0, true)]) {
        final s = siapkan(
          daftar: [pertemuan('A', 'pu', 1, mulai: wib(3, 1, 8), selesai: wib(3, 1, 10), bukaKe: bukaKe, absenDibuka: absenDibuka)],
        );
        await tampil(tester, s);
        await tester.pumpAndSettle();
        Future<void> kosongkan(String jawab) async {
          await ketuk(tester, sel('A_pu_1'));
          await ketuk(tester, find.text('Kosongkan'));
          expect(find.text('Kosongkan jadwal?'), findsOneWidget);
          expect(
            find.text(
              'Absen pertemuan ini pernah dibuka. Selama jadwalnya kosong, daftar hadir, bonus, dan abstraknya tidak bisa diubah. '
              'Poin yang sudah diberikan tidak berubah.',
            ),
            findsOneWidget,
          );
          await ketuk(tester, find.text(jawab));
          expect(find.text('Kosongkan jadwal?'), findsNothing);
        }

        await kosongkan('Batal');
        expect(find.descendant(of: sel('A_pu_1'), matching: find.text('08.00 sampai 10.00\u00a0WIB')), findsOneWidget);
        expect(find.text('Belum disimpan'), findsNothing);
        await kosongkan('Kosongkan');
        expect(find.descendant(of: sel('A_pu_1'), matching: find.text('Belum dijadwalkan')), findsOneWidget);
        // Sel yang sudah kosong di layar tidak ditanya lagi.
        await ketuk(tester, sel('A_pu_1'));
        await tester.enterText(find.byType(TextField), 'Latihan soal');
        await ketuk(tester, find.text('Terapkan'));
        expect(find.text('Kosongkan jadwal?'), findsNothing);
        expect(find.descendant(of: sel('A_pu_1'), matching: find.text('Latihan soal')), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('Kosongkan mengirim mulai dan selesai null', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'diterapkan': 1}, aksi: Kontrak.aksiKelolaProgramAturJadwal);
      final s = siapkan(fungsi: fungsi, daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : null));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await tester.tap(find.text('Kosongkan'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: sel('A_pu_1'), matching: find.text('Belum disimpan')), findsOneWidget);
      expect(find.text('0 dari 42 pertemuan sudah berjadwal.'), findsOneWidget);
      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      expect(itemTerkirim(fungsi), [
        {
          'id': 'A_pu_1',
          'mulaiMs': null,
          'selesaiMs': null,
          'dasar': {'mulaiMs': wib(3, 1, 8).millisecondsSinceEpoch, 'selesaiMs': wib(3, 1, 10).millisecondsSinceEpoch},
        },
      ]);
    });

    testWidgets('mengubah judul saja mengirim judul tanpa waktu', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'diterapkan': 1}, aksi: Kontrak.aksiKelolaProgramAturJadwal);
      final s = siapkan(fungsi: fungsi, daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : null));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await tester.enterText(find.byType(TextField), 'Latihan soal');
      await tester.tap(find.text('Terapkan'));
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      expect(itemTerkirim(fungsi), [
        {
          'id': 'A_pu_1',
          'judul': 'Latihan soal',
          'dasar': {'judul': ''},
        },
      ]);
    });

    testWidgets('galat server saat menyimpan: pesan tampil dan perubahan tetap ada', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableKelolaProgram, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau), aksi: Kontrak.aksiKelolaProgramAturJadwal);
      final s = siapkan(fungsi: fungsi, daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : null));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await tester.enterText(find.byType(TextField), 'Baru');
      await tester.tap(find.text('Terapkan'));
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(find.text('Simpan (1 perubahan)'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('simpan-jadwal'))).onPressed, isNotNull);
    });

    testWidgets('tombol dinonaktifkan selama menyimpan', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final tahan = fungsi.tahan(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramAturJadwal);
      final s = siapkan(fungsi: fungsi, daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : null));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await tester.enterText(find.byType(TextField), 'Baru');
      await tester.tap(find.text('Terapkan'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('simpan-jadwal')));
      await tester.tap(find.byKey(const Key('simpan-jadwal')));
      await tester.pump();
      expect(find.text('Menyimpan...'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('simpan-jadwal'))).onPressed, isNull);
      expect(tester.widget<OutlinedButton>(find.byKey(const Key('isian-cepat'))).onPressed, isNull);
      tahan.complete({'diterapkan': 1});
      await tester.pumpAndSettle();
      expect(find.text('Menyimpan...'), findsNothing);
      expect(find.text('Jadwal tersimpan (1 pertemuan).'), findsOneWidget);
    });

    testWidgets('Buang perubahan mengembalikan sel ke data server setelah konfirmasi', (tester) async {
      final s = siapkan(daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : null));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await tester.tap(find.text('Kosongkan'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('buang-perubahan')), findsOneWidget);
      await ketuk(tester, find.byKey(const Key('buang-perubahan')));
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('buang-perubahan')), findsNothing);
      expect(find.descendant(of: sel('A_pu_1'), matching: find.text('Sen, 1 Mar 2027')), findsOneWidget);
    });
  });

  group('jadwal yang diubah orang lain selagi disunting (A-207)', () {
    FakeFungsiBimbel fungsiSimpan() => FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'diterapkan': 1}, aksi: Kontrak.aksiKelolaProgramAturJadwal);
    List<Pertemuan> dengan((DateTime, DateTime)? jadwal, {String judul = ''}) =>
        semuaPertemuan(isi: (id) => id == 'A_pu_1' ? jadwal : null, judul: {'A_pu_1': judul});
    Finder diSel(String teks) => find.descendant(of: sel('A_pu_1'), matching: find.text(teks));

    /// Ubah A_pu_1 di layar menjadi 10.00-12.00 (tanggal tetap 5 Maret, atau 5 Maret bila tadinya kosong), tanpa menyimpan.
    Future<Suasana> ubahJam(WidgetTester tester, {FakeFungsiBimbel? fungsi, (DateTime, DateTime)? awal}) async {
      final s = siapkan(
        fungsi: fungsi,
        daftar: dengan(awal),
        pemilih: pemilihPalsu(tanggal: [DateTime.utc(2027, 3, 5)], jam: [const TimeOfDay(hour: 10, minute: 0), const TimeOfDay(hour: 12, minute: 0)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      final isian = find.byType(TombolIsian);
      for (var i = 0; i < 3; i++) {
        await ketuk(tester, isian.at(i));
      }
      await ketuk(tester, find.text('Terapkan'));
      expect(diSel('10.00 sampai 12.00\u00a0WIB'), findsOneWidget);
      expect(diSel('Belum disimpan'), findsOneWidget);
      return s;
    }

    testWidgets('Terapkan tanpa perubahan tidak menandai sel, dan Geser dengan alasan tetap ada', (tester) async {
      final s = siapkan(daftar: dengan(duaJam(5)));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await ketuk(tester, find.text('Terapkan'));
      s.repo!.isiPertemuan(pid, dengan(duaJam(11, jam: 19)));
      await tester.pumpAndSettle();
      expect(diSel('19.00 sampai 21.00\u00a0WIB'), findsOneWidget, reason: 'sel mengikuti jadwal yang digeser orang lain');
      expect(find.text('Belum disimpan'), findsNothing);
      await ketuk(tester, sel('A_pu_1'));
      expect(find.byKey(const Key('geser-dengan-alasan')), findsOneWidget);
    });

    testWidgets('digeser selagi judulnya diubah: jam baru tampil dan hanya judul yang dikirim', (tester) async {
      final fungsi = fungsiSimpan();
      final s = siapkan(fungsi: fungsi, daftar: dengan(duaJam(5), judul: 'Pengantar'));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await tester.enterText(find.byType(TextField), 'Latihan soal');
      await ketuk(tester, find.text('Terapkan'));
      s.repo!.isiPertemuan(pid, dengan(duaJam(11, jam: 19), judul: 'Pengantar'));
      await tester.pumpAndSettle();
      expect(diSel('Kam, 11 Mar 2027'), findsOneWidget);
      expect(diSel('19.00 sampai 21.00\u00a0WIB'), findsOneWidget);
      expect(diSel('Latihan soal'), findsOneWidget);
      expect(find.textContaining('diubah orang lain'), findsNothing);
      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      expect(itemTerkirim(fungsi), [
        {
          'id': 'A_pu_1',
          'judul': 'Latihan soal',
          'dasar': {'judul': 'Pengantar'},
        },
      ]);
    });

    testWidgets('judul diganti orang lain selagi jamnya diisi: judul baru tampil dan hanya jam yang dikirim', (tester) async {
      // Judul bawaan ikut berganti saat admin lain mengganti nama fase di langkah Struktur (A-206).
      List<Pertemuan> berjudul(String fase) => semuaPertemuan(judul: {'A_pu_1': 'PU $fase Kelas A', 'A_ppu_1': 'PPU $fase Kelas A'});
      final fungsi = fungsiSimpan();
      final s = siapkan(
        fungsi: fungsi,
        daftar: berjudul('Fase 1'),
        pemilih: pemilihPalsu(tanggal: [DateTime.utc(2027, 3, 5)], jam: [const TimeOfDay(hour: 10, minute: 0), const TimeOfDay(hour: 12, minute: 0)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await ketuk(tester, find.text('Lihat pratinjau'));
      await ketuk(tester, find.widgetWithText(FilledButton, 'Terapkan'));
      await ketuk(tester, sel('A_pu_1'));
      for (var i = 0; i < 3; i++) {
        await ketuk(tester, find.byType(TombolIsian).at(i));
      }
      await ketuk(tester, find.text('Terapkan'));

      s.repo!.isiPertemuan(pid, berjudul('Pendalaman'));
      await tester.pumpAndSettle();
      expect(diSel('PU Pendalaman Kelas A'), findsOneWidget);
      expect(labelSel('A_ppu_1', 'PPU Pendalaman Kelas A'), findsOneWidget);
      expect(find.textContaining('diubah orang lain'), findsNothing);
      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      expect(itemTerkirim(fungsi), hasLength(14));
      for (final item in itemTerkirim(fungsi).cast<Map<Object?, Object?>>()) {
        expect(item.keys, unorderedEquals(['id', 'mulaiMs', 'selesaiMs', 'dasar']), reason: '${item['id']}');
        expect(item['dasar'], {'mulaiMs': null, 'selesaiMs': null}, reason: '${item['id']}');
      }
    });

    testWidgets('jam yang sama diubah orang lain: sel bertanda dan Simpan ditahan', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final s = await ubahJam(tester, fungsi: fungsi, awal: duaJam(5));
      s.repo!.isiPertemuan(pid, dengan(duaJam(11, jam: 19)));
      await tester.pumpAndSettle();
      expect(diSel('Diubah orang lain menjadi Kam 11 Mar 19.00 sampai 21.00\u00a0WIB'), findsOneWidget);
      expect(diSel('10.00 sampai 12.00\u00a0WIB'), findsOneWidget, reason: 'isian admin tidak dibuang');
      // Sel bentrok ada di Fase 1; Simpan membukanya walau yang tampil Fase 2.
      await ketuk(tester, find.byKey(const Key('fase-2')));
      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      expect(find.text('1 sel baru diubah orang lain. Pilih dulu isinya.'), findsOneWidget);
      expect(sel('A_pu_1'), findsOneWidget);
      expect(fungsi.panggilan, isEmpty);
    });

    testWidgets('Pakai yang terbaru membuang isian jam sel itu', (tester) async {
      final s = await ubahJam(tester, awal: duaJam(5));
      s.repo!.isiPertemuan(pid, dengan(duaJam(11, jam: 19)));
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      expect(find.descendant(of: find.byType(Dialog), matching: find.text('Diubah orang lain menjadi Kam 11 Mar 19.00 sampai 21.00\u00a0WIB')), findsOneWidget);
      await ketuk(tester, find.text('Pakai yang terbaru'));
      expect(find.byType(Dialog), findsNothing);
      expect(diSel('19.00 sampai 21.00\u00a0WIB'), findsOneWidget);
      expect(find.text('Belum disimpan'), findsNothing);
      expect(find.textContaining('diubah orang lain'), findsNothing);
    });

    testWidgets('Tetap pakai isianku melepas tahanan dan mengirim jadwal terbaru sebagai dasar', (tester) async {
      final fungsi = fungsiSimpan();
      final s = await ubahJam(tester, fungsi: fungsi, awal: duaJam(5));
      s.repo!.isiPertemuan(pid, dengan(duaJam(11, jam: 19)));
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await ketuk(tester, find.text('Tetap pakai isianku'));
      expect(diSel('10.00 sampai 12.00\u00a0WIB'), findsOneWidget);
      expect(diSel('Belum disimpan'), findsOneWidget);
      expect(find.textContaining('Diubah orang lain'), findsNothing);
      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      expect(itemTerkirim(fungsi), [
        {
          'id': 'A_pu_1',
          'mulaiMs': wib(3, 5, 10).millisecondsSinceEpoch,
          'selesaiMs': wib(3, 5, 12).millisecondsSinceEpoch,
          'dasar': {'mulaiMs': wib(3, 11, 19).millisecondsSinceEpoch, 'selesaiMs': wib(3, 11, 21).millisecondsSinceEpoch},
        },
      ]);
    });

    testWidgets('sel kosong yang diisi orang lain selagi disunting bertanda', (tester) async {
      final s = await ubahJam(tester);
      s.repo!.isiPertemuan(pid, dengan(duaJam(11, jam: 19)));
      await tester.pumpAndSettle();
      expect(diSel('Diubah orang lain menjadi Kam 11 Mar 19.00 sampai 21.00\u00a0WIB'), findsOneWidget);
      // Diisi sama persis dengan isian admin: tidak ada lagi yang perlu disimpan.
      s.repo!.isiPertemuan(pid, dengan((wib(3, 5, 10), wib(3, 5, 12))));
      await tester.pumpAndSettle();
      expect(find.textContaining('Diubah orang lain'), findsNothing);
      expect(find.text('Belum disimpan'), findsNothing);
    });

    testWidgets('jadwal yang dikosongkan dan judul yang diganti orang lain disebut apa adanya', (tester) async {
      final s = await ubahJam(tester, awal: duaJam(5));
      s.repo!.isiPertemuan(pid, dengan(null));
      await tester.pumpAndSettle();
      expect(diSel('Jadwalnya dikosongkan orang lain'), findsOneWidget);
      await ketuk(tester, sel('A_pu_1'));
      await ketuk(tester, find.text('Pakai yang terbaru'));
      expect(diSel('Belum dijadwalkan'), findsOneWidget);
      await ketuk(tester, sel('A_pu_1'));
      await tester.enterText(find.byType(TextField), 'Latihan soal');
      await ketuk(tester, find.text('Terapkan'));
      s.repo!.isiPertemuan(pid, dengan(null, judul: 'Logika'));
      await tester.pumpAndSettle();
      expect(diSel('Judul diubah orang lain menjadi "Logika"'), findsOneWidget);
    });

    testWidgets('bentrok jam tidak membuang judul yang diubah di sel yang sama', (tester) async {
      final s = await ubahJam(tester, awal: duaJam(5));
      await ketuk(tester, sel('A_pu_1'));
      await tester.enterText(find.byType(TextField), 'Latihan soal');
      await ketuk(tester, find.text('Terapkan'));
      s.repo!.isiPertemuan(pid, dengan(duaJam(11, jam: 19)));
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await ketuk(tester, find.text('Pakai yang terbaru'));
      expect(diSel('19.00 sampai 21.00\u00a0WIB'), findsOneWidget);
      expect(diSel('Latihan soal'), findsOneWidget);
      expect(diSel('Belum disimpan'), findsOneWidget);
    });

    testWidgets('jam yang baru dipilih di sel yang bertanda ikut dibawa Tetap pakai isianku', (tester) async {
      final fungsi = fungsiSimpan();
      final s = siapkan(
        fungsi: fungsi,
        daftar: dengan(duaJam(5)),
        pemilih: pemilihPalsu(jam: [for (final j in [10, 12, 14, 16]) TimeOfDay(hour: j, minute: 0)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      Future<void> pilihJam() async {
        await ketuk(tester, sel('A_pu_1'));
        await ketuk(tester, find.text('Jam mulai (WIB)'));
        await ketuk(tester, find.text('Jam selesai (WIB)'));
      }

      await pilihJam();
      await ketuk(tester, find.text('Terapkan'));
      s.repo!.isiPertemuan(pid, dengan(duaJam(11, jam: 19)));
      await tester.pumpAndSettle();
      await pilihJam();
      await tester.enterText(find.byType(TextField), 'Latihan soal');
      await ketuk(tester, find.text('Tetap pakai isianku'));
      expect(diSel('14.00 sampai 16.00\u00a0WIB'), findsOneWidget);
      expect(find.textContaining('Diubah orang lain'), findsNothing);
      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      expect(itemTerkirim(fungsi), [
        {
          'id': 'A_pu_1',
          'mulaiMs': wib(3, 5, 14).millisecondsSinceEpoch,
          'selesaiMs': wib(3, 5, 16).millisecondsSinceEpoch,
          'judul': 'Latihan soal',
          'dasar': {'mulaiMs': wib(3, 11, 19).millisecondsSinceEpoch, 'selesaiMs': wib(3, 11, 21).millisecondsSinceEpoch, 'judul': ''},
        },
      ]);
    });

    testWidgets('judul yang baru diketik di sel yang bertanda tetap ada sesudah Pakai yang terbaru', (tester) async {
      final fungsi = fungsiSimpan();
      final s = await ubahJam(tester, fungsi: fungsi, awal: duaJam(5));
      s.repo!.isiPertemuan(pid, dengan(duaJam(11, jam: 19)));
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await tester.enterText(find.byType(TextField), 'Latihan soal');
      await ketuk(tester, find.text('Pakai yang terbaru'));
      expect(diSel('19.00 sampai 21.00\u00a0WIB'), findsOneWidget);
      expect(diSel('Latihan soal'), findsOneWidget);
      expect(diSel('Belum disimpan'), findsOneWidget);
      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      expect(itemTerkirim(fungsi), [
        {
          'id': 'A_pu_1',
          'judul': 'Latihan soal',
          'dasar': {'judul': ''},
        },
      ]);
    });

    testWidgets('jam yang belum lengkap atau salah menahan tombol yang akan memakainya', (tester) async {
      bool aktif(String teks) => tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, teks)).onPressed != null;
      final s = siapkan(
        daftar: dengan(null),
        pemilih: pemilihPalsu(tanggal: [DateTime.utc(2027, 3, 5)], jam: [for (final j in [10, 12, 9]) TimeOfDay(hour: j, minute: 0)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await tester.enterText(find.byType(TextField), 'Latihan soal');
      await ketuk(tester, find.text('Terapkan'));
      s.repo!.isiPertemuan(pid, dengan(null, judul: 'Logika'));
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      expect([aktif('Pakai yang terbaru'), aktif('Tetap pakai isianku')], [true, true]);
      await ketuk(tester, find.text('Tanggal'));
      expect(find.textContaining('Lengkapi tanggal, jam mulai, dan jam selesai'), findsOneWidget);
      expect([aktif('Pakai yang terbaru'), aktif('Tetap pakai isianku')], [false, false]);
      await ketuk(tester, find.text('Jam mulai (WIB)'));
      await ketuk(tester, find.text('Jam selesai (WIB)'));
      await ketuk(tester, find.text('Pakai yang terbaru'));
      expect(diSel('10.00 sampai 12.00\u00a0WIB'), findsOneWidget);
      expect(diSel('Logika'), findsOneWidget);

      // Jamnya sendiri yang bentrok: Pakai yang terbaru tidak memakai jam di kolom, jadi tetap bisa ditekan.
      s.repo!.isiPertemuan(pid, dengan(duaJam(11, jam: 19), judul: 'Logika'));
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await ketuk(tester, find.text('Jam selesai (WIB)'));
      expect(find.byKey(const Key('galat-sel')), findsOneWidget);
      expect([aktif('Pakai yang terbaru'), aktif('Tetap pakai isianku')], [true, false]);
      await ketuk(tester, find.text('Pakai yang terbaru'));
      expect(diSel('19.00 sampai 21.00\u00a0WIB'), findsOneWidget);
      expect(find.text('Belum disimpan'), findsNothing);
    });

    testWidgets('di sel yang bertanda, mengganti judul saja tidak memutuskan jamnya; mengganti jam memutuskan', (tester) async {
      final fungsi = fungsiSimpan();
      final s = siapkan(
        fungsi: fungsi,
        daftar: dengan(duaJam(5)),
        pemilih: pemilihPalsu(jam: [for (final j in [10, 12, 14, 16]) TimeOfDay(hour: j, minute: 0)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      Future<void> isiJam() async {
        await ketuk(tester, sel('A_pu_1'));
        await ketuk(tester, find.text('Jam mulai (WIB)'));
        await ketuk(tester, find.text('Jam selesai (WIB)'));
        await ketuk(tester, find.text('Terapkan'));
      }

      await isiJam();
      s.repo!.isiPertemuan(pid, dengan(duaJam(11, jam: 19)));
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await tester.enterText(find.byType(TextField), 'Latihan soal');
      await ketuk(tester, find.text('Terapkan'));
      expect(diSel('Diubah orang lain menjadi Kam 11 Mar 19.00 sampai 21.00\u00a0WIB'), findsOneWidget);
      await isiJam();
      expect(find.textContaining('Diubah orang lain'), findsNothing);
      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      expect(itemTerkirim(fungsi), [
        {
          'id': 'A_pu_1',
          'mulaiMs': wib(3, 5, 14).millisecondsSinceEpoch,
          'selesaiMs': wib(3, 5, 16).millisecondsSinceEpoch,
          'judul': 'Latihan soal',
          'dasar': {'mulaiMs': wib(3, 11, 19).millisecondsSinceEpoch, 'selesaiMs': wib(3, 11, 21).millisecondsSinceEpoch, 'judul': ''},
        },
      ]);
    });

    testWidgets('mengubah lagi sel yang baru tersimpan tidak dianggap bentrok dengan simpanan sendiri', (tester) async {
      final fungsi = fungsiSimpan();
      final s = siapkan(
        fungsi: fungsi,
        daftar: dengan(duaJam(5)),
        pemilih: pemilihPalsu(jam: [for (final j in [10, 12, 14, 16]) TimeOfDay(hour: j, minute: 0)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        if (i == 1) {
          // Simpanan pertama sudah diterima server, tetapi datanya belum sampai lagi ke layar ini.
          await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
        }
        await ketuk(tester, sel('A_pu_1'));
        await ketuk(tester, find.text('Jam mulai (WIB)'));
        await ketuk(tester, find.text('Jam selesai (WIB)'));
        await ketuk(tester, find.text('Terapkan'));
      }
      s.repo!.isiPertemuan(pid, dengan((wib(3, 5, 10), wib(3, 5, 12))));
      await tester.pumpAndSettle();
      expect(find.textContaining('Diubah orang lain'), findsNothing);
      expect(diSel('14.00 sampai 16.00\u00a0WIB'), findsOneWidget);
      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      expect(itemTerkirim(fungsi), [
        {
          'id': 'A_pu_1',
          'mulaiMs': wib(3, 5, 14).millisecondsSinceEpoch,
          'selesaiMs': wib(3, 5, 16).millisecondsSinceEpoch,
          'dasar': {'mulaiMs': wib(3, 5, 10).millisecondsSinceEpoch, 'selesaiMs': wib(3, 5, 12).millisecondsSinceEpoch},
        },
      ]);
    });

    testWidgets('sesudah tersimpan, sel mengikuti server walau orang lain langsung mengubahnya lagi', (tester) async {
      final s = await ubahJam(tester, fungsi: fungsiSimpan(), awal: duaJam(5));
      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      expect(diSel('10.00 sampai 12.00\u00a0WIB'), findsOneWidget);
      s.repo!.isiPertemuan(pid, dengan(duaJam(11, jam: 19)));
      await tester.pumpAndSettle();
      expect(diSel('19.00 sampai 21.00\u00a0WIB'), findsOneWidget);
      expect(find.text('Belum disimpan'), findsNothing);
    });

    testWidgets('tidak overflow di ponsel dengan teks besar', (tester) async {
      final s = siapkan(
        daftar: dengan(duaJam(5)),
        pemilih: pemilihPalsu(jam: [const TimeOfDay(hour: 9, minute: 0)]),
      );
      await tampil(tester, s, lebar: 360, tinggi: 640, skala: 2);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await ketuk(tester, find.text('Jam mulai (WIB)'));
      await ketuk(tester, find.text('Terapkan'));
      s.repo!.isiPertemuan(pid, dengan(duaJam(11, jam: 19)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await ketuk(tester, sel('A_pu_1'));
      expect(find.text('Pakai yang terbaru'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('lapor perubahan ke editor program', () {
    testWidgets('ada perubahan: true sekali; dibuang: false', (tester) async {
      final lapor = <bool>[];
      final s = siapkan(daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : null));
      await tampil(tester, s, isi: SaluranBerubah(padaBerubah: lapor.add, child: const LangkahJadwal(programId: pid)));
      await tester.pumpAndSettle();
      expect(lapor, isEmpty);
      await ketuk(tester, sel('A_pu_1'));
      await tester.tap(find.text('Kosongkan'));
      await tester.pumpAndSettle();
      expect(lapor, [true]);
      await ketuk(tester, find.byKey(const Key('buang-perubahan')));
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();
      expect(lapor, [true, false]);
    });

    testWidgets('disimpan: false', (tester) async {
      final lapor = <bool>[];
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableKelolaProgram, {'diterapkan': 1, 'peringatan': <Object?>[]}, aksi: Kontrak.aksiKelolaProgramAturJadwal);
      final s = siapkan(fungsi: fungsi, daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : null));
      await tampil(tester, s, isi: SaluranBerubah(padaBerubah: lapor.add, child: const LangkahJadwal(programId: pid)));
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await tester.tap(find.text('Kosongkan'));
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      expect(lapor, [true, false]);
    });
  });

  group('peringatan bentrok', () {
    testWidgets('bentrok lokal ditampilkan, bisa ditekan untuk menyorot sel, dan tidak memblokir simpan', (tester) async {
      final s = siapkan(
        daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : (id == 'A_ppu_1' ? duaJam(1, jam: 9) : null)),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('judul-peringatan')), findsOneWidget);
      expect(find.text('Ada 1 jadwal yang bertabrakan'), findsOneWidget);
      expect(find.textContaining('Kelas yang sama punya dua pertemuan bersamaan'), findsOneWidget);
      expect(find.text('Bentrok'), findsNWidgets(2), reason: 'kedua selnya bertanda sebelum peringatannya ditekan');
      await ketuk(tester, find.byKey(const Key('peringatan-kelas|A_ppu_1,A_pu_1|')));
      expect(find.descendant(of: sel('A_pu_1'), matching: find.text('Bentrok')), findsOneWidget);
      expect(find.descendant(of: sel('A_ppu_1'), matching: find.text('Bentrok')), findsOneWidget);
    });

    testWidgets('sel yang bertabrakan selalu berlabel Bentrok dan jumlahnya ada di tombol fase, sampai salah satunya dipindah (A-207)', (tester) async {
      final semantik = tester.ensureSemantics();
      final s = siapkan(
        daftar: semuaPertemuan(
          isi: (id) => switch (id) {
            'A_pu_1' => duaJam(1),
            'A_ppu_1' => duaJam(1, jam: 9),
            'B_pu_1' => duaJam(2),
            'A_pu_2' || 'A_ppu_2' || 'A_pbm_2' => (wib(3, 15, 8), wib(3, 15, 10)),
            _ => null,
          },
        ),
        pemilih: pemilihPalsu(jam: [const TimeOfDay(hour: 13, minute: 0)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(labelSel('A_pu_1', 'Bentrok'), findsOneWidget);
      expect(labelSel('A_ppu_1', 'Bentrok'), findsOneWidget);
      expect(labelSel('B_pu_1', 'Bentrok'), findsNothing);
      expect(find.semantics.byLabel(RegExp('^Kelas A, Mapel PPU, Fase 1.*bentrok dengan jadwal lain')), findsOne);
      expect(find.text('Fase 1 (3/14, 1 bentrok)'), findsOneWidget);
      expect(find.text('Fase 2 (3/14, 3 bentrok)'), findsOneWidget);
      expect(find.text('Fase 3 (0/14)'), findsOneWidget);

      await ketuk(tester, sel('A_ppu_1'));
      await ketuk(tester, find.widgetWithText(TombolIsian, 'Jam mulai (WIB)'));
      await ketuk(tester, find.text('Terapkan'));
      expect(labelSel('A_ppu_1', '13.00 sampai 15.00\u00a0WIB'), findsOneWidget);
      expect(find.text('Bentrok'), findsNothing);
      expect(find.text('Fase 1 (3/14)'), findsOneWidget);
      semantik.dispose();
    });

    testWidgets('fase yang tanggalnya dimajukan: sel yang tertinggal berlabel Di luar fase dan jumlahnya ada di tombol fase (A-207)', (tester) async {
      final semantik = tester.ensureSemantics();
      final s = siapkan(daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : (id == 'B_pu_1' ? duaJam(2) : (id == 'A_ppu_1' ? duaJam(3) : null))));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.text('Di luar fase'), findsNothing);
      s.repo!.isiProgram(pid, program(mulaiFase1: '2027-03-03'));
      await tester.pumpAndSettle();
      expect(find.text('Fase 1: 3 Maret 2027 sampai 14 Maret 2027'), findsOneWidget);
      expect(labelSel('A_pu_1', 'Di luar fase'), findsOneWidget);
      expect(labelSel('B_pu_1', 'Di luar fase'), findsOneWidget);
      expect(labelSel('A_ppu_1', 'Di luar fase'), findsNothing);
      expect(find.semantics.byLabel(RegExp('^Kelas A, Mapel PU, Fase 1.*di luar fase')), findsOne);
      expect(find.text('Fase 1 (3/14, 2 di luar fase)'), findsOneWidget);
      semantik.dispose();
    });

    testWidgets('sel yang ditahan saat Simpan karena di luar fase tidak disebut Bentrok (A-207)', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final s = siapkan(
        fungsi: fungsi,
        pemilih: pemilihPalsu(tanggal: [DateTime.utc(2027, 3, 2)], jam: [const TimeOfDay(hour: 8, minute: 0), const TimeOfDay(hour: 10, minute: 0)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      for (final isian in ['Tanggal', 'Jam mulai (WIB)', 'Jam selesai (WIB)']) {
        await ketuk(tester, find.widgetWithText(TombolIsian, isian));
      }
      await ketuk(tester, find.text('Terapkan'));
      s.repo!.isiProgram(pid, program(mulaiFase1: '2027-03-03'));
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      expect(find.text('Kelas A, Mapel PU, Fase 1: Waktu di luar rentang Fase 1.'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramAturJadwal), isEmpty);
      expect(labelSel('A_pu_1', 'Di luar fase'), findsOneWidget);
      expect(find.text('Bentrok'), findsNothing);
    });

    testWidgets('daftar bentrok panjang: tiga baris dulu, Lihat semua membuka sisanya', (tester) async {
      // Tujuh mapel kelas A di fase 1 pada jam yang sama: 21 pasangan bentrok.
      final s = siapkan(daftar: semuaPertemuan(isi: (id) => id.startsWith('A_') && id.endsWith('_1') ? duaJam(1) : null));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.text('Ada 21 jadwal yang bertabrakan'), findsOneWidget);
      final baris = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('peringatan-kelas|'));
      expect(baris, findsNWidgets(3));
      await ketuk(tester, find.byKey(const Key('lihat-semua-bentrok')));
      expect(baris, findsNWidgets(21));
      expect(find.text('Tampilkan lebih sedikit'), findsOneWidget);
      await ketuk(tester, find.byKey(const Key('lihat-semua-bentrok')));
      expect(baris, findsNWidgets(3));
      expect(find.text('Lihat semua (21)'), findsOneWidget);
    });

    testWidgets('bentrok orang memakai nama pengajar dari slot', (tester) async {
      final slot = [
        Slot(id: 'A_pu', kelas: 'A', mapel: 'pu', tentor: const [Orang(uid: 'u1', nama: 'Bu Sari')], tentorUid: const ['u1']),
        Slot(id: 'B_ppu', kelas: 'B', mapel: 'ppu', tentor: const [Orang(uid: 'u1', nama: 'Bu Sari')], tentorUid: const ['u1']),
      ];
      final s = siapkan(
        slot: slot,
        daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : (id == 'B_ppu_1' ? duaJam(1) : null)),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.textContaining('Bu Sari mengajar di Kelas A, Mapel PU, Fase 1 dan Kelas B, Mapel PPU, Fase 1'), findsOneWidget);
    });

    testWidgets('perubahan lokal yang menimbulkan bentrok langsung diperingatkan', (tester) async {
      final s = siapkan(
        daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : null),
        pemilih: pemilihPalsu(tanggal: [DateTime.utc(2027, 3, 1)], jam: [const TimeOfDay(hour: 9, minute: 0), const TimeOfDay(hour: 11, minute: 0)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('judul-peringatan')), findsNothing);
      await ketuk(tester, sel('A_ppu_1'));
      final isian = find.byType(TombolIsian);
      for (var i = 0; i < 3; i++) {
        await tester.tap(isian.at(i));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Terapkan'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('judul-peringatan')), findsOneWidget);
      expect(find.text('Simpan (1 perubahan)'), findsOneWidget);
    });

    testWidgets('bentrok yang hanya diketahui server tampil setelah menyimpan, dan hilang begitu orang lain membereskannya', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..atur(
          Kontrak.callableKelolaProgram,
          {
            'diterapkan': 1,
            'peringatan': [
              {'jenis': 'orang', 'ids': ['A_lbe_2', 'B_lbi_2'], 'uid': 'u9'},
            ],
          },
          aksi: Kontrak.aksiKelolaProgramAturJadwal,
        );
      List<Pertemuan> daftar({int jamLbi = 9}) => semuaPertemuan(
        isi: (id) => switch (id) {
          'A_pu_1' => duaJam(1),
          'A_lbe_2' => (wib(3, 15, 8), wib(3, 15, 10)),
          'B_lbi_2' => (wib(3, 15, jamLbi), wib(3, 15, jamLbi + 2)),
          _ => null,
        },
      );
      final s = siapkan(fungsi: fungsi, daftar: daftar());
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await tester.enterText(find.byType(TextField), 'Baru');
      await tester.tap(find.text('Terapkan'));
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      expect(find.byKey(const Key('judul-peringatan')), findsOneWidget);
      expect(find.textContaining('Jadwal tersimpan (1 pertemuan). Periksa peringatan'), findsOneWidget);
      await ketuk(tester, find.byKey(const Key('peringatan-orang|A_lbe_2,B_lbi_2|u9')));
      // Menyorot sel di fase 2: tab berpindah ke Fase 2.
      expect(find.text('Fase 2: 15 Maret 2027 sampai 28 Maret 2027'), findsOneWidget);
      expect(find.descendant(of: sel('A_lbe_2'), matching: find.text('Bentrok')), findsOneWidget);
      expect(find.text('Fase 2 (2/14, 1 bentrok)'), findsOneWidget);

      s.repo!.isiPertemuan(pid, daftar(jamLbi: 10));
      await tester.pumpAndSettle();
      expect(find.text('Bentrok'), findsNothing);
      expect(find.byKey(const Key('judul-peringatan')), findsNothing);
      expect(find.text('Fase 2 (2/14)'), findsOneWidget);
    });
  });

  group('alat isian cepat', () {
    testWidgets('berurutan: pratinjau lalu terapkan mengisi 14 sel tanpa mengirim apa pun', (tester) async {
      final fungsi = FakeFungsiBimbel();
      final s = siapkan(fungsi: fungsi);
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      expect(find.text('Isian cepat: Fase 1'), findsOneWidget);
      expect(find.byKey(const Key('ringkasan-pratinjau')), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Terapkan')).onPressed, isNull);
      await ketuk(tester, find.text('Lihat pratinjau'));
      expect(find.text('14 pertemuan akan diisi.'), findsOneWidget);
      expect(find.textContaining('Kelas A, Mapel PU, Fase 1: Sen, 1 Mar 2027, 08.00 sampai 10.00\u00a0WIB'), findsOneWidget);
      expect(find.textContaining('Kelas B, Mapel PU, Fase 1: Sen, 1 Mar 2027, 10.00 sampai 12.00\u00a0WIB'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramAturJadwal), isEmpty);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Terapkan'));
      expect(find.text('Simpan (14 perubahan)'), findsOneWidget);
      expect(find.descendant(of: sel('A_pu_1'), matching: find.text('Belum disimpan')), findsOneWidget);
      expect(find.text('14 dari 42 pertemuan sudah berjadwal.'), findsOneWidget);
      expect(find.text('Fase 1 (14/14)'), findsOneWidget);
      expect(fungsi.panggilanUntuk(Kontrak.callableKelolaProgram, aksi: Kontrak.aksiKelolaProgramAturJadwal), isEmpty);
      fungsi.atur(Kontrak.callableKelolaProgram, {'diterapkan': 14}, aksi: Kontrak.aksiKelolaProgramAturJadwal);
      await ketuk(tester, find.byKey(const Key('simpan-jadwal')));
      expect(itemTerkirim(fungsi), hasLength(14));
      expect(itemTerkirim(fungsi).first, {
        'id': 'A_pu_1',
        'mulaiMs': wib(3, 1, 8).millisecondsSinceEpoch,
        'selesaiMs': wib(3, 1, 10).millisecondsSinceEpoch,
        'dasar': {'mulaiMs': null, 'selesaiMs': null},
      }, reason: 'sel yang tadinya kosong berdasar kosong');
    });

    testWidgets('berurutan: hari libur dilewati dan sel keluar rentang dilaporkan, tidak diisi', (tester) async {
      final s = siapkan(
        pemilih: pemilihPalsu(tanggal: [DateTime.utc(2027, 3, 2), DateTime.utc(2027, 3, 12)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await ketuk(tester, find.text('Tambah hari libur'));
      await ketuk(tester, find.text('Tambah hari libur'));
      // Mulai 1 Mar, libur 2 dan 12 Mar: 7 mapel berurutan butuh 7 hari dan melewati 12 Mar sehingga mapel terakhir jatuh 9 Mar... masih di dalam fase.
      await tester.enterText(find.widgetWithText(TextField, '120'), '240');
      await tester.pumpAndSettle();
      await ketuk(tester, find.text('Lihat pratinjau'));
      expect(find.text('14 pertemuan akan diisi.'), findsOneWidget);
      // PPU (mapel kedua) dilewati hari libur 2 Mar: jatuh 3 Mar.
      expect(find.textContaining('Kelas A, Mapel PPU, Fase 1: Rab, 3 Mar 2027'), findsOneWidget);
    });

    testWidgets('berurutan: tombol hapus tiap hari libur menyebut tanggalnya', (tester) async {
      final s = siapkan(
        pemilih: pemilihPalsu(tanggal: [DateTime.utc(2027, 3, 2), DateTime.utc(2027, 3, 12)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await ketuk(tester, find.text('Tambah hari libur'));
      await ketuk(tester, find.text('Tambah hari libur'));
      expect(find.text('Selasa, 2 Maret 2027'), findsOneWidget);
      await ketuk(tester, find.byTooltip('Hapus hari libur Selasa, 2 Maret 2027'));
      expect(find.text('Selasa, 2 Maret 2027'), findsNothing);
      expect(find.text('Jumat, 12 Maret 2027'), findsOneWidget);
    });

    testWidgets('berurutan: tanggal awal terlalu akhir menghasilkan sel yang dilaporkan di luar rentang', (tester) async {
      final s = siapkan(pemilih: pemilihPalsu(tanggal: [DateTime.utc(2027, 3, 11)]));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await ketuk(tester, find.byType(TombolIsian).first);
      await ketuk(tester, find.text('Lihat pratinjau'));
      // 11 Mar + 7 mapel = 11..17 Mar: hanya 4 mapel (11, 12, 13, 14 Mar) muat: 8 sel; 3 mapel (6 sel) di luar fase.
      expect(find.text('8 pertemuan akan diisi.'), findsOneWidget);
      expect(find.byKey(const Key('judul-tidak-diisi')), findsOneWidget);
      expect(find.text('Tidak diisi (6)'), findsOneWidget);
      expect(find.textContaining('jatuh di luar rentang fase'), findsNWidgets(6));
      await ketuk(tester, find.widgetWithText(FilledButton, 'Terapkan'));
      expect(find.text('Simpan (8 perubahan)'), findsOneWidget);
      expect(find.text('Fase 1 (8/14)'), findsOneWidget);
    });

    testWidgets('durasi tidak sah menampilkan galat dan tidak ada pratinjau', (tester) async {
      final s = siapkan();
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await tester.enterText(find.widgetWithText(TextField, '120'), '10');
      await tester.pumpAndSettle();
      await ketuk(tester, find.text('Lihat pratinjau'));
      expect(find.byKey(const Key('galat-isian')), findsOneWidget);
      expect(find.text('Durasi harus 15 menit sampai 6 jam (15 sampai 360 menit).'), findsOneWidget);
      expect(find.byKey(const Key('ringkasan-pratinjau')), findsNothing);
    });

    testWidgets('berurutan: jam mulai yang membuat kelas terakhir lewat tengah malam ditolak sampai dimajukan (A-207)', (tester) async {
      final s = siapkan(
        pemilih: pemilihPalsu(jam: [const TimeOfDay(hour: 22, minute: 30), const TimeOfDay(hour: 19, minute: 0)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await ketuk(tester, find.byType(TombolIsian).at(1));
      await ketuk(tester, find.text('Lihat pratinjau'));
      expect(
        tester.widget<Text>(find.byKey(const Key('galat-isian'))).data,
        '2 kelas x 120 menit mulai 22.30 selesai lewat tengah malam. Majukan jam mulai atau kurangi durasinya.',
      );
      expect(find.byKey(const Key('ringkasan-pratinjau')), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Terapkan')).onPressed, isNull);

      await ketuk(tester, find.byType(TombolIsian).at(1));
      expect(find.byKey(const Key('galat-isian')), findsNothing);
      await ketuk(tester, find.text('Lihat pratinjau'));
      expect(find.text('14 pertemuan akan diisi.'), findsOneWidget);
      expect(find.textContaining('Kelas B, Mapel PU, Fase 1: Sen, 1 Mar 2027, 21.00 sampai 23.00\u00a0WIB'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Terapkan')).onPressed, isNotNull);
    });

    testWidgets('salin dari fase lain bergeser 14 hari dan menampilkan pratinjau', (tester) async {
      final s = siapkan(daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : (id == 'B_pu_1' ? duaJam(2, jam: 13) : null)));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('fase-2')));
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await ketuk(tester, find.text('Salin dari fase lain'));
      expect(find.textContaining('Menyalin jadwal pertemuan yang sudah terisi dari fase lain ke Fase 2'), findsOneWidget);
      await ketuk(tester, find.text('Lihat pratinjau'));
      expect(find.text('2 pertemuan akan diisi.'), findsOneWidget);
      expect(find.textContaining('Kelas A, Mapel PU, Fase 2: Sen, 15 Mar 2027, 08.00 sampai 10.00\u00a0WIB'), findsOneWidget);
      expect(find.textContaining('Kelas B, Mapel PU, Fase 2: Sel, 16 Mar 2027, 13.00 sampai 15.00\u00a0WIB'), findsOneWidget);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Terapkan'));
      expect(find.text('Simpan (2 perubahan)'), findsOneWidget);
      expect(find.descendant(of: sel('A_pu_2'), matching: find.text('Sen, 15 Mar 2027')), findsOneWidget);
    });

    testWidgets('salin dengan geseran besar melaporkan sel di luar rentang fase tujuan', (tester) async {
      final s = siapkan(daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : null));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('fase-2')));
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await ketuk(tester, find.text('Salin dari fase lain'));
      await tester.enterText(find.widgetWithText(TextField, '14'), '60');
      await tester.pumpAndSettle();
      await ketuk(tester, find.text('Lihat pratinjau'));
      expect(find.text('Tidak ada pertemuan yang bisa diisi.'), findsOneWidget);
      expect(find.text('Tidak diisi (1)'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Terapkan')).onPressed, isNull);
    });

    testWidgets('samakan kelas B dengan kelas A', (tester) async {
      final s = siapkan(daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : (id == 'A_ppu_1' ? duaJam(2) : null)));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await ketuk(tester, find.text('Samakan kelas'));
      await ketuk(tester, find.text('Lihat pratinjau'));
      expect(find.text('2 pertemuan akan diisi.'), findsOneWidget);
      expect(find.textContaining('Kelas B, Mapel PU, Fase 1: Sen, 1 Mar 2027, 10.00 sampai 12.00\u00a0WIB'), findsOneWidget);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Terapkan'));
      expect(find.text('Simpan (2 perubahan)'), findsOneWidget);
      expect(find.descendant(of: sel('B_ppu_1'), matching: find.text('Sel, 2 Mar 2027')), findsOneWidget);
    });

    testWidgets('samakan dengan selisih menit menggantikan jadwal kelas B yang ada dan memberi tahu jumlahnya', (tester) async {
      final s = siapkan(daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : (id == 'B_pu_1' ? duaJam(1, jam: 14) : null)));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await ketuk(tester, find.text('Samakan kelas'));
      await tester.enterText(find.widgetWithText(TextField, '120'), '180');
      await tester.pumpAndSettle();
      await ketuk(tester, find.text('Lihat pratinjau'));
      expect(find.text('1 pertemuan akan diisi (1 menggantikan jadwal yang ada).'), findsOneWidget);
      expect(find.textContaining('Kelas B, Mapel PU, Fase 1: Sen, 1 Mar 2027, 11.00 sampai 13.00\u00a0WIB'), findsOneWidget);
    });

    testWidgets('samakan kelas: selisih bawaannya lama satu pertemuan, jadi fasilitator kedua kelas tidak bentrok (A-207)', (tester) async {
      final s = siapkan(slot: slotSefasilitator, daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? (wib(3, 1, 8), wib(3, 1, 9, 30)) : null));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await ketuk(tester, find.text('Samakan kelas'));
      expect(
        find.text('Bawaan: lama satu pertemuan, supaya fasilitator yang memegang kedua kelas tidak bentrok. 0 = jam sama.'),
        findsOneWidget,
      );
      await ketuk(tester, find.text('Lihat pratinjau'));
      expect(find.textContaining('Kelas B, Mapel PU, Fase 1: Sen, 1 Mar 2027, 09.30 sampai 11.00\u00a0WIB'), findsOneWidget);
      expect(find.textContaining('bertabrakan bila diterapkan'), findsNothing);
    });

    testWidgets('samakan kelas: selisih dihitung ulang saat kelas sumber diganti, kecuali angkanya sudah diketik (A-207)', (tester) async {
      final s = siapkan(
        daftar: semuaPertemuan(
          isi: (id) => switch (id) {
            // Pertemuan pertama kelas A menurut waktunya, bukan urutan mapelnya.
            'A_pu_1' => duaJam(3),
            'A_ppu_1' => (wib(3, 1, 8), wib(3, 1, 9, 30)),
            'B_pu_1' => (wib(3, 1, 13), wib(3, 1, 14)),
            _ => null,
          },
        ),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await ketuk(tester, find.text('Samakan kelas'));
      Future<void> pilihSumber(String kelas) async {
        await ketuk(tester, find.byType(DropdownButtonFormField<String>));
        await tester.tap(find.text('Kelas $kelas').last);
        await tester.pumpAndSettle();
      }

      String selisih() => tester.widget<TextField>(find.byType(TextField)).controller!.text;
      expect(selisih(), '90');
      await pilihSumber('B');
      expect(selisih(), '60');
      await tester.enterText(find.byType(TextField), '0');
      await tester.pumpAndSettle();
      await pilihSumber('A');
      expect(selisih(), '0');
    });

    testWidgets('samakan kelas: kelas sumber yang belum berjadwal berselisih 0 (A-207)', (tester) async {
      final s = siapkan();
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await ketuk(tester, find.text('Samakan kelas'));
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '0');
    });

    testWidgets('samakan kelas: jam yang sama untuk fasilitator yang sama disebut di pratinjau, Terapkan tetap bisa (A-207)', (tester) async {
      final s = siapkan(slot: slotSefasilitator, daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' || id == 'A_ppu_1' ? duaJam(id == 'A_pu_1' ? 1 : 2) : null));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await ketuk(tester, find.text('Samakan kelas'));
      await tester.enterText(find.byType(TextField), '0');
      await tester.pumpAndSettle();
      await ketuk(tester, find.text('Lihat pratinjau'));
      expect(find.text('Ada 1 jadwal yang bertabrakan bila diterapkan.'), findsOneWidget);
      expect(
        find.text('Bu Rina bertugas di Kelas A, Mapel PU, Fase 1 dan Kelas B, Mapel PU, Fase 1 pada waktu yang sama.'),
        findsOneWidget,
      );
      await ketuk(tester, find.widgetWithText(FilledButton, 'Terapkan'));
      expect(find.text('Simpan (2 perubahan)'), findsOneWidget);
    });

    testWidgets('pratinjau menyebut semua bentrok usulannya dengan paling banyak tiga baris, bukan bentrok lain (A-207)', (tester) async {
      // Empat mapel kelas A di fase 1 pada jam yang sama: 6 pasangan. Salinannya di fase 2 juga 6, dan hanya itu yang disebut.
      final s = siapkan(daftar: semuaPertemuan(isi: (id) => const ['A_pu_1', 'A_ppu_1', 'A_pbm_1', 'A_pk_1'].contains(id) ? duaJam(1) : null));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('fase-2')));
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await ketuk(tester, find.text('Salin dari fase lain'));
      await ketuk(tester, find.text('Lihat pratinjau'));
      expect(find.text('Ada 6 jadwal yang bertabrakan bila diterapkan.'), findsOneWidget);
      Finder baris(String teks) => find.descendant(of: find.byType(Dialog), matching: find.textContaining(teks));
      expect(baris('Kelas yang sama punya dua pertemuan bersamaan'), findsNWidgets(3));
      expect(baris('Kelas A, Mapel PU, Fase 1'), findsNothing);
    });

    testWidgets('pratinjau urut menurut waktu lalu nama kelas dan mapel, bukan menurut urutan dokumennya (A-199)', (tester) async {
      // Dokumen datang menurut kode, seperti dari Firestore. Geseran 23 hari: hari ke-6 dan ke-7 jatuh sesudah 28 Maret.
      const hari = {'A_pu_1': 1, 'B_pu_1': 1, 'A_ppu_1': 2, 'A_pbm_1': 3, 'A_pk_1': 4, 'A_lbi_1': 5, 'A_pm_1': 6, 'A_lbe_1': 7};
      final daftar = [
        for (final p in semuaPertemuan(isi: (id) => hari.containsKey(id) ? duaJam(hari[id]!) : null))
          if (p.id != 'A_ppu_2' && p.id != 'A_pbm_2') p,
      ]..sort((a, b) => a.id.compareTo(b.id));
      final s = siapkan(daftar: daftar);
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('fase-2')));
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await ketuk(tester, find.text('Salin dari fase lain'));
      await tester.enterText(find.widgetWithText(TextField, '14'), '23');
      await tester.pumpAndSettle();
      await ketuk(tester, find.text('Lihat pratinjau'));
      final baris = [
        for (final t in tester.widgetList<Text>(find.descendant(of: find.byType(Dialog), matching: find.textContaining('Kelas'))))
          if (t.data!.contains(', Fase 2: ')) t.data!,
      ];
      expect([for (final b in baris) b.split(', Fase 2: ').first], [
        'Kelas A, Mapel PU',
        'Kelas B, Mapel PU',
        'Kelas A, Mapel PK',
        'Kelas A, Mapel LBI',
        // Di luar rentang fase, lalu yang pertemuannya belum dibuat.
        'Kelas A, Mapel PM',
        'Kelas A, Mapel LBE',
        'Kelas A, Mapel PPU',
        'Kelas A, Mapel PBM',
      ]);
      expect(find.text('Tidak diisi (4)'), findsOneWidget);
    });

    testWidgets('batal pada isian cepat tidak mengubah apa pun', (tester) async {
      final s = siapkan();
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('isian-cepat')));
      await ketuk(tester, find.text('Lihat pratinjau'));
      await ketuk(tester, find.text('Batal'));
      expect(find.text('Simpan'), findsOneWidget);
      expect(find.text('Belum disimpan'), findsNothing);
    });
  });

  group('hanya baca', () {
    testWidgets('program selesai: tanpa tombol simpan dan isian cepat, sel tidak bisa dibuka', (tester) async {
      final s = siapkan(p: program(status: StatusProgram.selesai), daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : null));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('simpan-jadwal')), findsNothing);
      expect(find.byKey(const Key('isian-cepat')), findsNothing);
      expect(find.textContaining('jadwal hanya bisa dibaca'), findsOneWidget);
      expect(find.descendant(of: sel('A_pu_1'), matching: find.text('Sen, 1 Mar 2027')), findsOneWidget);
      await tester.tap(sel('A_pu_1'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('program sedang dihapus juga hanya baca', (tester) async {
      final s = siapkan(p: program(status: StatusProgram.dihapus));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('simpan-jadwal')), findsNothing);
    });
  });

  group('geser dengan alasan (A-122)', () {
    Map<String, Object?> jawaban(DateTime mulai, DateTime selesai, {bool sudahAdaAbsen = false, List<Map<String, Object?>> peringatan = const []}) => {
      'mulaiMs': mulai.millisecondsSinceEpoch,
      'selesaiMs': selesai.millisecondsSinceEpoch,
      'peringatan': peringatan,
      'sudahAdaAbsen': sudahAdaAbsen,
    };

    testWidgets('sel berjadwal tanpa perubahan: editor menawarkan geser, dialog mengirim geserJadwal', (tester) async {
      final f = FakeFungsiBimbel()
        ..atur(Kontrak.callableKelolaPresensi, jawaban(wib(3, 5, 9), wib(3, 5, 11)), aksi: Kontrak.aksiKelolaPresensiGeserJadwal);
      final s = siapkan(
        daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(3) : null),
        fungsi: f,
        pemilih: pemilihPalsu(tanggal: [DateTime.utc(2027, 3, 5)], jam: [const TimeOfDay(hour: 9, minute: 0), const TimeOfDay(hour: 11, minute: 0)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      expect(find.byKey(const Key('geser-dengan-alasan')), findsOneWidget);
      await ketuk(tester, find.byKey(const Key('geser-dengan-alasan')));

      expect(find.text('Geser jadwal'), findsWidgets);
      expect(find.text('Jadwal sekarang: Rabu, 3 Maret 2027, 08.00 sampai 10.00\u00a0WIB'), findsOneWidget);
      await ketuk(tester, find.text('Tanggal baru'));
      await ketuk(tester, find.text('Jam mulai (WIB)'));
      await ketuk(tester, find.text('Jam selesai (WIB)'));
      await tester.enterText(find.byKey(const Key('geser-alasan')), 'Narasumber berhalangan.');
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('geser-simpan')));

      final p = f.panggilanUntuk(Kontrak.callableKelolaPresensi, aksi: Kontrak.aksiKelolaPresensiGeserJadwal).single;
      expect(p.data, {
        'aksi': 'geserJadwal',
        'programId': pid,
        'pertemuanId': 'A_pu_1',
        'mulaiMs': wib(3, 5, 9).millisecondsSinceEpoch,
        'selesaiMs': wib(3, 5, 11).millisecondsSinceEpoch,
        'alasan': 'Narasumber berhalangan.',
      });
      expect(f.panggilanUntuk(Kontrak.callableKelolaProgram), isEmpty, reason: 'geser tidak lewat aturJadwal');
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Jadwal digeser.'), findsOneWidget);
      expect(find.byKey(const Key('simpan-jadwal')), findsOneWidget);
      expect(find.text('Belum disimpan'), findsNothing, reason: 'tidak ada perubahan lokal');
    });

    testWidgets('admin boleh memilih waktu lampau; absen yang sudah ada menjadi peringatan', (tester) async {
      final f = FakeFungsiBimbel()
        ..atur(Kontrak.callableKelolaPresensi, jawaban(wib(3, 2, 8), wib(3, 2, 10), sudahAdaAbsen: true), aksi: Kontrak.aksiKelolaPresensiGeserJadwal);
      final s = siapkan(
        daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(3) : null),
        fungsi: f,
        pemilih: pemilihPalsu(tanggal: [DateTime.utc(2027, 3, 2)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await ketuk(tester, find.byKey(const Key('geser-dengan-alasan')));
      await ketuk(tester, find.text('Tanggal baru'));
      await tester.enterText(find.byKey(const Key('geser-alasan')), 'Mencatat jam kelas yang sebenarnya.');
      await tester.pumpAndSettle();
      expect(find.text('Jadwal baru harus setelah sekarang.'), findsNothing, reason: 'admin tidak terikat jam');
      await ketuk(tester, find.byKey(const Key('geser-simpan')));
      expect(find.text('Jadwal digeser'), findsOneWidget);
      expect(find.byKey(const Key('geser-sudah-ada-absen')), findsOneWidget);
      await ketuk(tester, find.byKey(const Key('geser-tutup')));
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('bentrok hasil geser tetap sampai ke layar ini lewat Geser lagi lalu Tutup (A-207)', (tester) async {
      final f = FakeFungsiBimbel()
        ..atur(Kontrak.callableKelolaPresensi, {
          ...jawaban(wib(3, 5, 9), wib(3, 5, 11)),
          'peringatan': [
            {'jenis': 'orang', 'ids': ['A_pu_1', 'B_ppu_1'], 'uid': 'u9'},
          ],
        }, aksi: Kontrak.aksiKelolaPresensiGeserJadwal);
      List<Pertemuan> daftar((DateTime, DateTime) jadwal) => semuaPertemuan(isi: (id) => id == 'A_pu_1' ? jadwal : (id == 'B_ppu_1' ? duaJam(5, jam: 10) : null));
      final s = siapkan(
        daftar: daftar(duaJam(1)),
        fungsi: f,
        pemilih: pemilihPalsu(tanggal: [DateTime.utc(2027, 3, 5)], jam: [const TimeOfDay(hour: 9, minute: 0)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await ketuk(tester, find.byKey(const Key('geser-dengan-alasan')));
      await ketuk(tester, find.text('Tanggal baru'));
      await ketuk(tester, find.text('Jam mulai (WIB)'));
      await tester.enterText(find.byKey(const Key('geser-alasan')), 'Narasumber berhalangan.');
      await tester.pumpAndSettle();
      await ketuk(tester, find.byKey(const Key('geser-simpan')));
      await ketuk(tester, find.text('Geser lagi'));
      await ketuk(tester, find.text('Tutup'));
      s.repo!.isiPertemuan(pid, daftar((wib(3, 5, 9), wib(3, 5, 11))));
      await tester.pumpAndSettle();
      expect(find.text('Jadwal digeser. Periksa peringatan jadwal bertabrakan.'), findsOneWidget);
      expect(find.text('Ada 1 jadwal yang bertabrakan'), findsOneWidget);
    });

    testWidgets('tidak ditawarkan untuk sel kosong atau sel yang sudah diubah di layar', (tester) async {
      final s = siapkan(
        daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(3) : null),
        pemilih: pemilihPalsu(jam: [const TimeOfDay(hour: 9, minute: 0)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('B_pu_1'));
      expect(find.byKey(const Key('geser-dengan-alasan')), findsNothing);
      await ketuk(tester, find.text('Batal'));
      // Ubah jam mulai A_pu_1 secara lokal, lalu buka lagi: geser tidak ditawarkan sampai perubahan disimpan atau dibuang.
      await ketuk(tester, sel('A_pu_1'));
      await ketuk(tester, find.text('Jam mulai (WIB)'));
      await ketuk(tester, find.text('Terapkan'));
      expect(find.descendant(of: sel('A_pu_1'), matching: find.text('Belum disimpan')), findsOneWidget);
      await ketuk(tester, sel('A_pu_1'));
      expect(find.byKey(const Key('geser-dengan-alasan')), findsNothing);
    });
  });

  group('tanda dan riwayat geser (A-207)', () {
    // Fasilitator menggeser dari Jumat 5 ke Kamis 11 Maret, lalu admin ke Jumat 12 Maret.
    final riwayat = [
      GeserJadwal(
        mulaiLama: wib(3, 5, 8),
        selesaiLama: wib(3, 5, 10),
        mulaiBaru: wib(3, 11, 19),
        selesaiBaru: wib(3, 11, 21),
        alasan: 'Tentor sakit.',
        olehPeran: Kontrak.olehPeranFasilitator,
        pada: wib(3, 1, 9),
      ),
      GeserJadwal(
        mulaiLama: wib(3, 11, 19),
        selesaiLama: wib(3, 11, 21),
        mulaiBaru: wib(3, 12, 19),
        selesaiBaru: wib(3, 12, 21),
        alasan: 'Ruang dipakai acara lain.',
        olehPeran: Kontrak.olehPeranAdmin,
        pada: wib(3, 2, 9, 30),
      ),
    ];
    List<Pertemuan> digeser((DateTime, DateTime) jadwal) => [
      pertemuan('A', 'pu', 1, mulai: jadwal.$1, selesai: jadwal.$2, riwayat: riwayat),
      pertemuan('B', 'pu', 1, mulai: wib(3, 2, 8), selesai: wib(3, 2, 10)),
    ];
    Finder diSel(String teks) => find.descendant(of: sel('A_pu_1'), matching: find.text(teks));

    testWidgets('sel yang digeser bertanda, dan editornya memuat riwayat, terbaru dulu', (tester) async {
      final s = siapkan(daftar: digeser(duaJam(12, jam: 19)));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.text('Digeser'), findsOneWidget);
      expect(diSel('Digeser'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Kelas A, Mapel PU, Fase 1.*jadwalnya pernah digeser')), findsOneWidget);

      await ketuk(tester, sel('A_pu_1'));
      expect(find.textContaining('Tentor sakit.'), findsNothing, reason: 'tertutup sampai dibuka');
      await ketuk(tester, find.text('Riwayat geser (2)'));
      final teks = [
        for (final t in tester.widgetList<Text>(find.descendant(of: find.byKey(const Key('riwayat-geser')), matching: find.byType(Text)))) t.data!.replaceAll('\u00a0', ' '),
      ];
      expect(teks, [
        'Riwayat geser (2)',
        '2 Mar 2027, 09.30 WIB · Admin',
        '11 Mar 2027, 19.00 sampai 21.00 WIB menjadi 12 Mar 2027, 19.00 sampai 21.00 WIB',
        'Alasan: Ruang dipakai acara lain.',
        '1 Mar 2027, 09.00 WIB · Fasilitator',
        '5 Mar 2027, 08.00 sampai 10.00 WIB menjadi 11 Mar 2027, 19.00 sampai 21.00 WIB',
        'Alasan: Tentor sakit.',
      ]);
      await ketuk(tester, find.text('Batal'));
      // Pertemuan yang belum pernah digeser: tanpa riwayat.
      await ketuk(tester, sel('B_pu_1'));
      expect(find.textContaining('Riwayat geser'), findsNothing);
    });

    testWidgets('jadwal yang diubah lagi tanpa geser: tanda hilang, riwayat tetap ada', (tester) async {
      final s = siapkan(daftar: digeser(duaJam(10)));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      expect(find.text('Digeser'), findsNothing);
      await ketuk(tester, sel('A_pu_1'));
      expect(find.text('Riwayat geser (2)'), findsOneWidget);
    });

    testWidgets('tanda hilang selama jam sel itu diubah di layar, dan tetap ada bila hanya judulnya', (tester) async {
      final s = siapkan(
        daftar: digeser(duaJam(12, jam: 19)),
        pemilih: pemilihPalsu(tanggal: [DateTime.utc(2027, 3, 10)]),
      );
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('A_pu_1'));
      await tester.enterText(find.byType(TextField), 'Latihan soal');
      await ketuk(tester, find.text('Terapkan'));
      expect(diSel('Belum disimpan'), findsOneWidget);
      expect(diSel('Digeser'), findsOneWidget);
      await ketuk(tester, sel('A_pu_1'));
      await ketuk(tester, find.text('Tanggal'));
      await ketuk(tester, find.text('Terapkan'));
      expect(diSel('Rab, 10 Mar 2027'), findsOneWidget);
      expect(diSel('Digeser'), findsNothing);
    });

    testWidgets('editor menerangkan kapan memakai geser dan kapan Simpan memberi kabar', (tester) async {
      final s = siapkan(daftar: digeser(duaJam(12, jam: 19)));
      await tampil(tester, s);
      await tester.pumpAndSettle();
      await ketuk(tester, sel('B_pu_1'));
      expect(
        find.text(
          'Kalau peserta sudah melihat jadwal ini, pakai "Geser dengan alasan": jadwal baru langsung tersimpan, dan peserta serta '
          'pengajar mendapat kabar beserta alasannya. "Terapkan" lalu "Simpan" tidak memberi tahu siapa pun, kecuali pertemuan ini '
          'sudah pernah digeser.',
        ),
        findsOneWidget,
      );
    });
  });

  group('empat ukuran dan dua skala teks', () {
    const ukuran = [(360.0, 640.0), (390.0, 844.0), (768.0, 1024.0), (1280.0, 800.0)];
    for (final (lebar, tinggi) in ukuran) {
      for (final skala in [1.0, 2.0]) {
        testWidgets('grid terisi dengan peringatan, ${lebar.toInt()}x${tinggi.toInt()}, skala $skala', (tester) async {
          final slot = [Slot(id: 'A_pu', kelas: 'A', mapel: 'pu', tentor: const [Orang(uid: 'u1', nama: 'Bu Sari')], tentorUid: const ['u1'])];
          final s = siapkan(
            slot: slot,
            daftar: semuaPertemuan(
              isi: (id) => id == 'A_pu_1' ? duaJam(1) : (id == 'A_ppu_1' ? duaJam(1, jam: 9) : (id == 'B_pu_1' ? duaJam(3) : null)),
              judul: {'A_pu_1': 'Pertemuan pembuka dengan judul yang cukup panjang untuk menguji pembungkusan teks'},
            ),
          );
          await tampil(tester, s, lebar: lebar, tinggi: tinggi, skala: skala);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byKey(const Key('ringkasan-jadwal')), findsOneWidget);
          // Label tombol fase terbaca utuh, tidak dipotong.
          final labelFase = tester.renderObject<RenderParagraph>(find.text('Fase 1 (3/14, 1 bentrok)'));
          expect(labelFase.didExceedMaxLines, isFalse);
          expect(labelFase.softWrap || labelFase.getMaxIntrinsicWidth(double.infinity) <= labelFase.size.width, isTrue);
// Telusuri seluruh grid bertahap: ringkasan, peringatan tabrakan, baris mapel pertama sampai terakhir.
final h = await telusuriSemua(tester);
expect(h.teks, containsAll([
  '3 dari 42 pertemuan sudah berjadwal.',
  'Fase 1 (3/14, 1 bentrok)',
  'Isian cepat',
  'Ada 1 jadwal yang bertabrakan',
  'Pertemuan pembuka dengan judul yang cukup panjang untuk menguji pembungkusan teks',
  'Mapel PU',
  'Mapel PK',
  'Mapel PM',
  'Belum dijadwalkan',
]));
        });

        testWidgets('dialog editor sel dan isian cepat, ${lebar.toInt()}x${tinggi.toInt()}, skala $skala', (tester) async {
          final s = siapkan(slot: slotSefasilitator, daftar: semuaPertemuan(isi: (id) => id == 'A_pu_1' ? duaJam(1) : null));
          await tampil(tester, s, lebar: lebar, tinggi: tinggi, skala: skala);
          await tester.pumpAndSettle();
          await ketuk(tester, sel('A_pu_1'));
          expect(find.byType(Dialog), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Batal'));
          await tester.pumpAndSettle();
          await ketuk(tester, find.byKey(const Key('isian-cepat')));
          await ketuk(tester, find.text('Lihat pratinjau'));
          expect(find.byKey(const Key('ringkasan-pratinjau')), findsOneWidget);
          expect(tester.takeException(), isNull);
          await ketuk(tester, find.text('Samakan kelas'));
          await tester.ensureVisible(find.byType(TextField));
          await tester.enterText(find.byType(TextField), '0');
          await tester.pumpAndSettle();
          await ketuk(tester, find.text('Lihat pratinjau'));
          expect(find.text('Ada 1 jadwal yang bertabrakan bila diterapkan.'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('keadaan kosong dan galat, ${lebar.toInt()}x${tinggi.toInt()}, skala $skala', (tester) async {
          final s = siapkan(p: program(pertemuanDibuat: false), daftar: const []);
          await tampil(tester, s, lebar: lebar, tinggi: tinggi, skala: skala);
          await tester.pumpAndSettle();
          expect(find.text('Pertemuan belum dibuat'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
