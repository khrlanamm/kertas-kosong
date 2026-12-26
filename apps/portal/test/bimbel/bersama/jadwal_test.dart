import 'dart:ui' show SemanticsAction, Tristate;

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException, Timestamp;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_jadwal.dart';
import 'package:portal/widget/bimbel/bersama/baris_jadwal.dart' show KartuMapelFase, labelLintasKelas;

import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_bersama.dart';
import '../bantu/bantu_telusur.dart';

Meet _meet(String id) => Meet(id: id, tautan: tautanMeet);

/// Lepas saringan bawaan (kelas sendiri dan fase berjalan): pilih chip "Semua fase" dan "Semua kelas".
Future<void> _lihatSemua(WidgetTester tester) async {
  final chip = find.byKey(const ValueKey('fase-semua'));
  if (chip.evaluate().isNotEmpty) {
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
  }
  for (final k in ['Kelas A', 'Kelas B']) {
    final pemilih = find.widgetWithText(DropdownButtonFormField<String>, k);
    if (pemilih.evaluate().isEmpty) continue;
    await tester.ensureVisible(pemilih);
    await tester.pumpAndSettle();
    await tester.tap(pemilih);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semua kelas').last);
    await tester.pumpAndSettle();
    break;
  }
}

Future<Lingkungan> _pasang(
  WidgetTester tester, {
  Keanggotaan? anggota,
  bool admin = false,
  List<Pertemuan>? pertemuan,
  List<Meet>? meet,
  List<Slot>? slot,
  DateTime? sekarang,
  bool programKosong = false,
  ProgramBimbel? program,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
  void Function(RepoPengintai repo)? siapkan,
}) => pasangHalaman(
  tester,
  const HalamanJadwalProgram(),
  anggota: anggota ?? (admin ? null : anggotaUji(PeranProgram.peserta)),
  admin: admin,
  pertemuan: pertemuan ?? pertemuanLengkap(),
  meet: meet,
  slot: slot,
  sekarang: sekarang,
  programKosong: programKosong,
  program: program,
  lebar: lebar,
  tinggi: tinggi,
  skala: skala,
  tunggu: tunggu,
  siapkan: siapkan,
);

