import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_peringkat.dart';

import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_bersama.dart';
import '../bantu/bantu_telusur.dart';

/// Lima skor dengan seri: 100, 100, 80, 60, 60 jadi peringkat 1, 1, 3, 4, 4.
List<Skor> _lima() => [
  skorUji('u1', 'Andi Satu', 100, hadir: 3),
  skorUji('u2', 'Budi Dua', 100, kelas: 'B', hadir: 3),
  skorUji('u3', 'Citra Tiga', 80, hadir: 2),
  skorUji('u4', 'Dina Empat', 60, kelas: 'B', hadir: 1),
  skorUji(uidPesertaContoh, 'Rani Contoh', 60, hadir: 2),
];

Future<Lingkungan> _pasang(
  WidgetTester tester, {
  Keanggotaan? anggota,
  bool admin = false,
  ProgramBimbel? program,
  List<Skor>? semua,
  List<Skor>? kelasA,
  List<Skor>? kelasB,
  List<Absen> absenSaya = const [],
  List<Abstrak> abstrakSaya = const [],
  RepoPengintai? repoLain,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
  bool tunggu = true,
}) {
  final a = anggota ?? (admin ? null : anggotaUji(PeranProgram.peserta));
  final uid = a?.uid ?? uidAdminContoh;
  return pasangHalaman(
    tester,
    const HalamanPeringkat(),
    anggota: a,
    admin: admin,
    program: program,
    pertemuan: pertemuanLengkap(),
    repoLain: repoLain,
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
    tunggu: tunggu,
    siapkan: (r) {
      if (semua != null) r.isiPeringkat(idProgramContoh, semua);
      if (kelasA != null) r.isiPeringkat(idProgramContoh, kelasA, kelas: 'A');
      if (kelasB != null) r.isiPeringkat(idProgramContoh, kelasB, kelas: 'B');
      r.isiAbsenSaya(idProgramContoh, uid, absenSaya);
      r.isiAbstrakSaya(idProgramContoh, uid, abstrakSaya);
    },
  );
}

Future<void> _lihat(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
}

