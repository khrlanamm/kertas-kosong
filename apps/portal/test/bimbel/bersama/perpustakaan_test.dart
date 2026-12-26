import 'dart:ui' show SemanticsAction, Tristate;

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_perpustakaan.dart';

import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_bersama.dart';
import '../bantu/bantu_telusur.dart';

Future<Lingkungan> _pasang(
  WidgetTester tester, {
  Keanggotaan? anggota,
  bool admin = false,
  List<Pertemuan>? pertemuan,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  void Function(RepoPengintai repo)? siapkan,
}) => pasangHalaman(
  tester,
  const HalamanPerpustakaan(),
  anggota: anggota ?? (admin ? null : anggotaUji(PeranProgram.peserta)),
  admin: admin,
  pertemuan: pertemuan ?? pertemuanLengkap(),
  lebar: lebar,
  tinggi: tinggi,
  skala: skala,
  siapkan: siapkan,
);

Future<void> _pilih(WidgetTester tester, String label, String teks) async {
  await tester.tap(find.widgetWithText(DropdownButtonFormField<String>, label));
  await tester.pumpAndSettle();
  await tester.tap(find.text(teks).last);
  await tester.pumpAndSettle();
}

/// Buka bagian materi dan kehadiran pada kartu pertemuan berjudul [judul]. Tidak memakai pumpAndSettle karena
/// indikator memuat berputar tanpa henti.
Future<void> _bukaBagian(WidgetTester tester, String judul) async {
  final kartu = find.ancestor(of: find.text(judul), matching: find.byType(Card)).first;
  final t = find.descendant(of: kartu, matching: find.text('Materi dan kehadiran'));
  await tester.ensureVisible(t);
  await tester.pump();
  await tester.tap(t);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  setUpAll(siapkanLokal);

  group('daftar', () {
    testWidgets('hanya pertemuan selesai atau berekaman, dikelompokkan per mapel', (tester) async {
      await _pasang(tester);
      expect(find.text('Sesi PU A fase 1'), findsOneWidget);
      expect(find.text('Sesi PU B fase 1'), findsOneWidget);
      expect(find.text('Sesi PK B fase 1'), findsOneWidget);
      expect(find.text('Sesi PK B fase 2'), findsOneWidget);
      // Belum selesai atau belum dijadwalkan: tidak ada di perpustakaan.
      expect(find.text('Sesi PU A fase 2'), findsNothing);
      expect(find.text('Sesi PU B fase 2'), findsNothing);
      expect(find.text('Sesi PK A fase 1'), findsNothing);
      expect(find.text('Sesi PK A fase 2'), findsNothing);
      expect(find.text('Penalaran Umum (2)'), findsOneWidget);
      expect(find.text('Pengetahuan Kuantitatif (2)'), findsOneWidget);
    });

    testWidgets('pertemuan berekaman muncul walau jadwalnya belum selesai', (tester) async {
      await _pasang(
        tester,
        pertemuan: [pertemuanUji('A', 'pu', 2, mulai: DateTime.utc(2027, 3, 20, 3), selesai: DateTime.utc(2027, 3, 20, 4), rekaman: rekamanYoutube)],
      );
      expect(find.text('Sesi PU A fase 2'), findsOneWidget);
    });

    testWidgets('kelompok per fase', (tester) async {
      await _pasang(tester);
      await tester.tap(find.widgetWithText(DropdownButtonFormField<KelompokPerpustakaan>, 'Kelompokkan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Per fase').last);
      await tester.pumpAndSettle();
      expect(find.text('Fase 1 (3)'), findsOneWidget);
      expect(find.text('Fase 2 (1)'), findsOneWidget);
      expect(find.text('Penalaran Umum (2)'), findsNothing);
    });

    testWidgets('ketuk judul membuka halaman pertemuan', (tester) async {
      final l = await _pasang(tester);
      await tester.tap(find.text('Sesi PU A fase 1'));
      await tester.pumpAndSettle();
      expect(l.lokasi, '/pertemuan/$idProgramContoh/A_pu_1');
      expect(find.text('detail A_pu_1'), findsOneWidget);
    });

    testWidgets('bagi pembaca layar judul hanya seluas barisnya, dan tombol materi menyebut terbuka atau tertutup', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester, pertemuan: [pertemuanUji('A', 'pu', 1, mulai: DateTime.utc(2027, 2, 2, 3), selesai: DateTime.utc(2027, 2, 2, 4), rekaman: rekamanYoutube)]);
      const judul = 'Sesi PU A fase 1';
      final simpul = find.semantics.byLabel(RegExp(judul)).evaluate().single;
      expect(kotakSimpul(simpul), rectMoreOrLessEquals(tester.getRect(find.ancestor(of: find.text(judul), matching: find.byType(InkWell)).first)));
      expect(simpul.getSemanticsData().flagsCollection.isButton, isTrue, reason: 'judulnya membuka pertemuan (A-205)');
      expect(simpul.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      Tristate terbuka(String label) {
        final data = tester.getSemantics(find.text(label)).getSemanticsData();
        expect((data.label, data.flagsCollection.isButton), ('$label, Penalaran Umum, Kelas A, Fase 1', true));
        return data.flagsCollection.isExpanded;
      }

      expect(terbuka('Materi dan kehadiran'), Tristate.isFalse);
      await _bukaBagian(tester, judul);
      expect(terbuka('Tutup materi dan kehadiran'), Tristate.isTrue);
      semantik.dispose();
    });

    testWidgets('pembaca layar: rekaman dan materi menyebut pertemuannya (A-205)', (tester) async {
      final semantik = tester.ensureSemantics();
      await _pasang(tester, tinggi: 2400);
      periksaNamaTombol([
        'Tonton rekaman (YouTube), Penalaran Umum, Kelas A, Fase 1',
        'Tonton rekaman (Google Drive), Pengetahuan Kuantitatif, Kelas B, Fase 1',
        'Materi dan kehadiran, Penalaran Umum, Kelas A, Fase 1',
        'Materi dan kehadiran, Penalaran Umum, Kelas B, Fase 1',
        'Materi dan kehadiran, Pengetahuan Kuantitatif, Kelas B, Fase 1',
      ]);
      semantik.dispose();
    });

    testWidgets('arsip: judul yang tidak membuka pertemuan bukan tombol (A-205)', (tester) async {
      final semantik = tester.ensureSemantics();
      await pasangHalaman(
        tester,
        Scaffold(body: BarisPerpustakaan(program: programUji(), pertemuan: pertemuanLengkap().first, tampilkanMapel: true, bukaPertemuan: false)),
        anggota: anggotaUji(PeranProgram.peserta),
      );
      final data = tester.getSemantics(find.text('Sesi PU A fase 1')).getSemanticsData();
      expect((data.flagsCollection.isButton, data.hasAction(SemanticsAction.tap)), (false, false));
      semantik.dispose();
    });

    testWidgets('kosong ramah bila belum ada rekaman', (tester) async {
      await _pasang(tester, pertemuan: [pertemuanUji('A', 'pu', 2, mulai: DateTime.utc(2027, 3, 20, 3), selesai: DateTime.utc(2027, 3, 20, 4))]);
      expect(find.text('Belum ada rekaman'), findsOneWidget);
    });
  });

  group('filter', () {
    testWidgets('mapel', (tester) async {
      await _pasang(tester);
      await _pilih(tester, 'Semua mapel', 'Pengetahuan Kuantitatif');
      expect(find.text('Sesi PK B fase 1'), findsOneWidget);
      expect(find.text('Sesi PU A fase 1'), findsNothing);
    });

    testWidgets('kelas', (tester) async {
      await _pasang(tester);
      await _pilih(tester, 'Semua kelas', 'Kelas A');
      expect(find.text('Sesi PU A fase 1'), findsOneWidget);
      expect(find.text('Sesi PU B fase 1'), findsNothing);
      expect(find.text('Sesi PK B fase 1'), findsNothing);
    });

    testWidgets('fase', (tester) async {
      await _pasang(tester);
      await tester.tap(find.widgetWithText(DropdownButtonFormField<int>, 'Semua fase'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fase 2').last);
      await tester.pumpAndSettle();
      expect(find.text('Sesi PK B fase 2'), findsOneWidget);
      expect(find.text('Sesi PU A fase 1'), findsNothing);
    });

    testWidgets('tanpa hasil: kosong ramah dan hapus filter', (tester) async {
      await _pasang(tester);
      await _pilih(tester, 'Semua kelas', 'Kelas A');
      await _pilih(tester, 'Semua mapel', 'Pengetahuan Kuantitatif');
      expect(find.text('Tidak ada yang cocok'), findsOneWidget);
      await tester.tap(find.text('Hapus filter'));
      await tester.pumpAndSettle();
      expect(find.text('Sesi PU A fase 1'), findsOneWidget);
      expect(find.text('Sesi PK B fase 1'), findsOneWidget);
    });
  });

  group('rekaman', () {
    testWidgets('ikon dan nama platform dari host, tautan dibuka di tab baru', (tester) async {
      final l = await _pasang(tester);
      expect(find.text('Tonton rekaman (YouTube)'), findsOneWidget);
      expect(find.text('Tonton rekaman (Google Drive)'), findsOneWidget);
      expect(find.byIcon(Icons.smart_display_outlined), findsOneWidget);
      expect(find.byIcon(Icons.folder_open_outlined), findsOneWidget);
      expect(find.text('Rekaman belum tersedia'), findsNWidgets(2));
      await tester.tap(find.text('Tonton rekaman (YouTube)'));
      await tester.pump();
      expect(l.dibuka, [rekamanYoutube]);
    });

    testWidgets('tautan rekaman yang tidak sah dianggap belum tersedia', (tester) async {
      await _pasang(
        tester,
        pertemuan: [pertemuanUji('A', 'pu', 1, mulai: DateTime.utc(2027, 3, 2, 3), selesai: DateTime.utc(2027, 3, 2, 4), rekaman: 'http://evil.example.com/x')],
      );
      expect(find.text('Rekaman belum tersedia'), findsOneWidget);
      expect(find.textContaining('Tonton rekaman'), findsNothing);
    });
  });

  group('muat malas materi dan kehadiran', () {
    testWidgets('tidak ada kueri materi atau absen sebelum baris dibuka', (tester) async {
      final l = await _pasang(tester);
      expect(l.repo.materiDibaca, isEmpty);
      expect(l.repo.absenPertemuanDibaca, isEmpty);
    });

    testWidgets('hanya pertemuan yang dibuka memanggil repo', (tester) async {
      final l = await _pasang(
        tester,
        siapkan: (r) {
          r.isiMateri(idProgramContoh, 'A_pu_1', [
            materiUji('A_pu_1', 1, JenisMateri.tautan, judul: 'Latihan soal', url: 'https://contoh.org/soal'),
            materiUji('A_pu_1', 2, JenisMateri.catatan, judul: 'Rangkuman', teks: 'Isi rangkuman'),
          ]);
          r.isiAbsenPertemuan(idProgramContoh, 'A_pu_1', [
            absenUji('A_pu_1', 'u1'),
            absenUji('A_pu_1', 'u2', kelasAsal: 'B', lintas: true),
          ]);
          r.isiMateri(idProgramContoh, 'B_pu_1', const []);
          r.isiAbsenPertemuan(idProgramContoh, 'B_pu_1', const []);
        },
      );
      await _bukaBagian(tester, 'Sesi PU A fase 1');
      expect(l.repo.materiDibaca, ['A_pu_1']);
      expect(l.repo.absenPertemuanDibaca, ['A_pu_1']);
      expect(find.text('Materi (2)'), findsOneWidget);
      expect(find.text('Latihan soal'), findsOneWidget);
      expect(find.text('Situs: contoh.org'), findsOneWidget);
      expect(find.text('Rangkuman'), findsOneWidget);
      expect(find.text('2 hadir, 1 lintas kelas'), findsOneWidget);

      await _bukaBagian(tester, 'Sesi PU B fase 1');
      expect(l.repo.materiDibaca, ['A_pu_1', 'B_pu_1']);
      expect(find.text('Belum ada materi untuk pertemuan ini.'), findsOneWidget);
      expect(find.text('Belum ada yang hadir'), findsOneWidget);
      // Dua pertemuan lain tidak pernah dibaca.
      expect(l.repo.materiDibaca.toSet(), {'A_pu_1', 'B_pu_1'});
    });

    testWidgets('memuat dan galat materi', (tester) async {
      final l = await _pasang(
        tester,
        siapkan: (r) {
          r.gagal(KunciRepo.materi(idProgramContoh, 'A_pu_1'), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
        },
      );
      await _bukaBagian(tester, 'Sesi PU A fase 1');
      expect(find.text('Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.'), findsWidgets);
      // B_pu_1 belum diisi: memuat.
      await _bukaBagian(tester, 'Sesi PU B fase 1');
      expect(find.text('Memuat materi'), findsOneWidget);
      expect(l.repo.materiDibaca, contains('B_pu_1'));
    });

    testWidgets('menutup baris melepas langganan dan tombol berubah label', (tester) async {
      await _pasang(tester, siapkan: (r) => r.isiMateri(idProgramContoh, 'A_pu_1', const []));
      await _bukaBagian(tester, 'Sesi PU A fase 1');
      expect(find.text('Tutup materi dan kehadiran'), findsOneWidget);
      await tester.tap(find.text('Tutup materi dan kehadiran'));
      await tester.pumpAndSettle();
      expect(find.text('Tutup materi dan kehadiran'), findsNothing);
      expect(find.text('Belum ada materi untuk pertemuan ini.'), findsNothing);
    });
  });

  group('keadaan', () {
    testWidgets('memuat', (tester) async {
      final repo = RepoPengintai();
      isiRepo(repo, uid: uidPesertaContoh, anggota: anggotaUji(PeranProgram.peserta));
      await pasangHalaman(tester, const HalamanPerpustakaan(), anggota: anggotaUji(PeranProgram.peserta), repoLain: repo, tunggu: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Memuat perpustakaan'), findsOneWidget);
      repo.isiPertemuan(idProgramContoh, pertemuanLengkap());
      await tester.pumpAndSettle();
      expect(find.text('Sesi PU A fase 1'), findsOneWidget);
    });

    testWidgets('galat dan coba lagi', (tester) async {
      final repo = RepoPengintai();
      await pasangHalaman(
        tester,
        const HalamanPerpustakaan(),
        anggota: anggotaUji(PeranProgram.peserta),
        repoLain: repo,
        siapkan: (r) => r.gagal(KunciRepo.pertemuan(idProgramContoh), FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied')),
      );
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      repo.isiPertemuan(idProgramContoh, pertemuanLengkap());
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Sesi PU A fase 1'), findsOneWidget);
    });

    testWidgets('tentor dan admin juga melihat perpustakaan', (tester) async {
      await _pasang(tester, anggota: anggotaUji(PeranProgram.tentor));
      expect(find.text('Sesi PU A fase 1'), findsOneWidget);
      await _pasang(tester, admin: true);
      expect(find.text('Program yang dilihat (admin)'), findsOneWidget);
      expect(find.text('Sesi PU A fase 1'), findsOneWidget);
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          await _pasang(
            tester,
            lebar: lebar,
            tinggi: tinggi,
            skala: skala,
            siapkan: (r) {
              r.isiMateri(idProgramContoh, 'A_pu_1', [
                materiUji('A_pu_1', 1, JenisMateri.tautan, judul: 'Latihan soal penalaran umum yang judulnya cukup panjang sekali', url: 'https://contoh.org/soal'),
                materiUji('A_pu_1', 2, JenisMateri.berkas, judul: 'Slide', path: 'materi/$idProgramContoh/A_pu_1/A_pu_1_2.pdf', nama: 'slide-penalaran-umum-pertemuan-pertama.pdf', ukuran: 1500000),
                materiUji('A_pu_1', 3, JenisMateri.catatan, judul: 'Rangkuman', teks: 'Isi **rangkuman** pertemuan.'),
              ]);
              r.isiAbsenPertemuan(idProgramContoh, 'A_pu_1', [absenUji('A_pu_1', 'u1')]);
            },
          );
          await _bukaBagian(tester, 'Sesi PU A fase 1');
// Telusuri seluruh perpustakaan bertahap: bagian yang dibuka (materi dan kehadiran) dan semua kelompok sesudahnya.
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Penalaran Umum (2)',
            'Sesi PU A fase 1',
            'Tonton rekaman (YouTube)',
            'Materi (3)',
            'Latihan soal penalaran umum yang judulnya cukup panjang sekali',
            'slide-penalaran-umum-pertemuan-pertama.pdf · 1,4 MB',
            'Rangkuman',
            '1 hadir',
            'Sesi PU B fase 1',
            'Rekaman belum tersedia',
            'Pengetahuan Kuantitatif (2)',
            'Sesi PK B fase 2',
          ]));
          expect(h.posisiAkhir, h.maksimum);
        });
      }
    }
  });
}