void main() {
  setUpAll(siapkanLokal);

  group('isi jadwal', () {
    testWidgets('bagian per fase dengan rentang tanggal dan kartu per mapel', (tester) async {
      await _pasang(tester);
      await _lihatSemua(tester);
      // Judul bagian dan chip fase.
      expect(find.text('Fase 1'), findsNWidgets(2));
      expect(find.text('Fase 2'), findsNWidgets(2));
      expect(find.textContaining('1 Maret 2027 sampai 14 Maret 2027'), findsOneWidget);
      expect(find.textContaining('15 Maret 2027 sampai 28 Maret 2027'), findsOneWidget);
      expect(find.textContaining('Sedang berjalan'), findsOneWidget);
      // Satu kartu mapel per fase per mapel.
      expect(find.text('Penalaran Umum'), findsNWidgets(2));
      expect(find.text('Pengetahuan Kuantitatif'), findsNWidgets(2));
      // Kedua kelas tampil.
      expect(find.text('Kelas A'), findsWidgets);
      expect(find.text('Kelas B'), findsWidgets);
    });

    testWidgets('semua status tampil dengan teks', (tester) async {
      await _pasang(tester);
      await _lihatSemua(tester);
      for (final s in ['Belum dijadwalkan', 'Terjadwal', 'Sedang berlangsung', 'Absen terbuka', 'Selesai']) {
        expect(find.text(s), findsWidgets, reason: s);
      }
      expect(find.text('Jadwal belum ditentukan'), findsOneWidget);
    });

    testWidgets('program sudah berakhir: absen yang masih terbuka tidak disebut terbuka (A-217)', (tester) async {
      await _pasang(tester, program: programUji(status: StatusProgram.selesai));
      await _lihatSemua(tester);
      expect(find.text('Absen terbuka'), findsNothing);
      expect(find.text('Sesi PK B fase 2'), findsOneWidget);
    });

    testWidgets('tanda Jadwal digeser dengan jadwal semula dan alasan, hanya selama geser terakhir berlaku (A-122)', (tester) async {
      final daftar = pertemuanLengkap();
      Pertemuan digeser(Pertemuan p, {DateTime? mulaiBaru}) => Pertemuan(
        id: p.id,
        kelas: p.kelas,
        mapel: p.mapel,
        fase: p.fase,
        mulai: p.mulai,
        selesai: p.selesai,
        riwayatJadwal: [
          GeserJadwal(
            mulaiLama: DateTime.utc(2027, 3, 1, 3),
            selesaiLama: DateTime.utc(2027, 3, 1, 4, 30),
            mulaiBaru: mulaiBaru ?? p.mulai,
            selesaiBaru: p.selesai,
            alasan: 'Bentrok dengan ujian sekolah.',
            olehPeran: 'fasilitator',
            pada: DateTime.utc(2027, 2, 25),
          ),
        ],
      );
      // A_pu_1 masih pada jadwal hasil geser; B_pu_1 sudah diubah lagi sesudahnya.
      daftar[0] = digeser(daftar[0]);
      daftar[1] = digeser(daftar[1], mulaiBaru: DateTime.utc(2027, 3, 1, 3));
      await _pasang(tester, pertemuan: daftar, lebar: 1280, tinggi: 2400);
      await _lihatSemua(tester);
      expect(find.text('Jadwal digeser'), findsOneWidget);
      expect(find.text('Semula Senin, 1 Maret 2027, 10.00 sampai 11.30\u00a0WIB.'), findsOneWidget);
      expect(find.text('Alasan: Bentrok dengan ujian sekolah.'), findsOneWidget);
      expect(find.byKey(const ValueKey('jadwal-digeser-A_pu_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('jadwal-digeser-B_pu_1')), findsNothing);
    });

    testWidgets('jam ditampilkan dalam WIB', (tester) async {
      await _pasang(tester);
      // A_pu_2 mulai 05.30 UTC = 12.30 sampai 14.00\u00a0WIB.
      expect(find.text('Senin, 15 Maret 2027, 12.30 sampai 14.00\u00a0WIB'), findsOneWidget, reason: 'dengan nama hari (b1-22)');
    });

    group('kelompok mapel urut tanggal (b1-22)', () {
      final program = programUji(
        mapel: const [
          Mapel(id: 'pu', nama: 'Penalaran Umum', singkatan: 'PU'),
          Mapel(id: 'ppu', nama: 'Pengetahuan dan Pemahaman Umum', singkatan: 'PPU'),
          Mapel(id: 'pbm', nama: 'Pemahaman Bacaan dan Menulis', singkatan: 'PBM'),
          Mapel(id: 'pk', nama: 'Pengetahuan Kuantitatif', singkatan: 'PK'),
        ],
      );
      Pertemuan p(String mapel, int? hari, {String kelas = 'A'}) => pertemuanUji(
        kelas,
        mapel,
        2,
        mulai: hari == null ? null : DateTime.utc(2027, 3, hari, 12),
        selesai: hari == null ? null : DateTime.utc(2027, 3, hari, 14),
      );
      List<String> urutan(WidgetTester tester) => [for (final k in tester.widgetList<KartuMapelFase>(find.byType(KartuMapelFase))) k.judul];

      testWidgets('menurut pertemuan paling awal; yang belum dijadwalkan di akhir', (tester) async {
        await _pasang(tester, program: program, pertemuan: [p('pu', 26), p('ppu', null), p('pbm', 18), p('pk', 17)]);
        expect(urutan(tester), ['Pengetahuan Kuantitatif', 'Pemahaman Bacaan dan Menulis', 'Penalaran Umum', 'Pengetahuan dan Pemahaman Umum']);
      });

      testWidgets('waktu yang sama: menurut urutan mapel di program', (tester) async {
        await _pasang(tester, program: program, pertemuan: [p('pk', 18), p('pbm', 18), p('pu', 18)]);
        expect(urutan(tester), ['Penalaran Umum', 'Pemahaman Bacaan dan Menulis', 'Pengetahuan Kuantitatif']);
      });

      testWidgets('hanya pertemuan yang lolos filter yang menentukan', (tester) async {
        final daftar = [p('pu', 20), p('pu', 16, kelas: 'B'), p('pbm', 18), p('pbm', 25, kelas: 'B')];
        await _pasang(tester, program: program, pertemuan: daftar);
        expect(urutan(tester), ['Pemahaman Bacaan dan Menulis', 'Penalaran Umum'], reason: 'kelas A saja');
        await _lihatSemua(tester);
        expect(urutan(tester), ['Penalaran Umum', 'Pemahaman Bacaan dan Menulis'], reason: 'PU kelas B paling awal');
      });
    });

    group('bentuk ringkas selama filter kelas aktif (b1-22)', () {
      testWidgets('tanpa kelas yang berulang; panahnya tombol bernama dan mengetuk barisnya juga membuka pertemuan', (tester) async {
        final semantik = tester.ensureSemantics();
        final l = await _pasang(tester, meet: [_meet('A_pu_2')], sekarang: DateTime.utc(2027, 3, 15, 5, 20));
        expect(find.text('Kelasmu'), findsNothing);
        expect(find.text('Lihat detail'), findsNothing);
        expect(find.text('Kelas A'), findsOneWidget, reason: 'hanya nilai filternya');
        expect(find.text('Buka Google Meet'), findsOneWidget);
        expect(find.text('Terjadwal'), findsWidgets);

        final panah = find.byTooltip('Lihat detail Sesi PU A fase 2');
        expect(tester.getSemantics(panah), isSemantics(tooltip: 'Lihat detail Sesi PU A fase 2', isButton: true, hasTapAction: true));
        expect(tester.getSize(panah).height, greaterThanOrEqualTo(48));
        expect(tester.getSemantics(find.text('Sesi PU A fase 2')), isNot(isSemantics(isButton: true)), reason: 'barisnya memuat tombol Meet');
        await tester.ensureVisible(panah);
        await tester.pump();
        await tester.tap(panah);
        await tester.pumpAndSettle();
        expect(l.lokasi, '/pertemuan/$idProgramContoh/A_pu_2');

        final l2 = await _pasang(tester);
        await tester.ensureVisible(find.text('Sesi PK A fase 2'));
        await tester.pump();
        await tester.tap(find.text('Sesi PK A fase 2'));
        await tester.pumpAndSettle();
        expect(l2.lokasi, '/pertemuan/$idProgramContoh/A_pk_2');
        semantik.dispose();
      });

      testWidgets('pertemuan tanpa judul: panahnya menyebut mapel dan kelas', (tester) async {
        final tanpaJudul = pertemuanUji('A', 'pu', 2, mulai: DateTime.utc(2027, 3, 18, 3), selesai: DateTime.utc(2027, 3, 18, 5), judul: '');
        await _pasang(tester, pertemuan: [tanpaJudul]);
        expect(find.byTooltip('Lihat detail Penalaran Umum - Kelas A'), findsOneWidget);
      });

      testWidgets('staf: tanda kelas yang diampu tetap ada, karena menandai mapelnya', (tester) async {
        await _pasang(tester, anggota: anggotaUji(PeranProgram.tentor), slot: [slotUji('A', 'pu', tentor: [uidPesertaContoh])]);
        await tester.tap(find.widgetWithText(DropdownButtonFormField<String>, 'Semua kelas'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kelas A').last);
        await tester.pumpAndSettle();
        expect(find.text('Kelas yang kamu ampu'), findsOneWidget);
        expect(find.text('Lihat detail'), findsNothing);
      });
    });

    group('keterangan di bawah judul (b1-41, c2-20)', () {
      const peserta = 'Jadwal semua kelas per fase. Kamu boleh ikut kelas lain; kehadiranmu tetap dihitung.';
      const staf = 'Jadwal semua kelas per fase. Kelas yang kamu ampu diberi tanda.';
      const menunggu = 'Jadwal semua kelas per fase. Kamu bisa ikut setelah pendaftaranmu diterima.';
      const selesai = 'Program ini sudah selesai. Jadwal, materi, dan rekamannya masih bisa dibuka.';
      final akun = <String, (Keanggotaan?, String)>{
        'peserta': (anggotaUji(PeranProgram.peserta), peserta),
        'tentor': (anggotaUji(PeranProgram.tentor), staf),
        'fasilitator': (anggotaUji(PeranProgram.fasilitator), staf),
        'calon peserta': (anggotaUji(PeranProgram.peserta, diterima: false), menunggu),
        'calon tentor': (anggotaUji(PeranProgram.tentor, diterima: false), menunggu),
        'admin': (null, 'Jadwal semua kelas per fase.'),
      };
      akun.forEach((nama, isi) {
        testWidgets(nama, (tester) async {
          final (anggota, kalimat) = isi;
          await _pasang(tester, anggota: anggota, admin: anggota == null);
          expect(find.text(kalimat), findsOneWidget);
          for (final program in [programUji(status: StatusProgram.selesai), programUji(berakhir: DateTime.utc(2027, 3, 15))]) {
            await _pasang(tester, anggota: anggota, admin: anggota == null, program: program);
            expect(find.text(selesai), findsOneWidget);
            expect(find.text(kalimat), findsNothing);
          }
        });
      });

      testWidgets('rekaman yang sudah diturunkan otomatis tidak dijanjikan', (tester) async {
        final contoh = kasusSah('program').first;
        final program = ProgramBimbel.dariMap(idProgramContoh, {...contoh.data, 'status': 'selesai', 'rekamanDiturunkan': Timestamp.fromDate(DateTime.utc(2027, 3, 1))});
        await _pasang(tester, program: program);
        expect(find.text('Program ini sudah selesai. Jadwal dan materinya masih bisa dibuka.'), findsOneWidget);
      });
    });

    testWidgets('program sudah berakhir: tidak lagi mengajak ikut kelas lain (c2-20)', (tester) async {
      await _pasang(tester, program: programUji(status: StatusProgram.selesai));
      await _lihatSemua(tester);
      expect(find.text('Sesi PU B fase 1'), findsOneWidget);
      expect(find.text(labelLintasKelas), findsNothing);
    });

    testWidgets('kelas sendiri disorot dan kelas lain berlabel lintas kelas', (tester) async {
      await _pasang(tester);
      await _lihatSemua(tester);
      // Empat pertemuan kelas A (satu belum dijadwalkan) dan empat kelas B.
      expect(find.text('Kelasmu'), findsNWidgets(4));
      expect(find.text(labelLintasKelas), findsNWidgets(4));
    });

    testWidgets('kelas sendiri ditempatkan lebih dulu dalam kartu mapel', (tester) async {
      await _pasang(tester, anggota: anggotaUji(PeranProgram.peserta, kelas: 'B'));
      await _lihatSemua(tester);
      final a = tester.getTopLeft(find.text('Kelas A').first).dy;
      final b = tester.getTopLeft(find.text('Kelas B').first).dy;
      expect(b, lessThan(a));
    });

    testWidgets('peserta menunggu dan tanpa kelas tidak mendapat sorotan atau label lintas', (tester) async {
      await _pasang(tester, anggota: anggotaUji(PeranProgram.peserta, tanpaKelas: true));
      expect(find.text('Kelasmu'), findsNothing);
      expect(find.text(labelLintasKelas), findsNothing);
    });

    testWidgets('ketuk Lihat detail membuka halaman pertemuan', (tester) async {
      final l = await _pasang(tester);
      await _lihatSemua(tester);
      await tester.ensureVisible(find.text('Lihat detail').first);
      await tester.pump();
      await tester.tap(find.text('Lihat detail').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('detail '), findsOneWidget);
      expect(l.lokasi, startsWith('/pertemuan/$idProgramContoh/'));
    });
  });

  group('tombol Meet', () {
    // A_pu_2 mulai 12.30 WIB; Meet aktif 12.15 WIB.
    testWidgets('sebelum 15 menit: tombol nonaktif dengan jam aktif', (tester) async {
      await _pasang(tester, meet: [_meet('A_pu_2')], sekarang: DateTime.utc(2027, 3, 15, 5, 14));
      expect(find.text('Meet aktif pukul 12.15 WIB'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombol('Meet aktif pukul 12.15 WIB')).onPressed, isNull);
      expect(find.text('Buka Google Meet'), findsNothing);
    });

    testWidgets('mulai 15 menit sebelum: tombol aktif membuka tautan', (tester) async {
      final l = await _pasang(tester, meet: [_meet('A_pu_2')], sekarang: DateTime.utc(2027, 3, 15, 5, 15));
      expect(find.text('Buka Google Meet'), findsOneWidget);
      await tester.ensureVisible(find.text('Buka Google Meet'));
      await tester.pump();
      await tester.tap(find.text('Buka Google Meet'));
      await tester.pump();
      expect(l.dibuka, [tautanMeet]);
    });

    testWidgets('pembaca layar: Meet dan Lihat detail dua tombol sendiri, dan kartunya bukan tombol (A-205)', (tester) async {
      final semantik = tester.ensureSemantics();
      final l = await _pasang(tester, meet: [_meet('A_pu_2')], sekarang: DateTime.utc(2027, 3, 15, 5, 20), lebar: 1280, tinggi: 2400);
      await _lihatSemua(tester);
      const detail = 'Lihat detail Penalaran Umum, Kelas A, Fase 2';
      periksaNamaTombol([
        'Buka Google Meet',
        for (final mapel in ['Penalaran Umum', 'Pengetahuan Kuantitatif'])
          for (final kelas in ['A', 'B'])
            for (final fase in [1, 2]) 'Lihat detail $mapel, Kelas $kelas, Fase $fase',
      ]);
      for (final label in ['Buka Google Meet', detail]) {
        expect(find.semantics.byLabel(label).evaluate().single.getSemanticsData().hasAction(SemanticsAction.tap), isTrue, reason: label);
      }
      final kartu = tester.getSemantics(find.text('Sesi PU A fase 2')).getSemanticsData();
      expect(kartu.hasAction(SemanticsAction.tap), isFalse);
      expect(kartu.flagsCollection.isFocused, Tristate.none, reason: 'bukan perhentian Tab');

      // Kartunya tetap bisa diketuk di mana saja.
      await tester.tapAt(tester.getTopRight(find.ancestor(of: find.text('Sesi PU A fase 2'), matching: find.byType(InkWell)).first) + const Offset(-20, 20));
      await tester.pumpAndSettle();
      expect(l.lokasi, '/pertemuan/$idProgramContoh/A_pu_2');
      semantik.dispose();
    });

    testWidgets('tautan belum diisi: ada keterangan', (tester) async {
      await _pasang(tester, meet: const []);
      // A_pu_2, B_pu_2, A_pk_2, B_pk_2 dan sebagainya yang belum selesai dan terjadwal.
      expect(find.text('Tautan Meet belum diisi'), findsWidgets);
      expect(find.text('Buka Google Meet'), findsNothing);
    });

    testWidgets('pertemuan selesai tidak punya tombol Meet', (tester) async {
      await _pasang(tester, meet: [_meet('A_pu_1'), _meet('B_pu_1')]);
      expect(find.text('Buka Google Meet'), findsNothing);
    });

    testWidgets('anggota yang masih menunggu tidak melihat Meet sama sekali', (tester) async {
      await _pasang(tester, anggota: anggotaUji(PeranProgram.peserta, diterima: false), meet: [_meet('A_pu_2')], sekarang: DateTime.utc(2027, 3, 15, 5, 20));
      expect(find.text('Buka Google Meet'), findsNothing);
      expect(find.textContaining('Meet aktif'), findsNothing);
      expect(find.text('Tautan Meet belum diisi'), findsNothing);
    });

    testWidgets('tautan Meet yang tidak sah tidak dibuka', (tester) async {
      await _pasang(tester, meet: [const Meet(id: 'A_pu_2', tautan: 'http://evil.example.com/x')], sekarang: DateTime.utc(2027, 3, 15, 5, 20));
      expect(find.text('Buka Google Meet'), findsNothing);
    });

    testWidgets('admin melihat tombol Meet', (tester) async {
      await _pasang(tester, admin: true, meet: [_meet('A_pu_2')], sekarang: DateTime.utc(2027, 3, 15, 5, 20));
      expect(find.text('Buka Google Meet'), findsOneWidget);
    });

    // Server menolak anggota yang membaca tautan Meet sesudah program selesai (A-222): layar tidak memintanya, jadi tidak ada
    // galat dan tidak ada "belum diisi" di pertemuan yang belum sempat berlangsung.
    for (final (nama, program, sekarang) in [
      ('ditutup panitia', programUji(status: StatusProgram.selesai), DateTime.utc(2027, 3, 15, 5, 20)),
      ('lewat tanggal berakhir', programUji(berakhir: DateTime.utc(2027, 3, 15, 5)), DateTime.utc(2027, 3, 15, 5, 20)),
    ]) {
      testWidgets('program $nama: Meet tidak dimuat dan tidak ada galat (A-222)', (tester) async {
        for (final admin in [false, true]) {
          final l = await _pasang(
            tester,
            admin: admin,
            program: program,
            sekarang: sekarang,
            siapkan: (r) => r.gagal(KunciRepo.meet(idProgramContoh), FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied')),
          );
          await _lihatSemua(tester);
          expect(l.repo.meetDibaca, isEmpty);
          expect(find.text('Sesi PU A fase 2'), findsOneWidget);
          expect(find.textContaining('Meet'), findsNothing);
        }
      });
    }
  });

  group('saringan bawaan', () {
    testWidgets('peserta: mulai dari kelas sendiri dan fase yang sedang berjalan', (tester) async {
      await _pasang(tester);
      expect(find.widgetWithText(DropdownButtonFormField<String>, 'Kelas A'), findsOneWidget);
      expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('fase-2'))).selected, isTrue);
      expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('fase-semua'))).selected, isFalse);
      expect(find.text('Sesi PU A fase 2'), findsOneWidget);
      expect(find.text('Sesi PK A fase 2'), findsOneWidget);
      expect(find.text('Sesi PU A fase 1'), findsNothing);
      expect(find.text('Sesi PU B fase 2'), findsNothing);
      expect(find.text(labelLintasKelas), findsNothing);
    });

    testWidgets('chip fase berpindah fase, Semua fase menampilkan semuanya', (tester) async {
      await _pasang(tester);
      await tester.tap(find.byKey(const ValueKey('fase-1')));
      await tester.pumpAndSettle();
      expect(find.text('Sesi PU A fase 1'), findsOneWidget);
      expect(find.text('Sesi PU A fase 2'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('fase-semua')));
      await tester.pumpAndSettle();
      expect(find.text('Sesi PU A fase 1'), findsOneWidget);
      expect(find.text('Sesi PU A fase 2'), findsOneWidget);
    });

    testWidgets('pilihan Semua kelas tetap ada untuk peserta', (tester) async {
      await _pasang(tester);
      await _lihatSemua(tester);
      expect(find.text('Sesi PU B fase 2'), findsOneWidget);
      expect(find.text(labelLintasKelas), findsNWidgets(4));
    });

    testWidgets('di luar semua fase: mulai dari Semua fase', (tester) async {
      await _pasang(tester, sekarang: DateTime.utc(2027, 5, 1, 3));
      expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('fase-semua'))).selected, isTrue);
      expect(find.text('Sesi PU A fase 1'), findsOneWidget);
      expect(find.text('Sesi PU A fase 2'), findsOneWidget);
    });
  });

  group('filter', () {
    Future<void> pilih(WidgetTester tester, String label, String teks) async {
      await tester.tap(find.widgetWithText(DropdownButtonFormField<String>, label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(teks).last);
      await tester.pumpAndSettle();
    }

    testWidgets('filter kelas menyisakan satu kelas', (tester) async {
      await _pasang(tester);
      await _lihatSemua(tester);
      await pilih(tester, 'Semua kelas', 'Kelas B');
      expect(find.text('Kelasmu'), findsNothing);
      expect(find.text(labelLintasKelas), findsNWidgets(4));
    });

    testWidgets('filter mapel menyisakan satu mapel', (tester) async {
      await _pasang(tester);
      await _lihatSemua(tester);
      await pilih(tester, 'Semua mapel', 'Pengetahuan Kuantitatif');
      expect(find.text('Penalaran Umum'), findsNothing);
      // Dua judul kartu dan satu nilai terpilih di pemilih mapel.
      expect(find.text('Pengetahuan Kuantitatif'), findsNWidgets(3));
    });

    testWidgets('tanpa hasil: kosong ramah dan hapus filter memulihkan', (tester) async {
      // Hanya A_pu_1 dan B_pu_1 pada mapel pu: filter kelas B + mapel pk fase 2 tetap ada, jadi buang dulu pertemuan B pk.
      await _pasang(tester, pertemuan: [pertemuanUji('A', 'pu', 1, mulai: DateTime.utc(2027, 3, 2, 3), selesai: DateTime.utc(2027, 3, 2, 4))]);
      // Peserta kelas A mulai dari kelasnya sendiri.
      await pilih(tester, 'Kelas A', 'Kelas B');
      expect(find.text('Tidak ada yang cocok'), findsOneWidget);
      await tester.tap(find.text('Hapus filter'));
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada yang cocok'), findsNothing);
      expect(find.text('Penalaran Umum'), findsOneWidget);
    });

    testWidgets('satu kelas: tanpa filter kelas', (tester) async {
      await _pasang(
        tester,
        program: programUji(kelas: const ['A']),
        pertemuan: [pertemuanUji('A', 'pu', 1, mulai: DateTime.utc(2027, 3, 2, 3), selesai: DateTime.utc(2027, 3, 2, 4))],
      );
      expect(find.widgetWithText(DropdownButtonFormField<String>, 'Semua kelas'), findsNothing);
      expect(find.widgetWithText(DropdownButtonFormField<String>, 'Semua mapel'), findsOneWidget);
    });
  });

  group('keadaan', () {
    testWidgets('memuat sebelum data pertemuan datang', (tester) async {
      final repo = RepoPengintai();
      isiRepo(repo, uid: uidPesertaContoh, anggota: anggotaUji(PeranProgram.peserta));
      await pasangHalaman(tester, const HalamanJadwalProgram(), anggota: anggotaUji(PeranProgram.peserta), repoLain: repo, tunggu: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Memuat jadwal'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      repo.isiPertemuan(idProgramContoh, pertemuanLengkap());
      await tester.pumpAndSettle();
      expect(find.text('Sesi PU A fase 2'), findsOneWidget);
    });

    testWidgets('kosong: jadwal belum tersedia', (tester) async {
      await _pasang(tester, pertemuan: const []);
      expect(find.text('Jadwal belum tersedia'), findsOneWidget);
    });

    testWidgets('galat: pesan Indonesia dan coba lagi', (tester) async {
      final repo = RepoPengintai();
      await pasangHalaman(
        tester,
        const HalamanJadwalProgram(),
        anggota: anggotaUji(PeranProgram.peserta),
        repoLain: repo,
        siapkan: (r) => r.gagal(KunciRepo.pertemuan(idProgramContoh), FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied')),
      );
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      repo.isiPertemuan(idProgramContoh, pertemuanLengkap());
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Sesi PU A fase 2'), findsOneWidget);
    });

    testWidgets('akun bukan anggota: belum terdaftar', (tester) async {
      await pasangHalaman(tester, const HalamanJadwalProgram(), pertemuan: pertemuanLengkap());
      expect(find.text('Belum terdaftar'), findsOneWidget);
      await tester.tap(find.text('Lihat program'));
      await tester.pumpAndSettle();
      expect(find.text('tujuan /daftar'), findsOneWidget);
    });

    testWidgets('program tidak terbaca', (tester) async {
      await _pasang(tester, programKosong: true);
      expect(find.text('Program belum bisa dibuka'), findsOneWidget);
    });
  });

  group('peran', () {
    testWidgets('tentor: kelas yang diampu disorot, tanpa label lintas kelas', (tester) async {
      await _pasang(
        tester,
        anggota: anggotaUji(PeranProgram.tentor),
        slot: [
          slotUji('A', 'pu', tentor: [uidPesertaContoh]),
        ],
      );
      // Bawaan fase berjalan: A_pu_2. Semua fase: A_pu_1 dan A_pu_2.
      expect(find.text('Kelas yang kamu ampu'), findsOneWidget);
      await _lihatSemua(tester);
      expect(find.text('Kelas yang kamu ampu'), findsNWidgets(2));
      expect(find.text('Kelasmu'), findsNothing);
      expect(find.text(labelLintasKelas), findsNothing);
    });

    testWidgets('fasilitator melihat tombol Meet', (tester) async {
      await _pasang(
        tester,
        anggota: anggotaUji(PeranProgram.fasilitator),
        meet: [_meet('A_pu_2')],
        slot: [
          slotUji('A', 'pu', fasilitator: [uidPesertaContoh]),
        ],
        sekarang: DateTime.utc(2027, 3, 15, 5, 20),
      );
      expect(find.text('Buka Google Meet'), findsOneWidget);
    });

    testWidgets('admin tanpa keanggotaan: pemilih program, semua kelas, tanpa sorotan', (tester) async {
      await _pasang(tester, admin: true);
      expect(find.text('Program yang dilihat (admin)'), findsOneWidget);
      expect(find.text('Bimbel UTBK Uji'), findsOneWidget);
      // Admin tanpa kelas: semua kelas sejak awal.
      expect(find.widgetWithText(DropdownButtonFormField<String>, 'Semua kelas'), findsOneWidget);
      expect(find.text('Kelasmu'), findsNothing);
      expect(find.text(labelLintasKelas), findsNothing);
      expect(find.text('Kelas A'), findsWidgets);
      expect(find.text('Kelas B'), findsWidgets);
    });

    testWidgets('admin tanpa program bimbel: kosong ramah', (tester) async {
      await _pasang(tester, admin: true, programKosong: true);
      expect(find.text('Belum ada program bimbel'), findsOneWidget);
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          await _pasang(tester, meet: [_meet('A_pu_2'), _meet('B_pu_2')], sekarang: DateTime.utc(2027, 3, 15, 5, 20), lebar: lebar, tinggi: tinggi, skala: skala);
          await _lihatSemua(tester);
          // Kembali ke atas sebelum menelusuri: memilih saringan menggulir pemilih ke layar.
          for (final g in tester.stateList<ScrollableState>(find.byType(Scrollable))) {
            g.position.jumpTo(0);
          }
          await tester.pump();
// Telusuri seluruh jadwal bertahap supaya setiap baris dibangun dan diukur, lalu tegaskan isinya memang ada.
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll(['Fase 1', 'Sesi PU A fase 1', 'Sesi PK A fase 1', 'Kelasmu', labelLintasKelas, 'Fase 2', 'Buka Google Meet', 'Absen terbuka', 'Sesi PK B fase 2']));
          expect(h.posisiAkhir, h.maksimum);
        });
      }
    }
  });
}