void main() {
  setUpAll(siapkanLokal);

  group('papan', () {
    testWidgets('peringkat kompetisi dengan seri dan nama tampil', (tester) async {
      await _pasang(tester, semua: _lima());
      expect(find.text('Andi S.'), findsOneWidget);
      expect(find.text('Budi D.'), findsOneWidget);
      expect(find.text('Citra T.'), findsOneWidget);
      expect(find.text('Dina E.'), findsOneWidget);
      expect(find.text('Rani C.'), findsOneWidget);
      // 1, 1, 3, 4, 4
      expect(find.text('1'), findsNWidgets(2));
      expect(find.text('2'), findsNothing);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('4'), findsNWidgets(2));
      expect(find.text('Kelas A · 3 hadir'), findsOneWidget);
      expect(find.text('Kelas B · 3 hadir'), findsOneWidget);
    });

    testWidgets('urutan seri: hadir lebih banyak lebih dulu', (tester) async {
      await _pasang(tester, semua: _lima());
      // Dina Empat (1 hadir) tampil di bawah Rani Contoh (2 hadir) walau poin sama.
      final rani = tester.getTopLeft(find.text('Rani C.')).dy;
      final dina = tester.getTopLeft(find.text('Dina E.')).dy;
      expect(rani, lessThan(dina));
    });

    testWidgets('diperbarui pukul dari jam server (WIB)', (tester) async {
      await _pasang(tester, semua: _lima());
      expect(find.text('Diperbarui pukul 12.00 WIB'), findsOneWidget);
    });

    testWidgets('nama lengkap bila program memakai tampilNama lengkap', (tester) async {
      await _pasang(tester, semua: _lima(), program: programUji(tampilNama: TampilNama.lengkap));
      expect(find.text('Andi Satu'), findsOneWidget);
    });

    testWidgets('poin negatif tampil nol', (tester) async {
      await _pasang(tester, semua: [skorUji('u1', 'Andi Satu', -5, hadir: 1)]);
      expect(find.text('0'), findsWidgets);
    });

    testWidgets('baris kamu disorot dengan penanda teks', (tester) async {
      await _pasang(tester, semua: _lima());
      expect(find.text('Kamu'), findsOneWidget);
      expect(find.text('Posisimu'), findsNothing);
    });

    testWidgets('baris kamu di luar 50 teratas dipin di atas lalu menyatu saat semua ditampilkan', (tester) async {
      final data = [for (var i = 0; i < 59; i++) skorUji('x$i', 'Peserta $i', 1000 - i * 10), skorUji(uidPesertaContoh, 'Rani Contoh', 5)];
      await _pasang(tester, semua: data);
      expect(find.text('Posisimu'), findsOneWidget);
      expect(find.text('Kamu'), findsOneWidget);
      expect(find.text('60'), findsOneWidget, reason: 'peringkat terakhir');
      expect(find.text('Peserta 49 S.'), findsNothing, reason: 'baris ke-50 masih tampil sebagai Peserta 49');
      await _lihat(tester, find.text('Tampilkan semua (60)'));
      await tester.tap(find.text('Tampilkan semua (60)'));
      await tester.pumpAndSettle();
      expect(find.text('Posisimu'), findsNothing);
      expect(find.text('Kamu'), findsOneWidget);
      expect(find.text('Tampilkan 50 teratas saja'), findsOneWidget);
      await tester.tap(find.text('Tampilkan 50 teratas saja'));
      await tester.pumpAndSettle();
      expect(find.text('Posisimu'), findsOneWidget);
    });

    testWidgets('di luar 300 teratas tampil 300+', (tester) async {
      final data = [for (var i = 0; i < 300; i++) skorUji('x$i', 'Peserta $i', 5000 - i)];
      await _pasang(tester, semua: data);
      expect(find.text('Posisimu'), findsOneWidget);
      expect(find.text('300+'), findsOneWidget);
      expect(find.textContaining('di luar 300 teratas'), findsOneWidget);
      expect(find.text('Peringkat menampilkan 300 teratas.', skipOffstage: false), findsOneWidget);
    });

    testWidgets('belum punya skor: tanda strip dan penjelasan', (tester) async {
      await _pasang(tester, semua: [skorUji('u1', 'Andi Satu', 100), skorUji('u2', 'Budi Dua', 90)]);
      expect(find.text('Posisimu'), findsOneWidget);
      expect(find.text('-'), findsOneWidget);
      expect(find.text('Kamu belum punya poin. Hadir di pertemuan untuk masuk peringkat.'), findsOneWidget);
    });

    testWidgets('kosong ramah', (tester) async {
      await _pasang(tester, semua: const []);
      expect(find.text('Belum ada peringkat'), findsOneWidget);
    });
  });

  group('tab kelas', () {
    testWidgets('tab Semua dan satu per kelas; kelas dimuat saat dibuka', (tester) async {
      final l = await _pasang(
        tester,
        semua: _lima(),
        kelasA: [skorUji(uidPesertaContoh, 'Rani Contoh', 60), skorUji('u3', 'Citra Tiga', 80)],
        kelasB: [skorUji('u4', 'Dina Empat', 60, kelas: 'B')],
      );
      expect(find.widgetWithText(Tab, 'Semua'), findsOneWidget);
      expect(find.widgetWithText(Tab, 'Kelas A'), findsOneWidget);
      expect(find.widgetWithText(Tab, 'Kelas B'), findsOneWidget);
      expect(l.repo.peringkatDibaca, [null]);

      await tester.tap(find.widgetWithText(Tab, 'Kelas A'));
      await tester.pumpAndSettle();
      expect(l.repo.peringkatDibaca, [null, 'A']);
      // Peringkat dalam kelas: Citra 1, Rani 2.
      expect(find.text('Andi S.'), findsNothing);
      expect(find.text('Citra T.'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('Kamu'), findsOneWidget);

      await tester.tap(find.widgetWithText(Tab, 'Kelas B'));
      await tester.pumpAndSettle();
      expect(l.repo.peringkatDibaca, [null, 'A', 'B']);
      expect(find.text('Dina E.'), findsOneWidget);
      expect(find.text('Kamu'), findsNothing, reason: 'kelas B bukan kelasmu');

      // Kembali ke tab yang sudah dimuat tidak mengambil ulang.
      await tester.tap(find.widgetWithText(Tab, 'Kelas A'));
      await tester.pumpAndSettle();
      expect(l.repo.peringkatDibaca, [null, 'A', 'B']);
    });

    testWidgets('tab kelas memuat saat data belum datang', (tester) async {
      final repo = RepoPengintai();
      await _pasang(tester, semua: _lima(), kelasA: const [], repoLain: repo);
      repo.tahanPeringkat = Completer<List<Skor>>();
      await tester.tap(find.widgetWithText(Tab, 'Kelas A'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Memuat peringkat'), findsOneWidget);
      repo.tahanPeringkat = null;
    });

    testWidgets('satu kelas: tanpa tab dan tanpa klasemen', (tester) async {
      await _pasang(tester, semua: _lima(), program: programUji(kelas: const ['A']));
      expect(find.byType(TabBar), findsNothing);
      expect(find.text('Klasemen kelas'), findsNothing);
      expect(find.text('Andi S.'), findsOneWidget);
    });
  });

  group('klasemen kelas', () {
    testWidgets('jumlah peserta, total poin, rata-rata, dan pemimpin', (tester) async {
      await _pasang(tester, semua: _lima());
      expect(find.text('Klasemen kelas'), findsOneWidget);
      expect(find.text('240 poin'), findsOneWidget);
      expect(find.text('160 poin'), findsOneWidget);
      expect(find.text('3 peserta di papan peringkat'), findsOneWidget);
      expect(find.text('2 peserta di papan peringkat'), findsOneWidget);
      expect(find.text('Rata-rata 80,0 poin per peserta di papan'), findsNWidgets(2));
      expect(find.text('Memimpin'), findsOneWidget);
      expect(find.text('Kelasmu'), findsOneWidget);
    });

    testWidgets('seri atau semua nol: tidak ada pemimpin', (tester) async {
      await _pasang(tester, semua: [skorUji('u1', 'Andi Satu', 0), skorUji('u2', 'Budi Dua', 0, kelas: 'B')]);
      expect(find.text('Memimpin'), findsNothing);
      expect(find.text('0 poin'), findsNWidgets(2));
    });

    testWidgets('kelas tanpa peserta tetap tampil dengan nol', (tester) async {
      await _pasang(tester, semua: [skorUji('u1', 'Andi Satu', 50)]);
      expect(find.text('0 peserta di papan peringkat'), findsOneWidget);
      expect(find.text('Rata-rata 0,0 poin per peserta di papan'), findsOneWidget);
      expect(find.text('Memimpin'), findsOneWidget);
    });

    testWidgets('memuat dan galat klasemen', (tester) async {
      final repo = RepoPengintai()..tahanPeringkat = Completer<List<Skor>>();
      await _pasang(tester, repoLain: repo, tunggu: false);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Memuat klasemen'), findsOneWidget);
      expect(find.text('Memuat peringkat'), findsOneWidget);
    });
  });

  group('lencana', () {
    testWidgets('kemajuan dan lencana yang diraih', (tester) async {
      await _pasang(tester, semua: _lima(), absenSaya: [absenUji('A_pu_1', uidPesertaContoh)]);
      await _lihat(tester, find.text('Lencanamu'));
      expect(find.text('Lencanamu'), findsOneWidget);
      expect(find.text('Hadir perdana'), findsOneWidget);
      expect(find.text('Diraih'), findsOneWidget);
      // Lengkap satu mapel, satu fase penuh, dan penjelajah masing-masing 1 dari 2.
      expect(find.text('50%'), findsNWidgets(3));
      expect(find.text('0%'), findsNWidgets(3));
    });

    testWidgets('lintas kelas, bonus, dan abstrak diterima', (tester) async {
      await _pasang(
        tester,
        semua: _lima(),
        absenSaya: [absenUji('A_pu_1', uidPesertaContoh, bonus: 3), absenUji('B_pu_1', uidPesertaContoh, lintas: true)],
        abstrakSaya: [Abstrak(id: 'B_pk_1_$uidPesertaContoh', uid: uidPesertaContoh, pertemuanId: 'B_pk_1', status: StatusAbstrak.diterima, poin: 5)],
      );
      await _lihat(tester, find.text('Lencanamu'));
      // Hadir perdana, lintas kelas, dapat bonus, abstrak diterima.
      expect(find.text('Diraih'), findsNWidgets(4));
    });

    testWidgets('abstrak yang belum diterima tidak menghitung', (tester) async {
      await _pasang(
        tester,
        semua: _lima(),
        abstrakSaya: [Abstrak(id: 'B_pk_1_$uidPesertaContoh', uid: uidPesertaContoh, pertemuanId: 'B_pk_1', status: StatusAbstrak.diajukan)],
      );
      await _lihat(tester, find.text('Lencanamu'));
      expect(find.text('Diraih'), findsNothing);
    });

    testWidgets('galat membaca absen: pesan dan coba lagi', (tester) async {
      final repo = RepoPengintai();
      await _pasang(tester, semua: _lima(), repoLain: repo);
      repo.gagal(KunciRepo.absenSaya(idProgramContoh, uidPesertaContoh), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
      await tester.pumpAndSettle();
      await _lihat(tester, find.text('Lencanamu'));
      expect(find.text('Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.'), findsOneWidget);
      repo.isiAbsenSaya(idProgramContoh, uidPesertaContoh, const []);
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Hadir perdana'), findsOneWidget);
    });

    testWidgets('peserta belum dapat kelas tidak punya lencana', (tester) async {
      await _pasang(tester, semua: _lima(), anggota: anggotaUji(PeranProgram.peserta, tanpaKelas: true));
      expect(find.text('Lencanamu'), findsNothing);
    });
  });

  group('peran', () {
    for (final peran in [PeranProgram.tentor, PeranProgram.fasilitator]) {
      testWidgets('${peran.label}: papan tanpa baris kamu dan tanpa lencana', (tester) async {
        await _pasang(tester, anggota: anggotaUji(peran), semua: [..._lima(), skorUji('u9', 'Eko Sembilan', 10)]);
        expect(find.text('Andi S.'), findsOneWidget);
        expect(find.text('Kamu'), findsNothing);
        expect(find.text('Posisimu'), findsNothing);
        expect(find.text('Lencanamu'), findsNothing);
        expect(find.text('Klasemen kelas'), findsOneWidget);
      });
    }

    testWidgets('admin tanpa keanggotaan: pemilih program, papan tanpa baris kamu', (tester) async {
      await _pasang(tester, admin: true, semua: _lima());
      expect(find.text('Program yang dilihat (admin)'), findsOneWidget);
      expect(find.text('Andi S.'), findsOneWidget);
      expect(find.text('Kamu'), findsNothing);
      expect(find.text('Lencanamu'), findsNothing);
    });

    testWidgets('admin tanpa keanggotaan: yang terbuka program asli yang terbit, dan pilihannya menyebut statusnya (A-200)', (tester) async {
      ProgramBimbel buat(String id, int hari, {StatusProgram status = StatusProgram.terbit, bool uji = false}) =>
          ProgramBimbel(id: id, judul: 'Bimbel 2027', status: status, uji: uji, dibuat: DateTime.utc(2026, 12, hari));
      Future<List<(String, String)>> buka(List<ProgramBimbel> daftar) async {
        final repo = RepoPengintai();
        for (final p in daftar) {
          repo
            ..isiProgram(p.id, p)
            ..isiPeringkat(p.id, [skorUji('u-${p.id}', 'Skor ${p.id}', 10)]);
        }
        await pasangHalaman(tester, const HalamanPeringkat(), admin: true, repoLain: repo, siapkan: (r) => r.isiProgramAdmin(daftar));
        final pemilih = tester.widget<DropdownButton<String>>(find.byType(DropdownButton<String>).first);
        return [
          for (final o in pemilih.items!) (o.value == pemilih.value ? 'dipilih' : '', (o.child as Text).data!),
        ];
      }

      final draf = buat('draf', 20, status: StatusProgram.draf);
      final uji = buat('uji', 15, uji: true);
      final asli = buat('asli', 10);
      final selesai = buat('selesai', 5, status: StatusProgram.selesai);
      expect(await buka([draf, uji, asli, selesai]), [
        ('', 'Bimbel 2027 (draf)'),
        ('', 'Bimbel 2027 (uji coba)'),
        ('dipilih', 'Bimbel 2027'),
        ('', 'Bimbel 2027 (selesai)'),
      ]);
      expect(find.textContaining('Skor A.'), findsOneWidget);
      expect((await buka([draf, buat('draf-lama', 1, status: StatusProgram.draf)])).first, ('dipilih', 'Bimbel 2027 (draf)'));
    });

    testWidgets('peserta yang masih menunggu tidak punya baris kamu', (tester) async {
      await _pasang(tester, anggota: anggotaUji(PeranProgram.peserta, diterima: false), semua: _lima());
      expect(find.text('Kamu'), findsNothing);
    });
  });

  group('segarkan dan galat', () {
    testWidgets('tombol segarkan mengambil ulang dan dinonaktifkan selama memuat', (tester) async {
      final repo = RepoPengintai();
      await _pasang(tester, semua: _lima(), repoLain: repo);
      expect(repo.peringkatDibaca, hasLength(1));
      final c = Completer<List<Skor>>();
      repo.tahanPeringkat = c;
      await tester.tap(find.text('Segarkan'));
      await tester.pump();
      expect(repo.peringkatDibaca, hasLength(2));
      expect(tester.widget<ButtonStyleButton>(tombol('Segarkan')).onPressed, isNull);
      // Data lama tetap tampil selama memuat.
      expect(find.text('Andi S.'), findsOneWidget);
      c.complete([skorUji('u7', 'Gita Tujuh', 500)]);
      await tester.pumpAndSettle();
      expect(find.text('Gita T.'), findsOneWidget);
      expect(find.text('Andi S.'), findsNothing);
      expect(tester.widget<ButtonStyleButton>(tombol('Segarkan')).onPressed, isNotNull);
    });

    testWidgets('galat awal: pesan Indonesia dan coba lagi', (tester) async {
      final repo = RepoPengintai()..gagal(KunciRepo.peringkat(idProgramContoh), FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await _pasang(tester, repoLain: repo);
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsWidgets);
      repo.isiPeringkat(idProgramContoh, _lima());
      await tester.tap(find.text('Coba lagi').first);
      await tester.pumpAndSettle();
      expect(find.text('Andi S.'), findsOneWidget);
    });

    testWidgets('galat saat menyegarkan: data lama tetap dengan catatan', (tester) async {
      final repo = RepoPengintai();
      await _pasang(tester, semua: _lima(), repoLain: repo);
      repo.gagal(KunciRepo.peringkat(idProgramContoh), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
      await tester.tap(find.text('Segarkan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Gagal menyegarkan'), findsOneWidget);
      expect(find.text('Andi S.'), findsOneWidget);
    });
  });

  group('penjelasan poin', () {
    testWidgets('angka diambil dari program', (tester) async {
      await _pasang(tester, semua: _lima(), program: programUji(poin: const PengaturanPoin(hadir: 12, lintasKelas: 3, bonusMaks: 4, abstrak: 6, abstrakHari: 10)));
      await _lihat(tester, find.text('Cara poin dihitung'));
      expect(find.text('Cara poin dihitung'), findsOneWidget);
      expect(find.text('Hadir di pertemuan: +12 poin.'), findsOneWidget);
      expect(find.textContaining('tambahan +3 poin, jadi total +15'), findsOneWidget);
      expect(find.textContaining('sampai +4 poin per pertemuan'), findsOneWidget);
      expect(find.textContaining('+6 poin (kirim paling lambat 10 hari'), findsOneWidget);
      expect(find.textContaining('berbagi peringkat yang sama'), findsOneWidget);
    });

    testWidgets('bawaan: lintas kelas tanpa tambahan', (tester) async {
      await _pasang(tester, semua: _lima());
      await _lihat(tester, find.text('Cara poin dihitung'));
      expect(find.text('Hadir di kelas lain tetap dapat poin hadir yang sama.'), findsOneWidget);
    });
  });

  group('ukuran layar dan skala teks', () {
    final banyak = [for (var i = 0; i < 59; i++) skorUji('x$i', 'Muhammad Rizky Pratama Nugraha $i', 1000 - i * 10, kelas: i.isEven ? 'A' : 'B'), skorUji(uidPesertaContoh, 'Rani Contoh', 5)];
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          await _pasang(tester, semua: banyak, kelasA: banyak.where((s) => s.kelas == 'A').toList(), lebar: lebar, tinggi: tinggi, skala: skala, absenSaya: [absenUji('A_pu_1', uidPesertaContoh)]);
// Tab Semua: 50 teratas, baris sendiri yang disematkan, lencana, dan penjelasan poin; ditelusuri bertahap.
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll(['Klasemen kelas', 'Posisimu', 'Rani C.', 'Muhammad R.', '1.000', '760', '510', 'Tampilkan semua (60)', 'Lencanamu', 'Cara poin dihitung']));
          expect(h.ada('420'), isFalse, reason: 'baris ke-59 belum tampil sebelum daftar dibuka penuh');
          // Buka daftar penuh: baris 51 sampai 60 ikut dibangun dan diukur.
          await _lihat(tester, find.text('Tampilkan semua (60)'));
          await tester.tap(find.text('Tampilkan semua (60)'));
          await tester.pumpAndSettle();
          await gulirKeAwal(tester);
          final penuh = await telusuriSemua(tester);
          expect(penuh.teks, containsAll(['1.000', '510', '500', '59', '420', '60', 'Rani C.', 'Tampilkan 50 teratas saja']));
          // Tab Kelas A: 30 peserta kelas A dan baris sendiri di urutan terakhir.
          await gulirKeAwal(tester);
          await _lihat(tester, find.widgetWithText(Tab, 'Kelas A'));
          await tester.tap(find.widgetWithText(Tab, 'Kelas A'));
          await tester.pumpAndSettle();
          final a = await telusuriSemua(tester);
          expect(a.teks, containsAll(['1.000', '720', '420', '31', 'Rani C.', 'Kamu', 'Cara poin dihitung']));
          expect(a.ada('990'), isFalse, reason: 'peserta kelas B tidak tampil di tab Kelas A');
        });
      }
    }
  });
}
