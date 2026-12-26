import 'dart:ui' show SemanticsAction;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart' show Keanggotaan;
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show StatusPendaftar;

import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../rute/bantu_rute.dart';
import 'bantu_bank.dart';
import '../bantu/bantu_telusur.dart';

SoalBank _butir(String id, StatusBank status, String teks, int menit, {String mapel = 'pk', String catatan = ''}) => butirLengkap(
  id,
  status,
  teks: teks,
  timpa: {'mapel': mapel, 'catatanAdmin': catatan, 'diperbarui': Timestamp.fromDate(DateTime.utc(2027, 3, 10, 1, menit))},
);

List<SoalBank> _contoh() => [
  _butir('s1', StatusBank.draf, 'Soal draf tentang pecahan', 5),
  _butir('s2', StatusBank.diajukan, 'Soal diajukan tentang aljabar', 4),
  _butir('s3', StatusBank.perluRevisi, 'Soal revisi tentang geometri', 3, catatan: 'Kunci jawaban keliru, periksa lagi.'),
  _butir('s4', StatusBank.disetujui, 'Soal disetujui tentang statistika', 2, mapel: 'pm'),
];

Future<HasilPasang> _pasang(WidgetTester tester, {Keanggotaan? anggota, ProgramBimbel? program, List<SoalBank>? soal, double lebar = 390, double tinggi = 844, double skala = 1.0, bool tunggu = true, void Function(FakeRepoBimbel)? isi}) {
  final a = anggota ?? keanggotaanTentorContoh();
  return pasangBank(
    tester,
    awal: '/soal-saya',
    anggota: a,
    program: program,
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
    tunggu: tunggu,
    isi: (repo) {
      if (soal != null) repo.isiBankSoalSaya(a.uid, soal);
      isi?.call(repo);
    },
  );
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('keadaan data', () {
    testWidgets('memuat selama daftar belum datang', (tester) async {
      await _pasang(tester, tunggu: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Memuat soal'), findsOneWidget);
    });

    testWidgets('galat izin tampil dengan pesan Indonesia dan Coba lagi', (tester) async {
      final h = await _pasang(tester, isi: (r) => r.gagal(KunciRepo.bankSoalSaya(uidTentorContoh), FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied')));
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      h.repo.isiBankSoalSaya(uidTentorContoh, _contoh());
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Soal draf tentang pecahan'), findsOneWidget);
    });

    testWidgets('belum ada soal: pesan kosong dan tombol soal baru', (tester) async {
      await _pasang(tester, soal: const []);
      expect(find.text('Belum ada soal'), findsOneWidget);
      expect(tombolBank('Soal baru'), findsWidgets);
    });

    testWidgets('bukan tentor: halaman dijelaskan, tanpa membaca soal', (tester) async {
      await _pasang(tester, anggota: keanggotaanPesertaContoh());
      expect(find.text('Halaman ini untuk tentor'), findsOneWidget);
      expect(find.text('Soal baru'), findsNothing);
    });

    testWidgets('tentor yang masih menunggu belum berhak', (tester) async {
      await _pasang(tester, anggota: anggotaMenunggu(PeranProgram.tentor, uid: uidTentorContoh));
      expect(find.text('Halaman ini untuk tentor'), findsOneWidget);
    });
  });

  group('daftar soal', () {
    testWidgets('menampilkan status, mapel, jenis, potongan, dan catatan admin untuk perlu revisi', (tester) async {
      await _pasang(tester, soal: _contoh());
      for (final s in ['Draf', 'Diajukan', 'Perlu revisi', 'Disetujui']) {
        expect(find.text(s), findsOneWidget, reason: 'label status $s');
      }
      expect(find.text('Soal draf tentang pecahan'), findsOneWidget);
      expect(find.text('Soal disetujui tentang statistika'), findsOneWidget);
      expect(find.text('Pengetahuan Kuantitatif'), findsNWidgets(3));
      expect(find.text('Penalaran Matematika'), findsWidgets);
      expect(find.text('· Pilihan ganda'), findsNWidgets(4));
      expect(find.text('Catatan dari panitia'), findsOneWidget);
      expect(find.text('Kunci jawaban keliru, periksa lagi.'), findsOneWidget);
      // Terbaru dulu.
      final y = [for (final t in ['pecahan', 'aljabar', 'geometri', 'statistika']) tester.getTopLeft(find.textContaining(t)).dy];
      expect(y, orderedEquals([...y]..sort()));
    });

    testWidgets('catatan panitia tetap di draf yang baru disimpan, tidak di soal yang diajukan lagi (A-228)', (tester) async {
      await _pasang(
        tester,
        soal: [
          _butir('s5', StatusBank.draf, 'Soal draf', 5, catatan: 'Perbaiki pilihan C.'),
          _butir('s6', StatusBank.diajukan, 'Soal diajukan', 4, catatan: 'Catatan lama.'),
          _butir('s7', StatusBank.draf, 'Soal draf lain', 3),
        ],
      );
      expect(find.text('Perbaiki pilihan C.'), findsOneWidget);
      expect(find.text('Catatan lama.'), findsNothing);
      expect(find.text('Catatan dari panitia'), findsOneWidget);
    });

    testWidgets('pembaca layar: tiap kartu satu tombol, juga yang memuat catatan panitia (A-205)', (tester) async {
      final semantik = tester.ensureSemantics();
      final h = await _pasang(tester, soal: _contoh(), tinggi: 1600);
      for (final teks in ['pecahan', 'aljabar', 'geometri', 'statistika']) {
        final data = simpulTerbaca('tentang $teks').evaluate().single.getSemanticsData();
        expect((data.flagsCollection.isButton, data.hasAction(SemanticsAction.tap)), (true, true), reason: teks);
      }
      final revisi = simpulTerbaca('Kunci jawaban keliru, periksa lagi.');
      expect(revisi.evaluate().single.getSemanticsData().label, contains('tentang geometri'), reason: 'catatannya ikut dibacakan');
      tester.semantics.tap(revisi);
      await tester.pumpAndSettle();
      expect(h.lokasi, '/soal-saya/s3');
      semantik.dispose();
    });

    testWidgets('saringan status dan mapel', (tester) async {
      await _pasang(tester, soal: _contoh());
      expect(find.text('Semua (4)'), findsOneWidget);
      await tester.tap(find.text('Diajukan (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Soal diajukan tentang aljabar'), findsOneWidget);
      expect(find.text('Soal draf tentang pecahan'), findsNothing);

      await tester.tap(find.text('Semua (4)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String?>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Penalaran Matematika').last);
      await tester.pumpAndSettle();
      expect(find.text('Soal disetujui tentang statistika'), findsOneWidget);
      expect(find.text('Soal draf tentang pecahan'), findsNothing);

      await tester.tap(find.text('Draf (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada soal yang cocok'), findsOneWidget);
    });

    testWidgets('soal milik tentor lain tidak ikut (yang dibaca hanya bankSoalSaya akun ini)', (tester) async {
      final punyaku = _butir('s1', StatusBank.draf, 'Soal milikku', 1);
      final punyaLain = _butir('s2', StatusBank.draf, 'Soal tentor lain', 2);
      await _pasang(
        tester,
        soal: [punyaku],
        isi: (r) => r
          ..isiBankSoalSaya('uid-tentor-lain', [punyaLain])
          ..isiBankSoalSemua([punyaku, punyaLain])
          ..isiBankSoalStatus(StatusBank.draf, [punyaku, punyaLain]),
      );
      expect(find.text('Soal milikku'), findsOneWidget);
      expect(find.text('Soal tentor lain'), findsNothing);
      expect(find.text('Semua (1)'), findsOneWidget);
    });

    testWidgets('mengetuk kartu membuka editor soal itu', (tester) async {
      final h = await _pasang(tester, soal: _contoh());
      await tester.tap(find.text('Soal draf tentang pecahan'));
      await tester.pumpAndSettle();
      expect(h.lokasi, '/soal-saya/s1');
      expect(find.text('Ubah soal'), findsOneWidget);
    });

    testWidgets('Soal baru membuka editor baru', (tester) async {
      final h = await _pasang(tester, soal: _contoh());
      await tester.tap(tombolBank('Soal baru').first);
      await tester.pumpAndSettle();
      expect(h.lokasi, '/soal-saya/baru');
      expect(find.text('Soal baru'), findsWidgets);
    });

    testWidgets('program selesai: soal baru dimatikan dan ada penjelasan', (tester) async {
      await _pasang(tester, soal: _contoh(), program: programContoh(nama: 'tampilNama lengkap dan rekaman diturunkan'));
      expect(find.text('Program sudah selesai, jadi soal hanya bisa dilihat.'), findsOneWidget);
      final tombol = tester.widget<ButtonStyleButton>(tombolBank('Soal baru').first);
      expect(tombol.onPressed, isNull);
    });

    testWidgets('tentor tanpa mapel slot: soal baru dimatikan', (tester) async {
      final a = Keanggotaan(uid: uidTentorContoh, programId: idProgramContoh, peran: PeranProgram.tentor, status: StatusPendaftar.diterima, nama: 'Budi Contoh');
      await _pasang(tester, anggota: a, soal: const []);
      expect(find.text('Kamu belum punya mapel di slot mana pun. Hubungi panitia untuk menulis soal.'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(tombolBank('Soal baru').first).onPressed, isNull);
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (l, t) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('daftar ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
          await _pasang(tester, soal: _contoh(), lebar: l, tinggi: t, skala: skala);
          // Telusuri daftar bertahap: soal pertama sampai terakhir.
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Soal saya',
            'Soal baru',
            'Semua (4)',
            'Soal draf tentang pecahan',
            'Soal diajukan tentang aljabar',
            'Soal revisi tentang geometri',
            'Catatan dari panitia',
            'Kunci jawaban keliru, periksa lagi.',
            'Soal disetujui tentang statistika',
          ]));
          expect(find.text('Soal draf tentang pecahan'), findsOneWidget);
        });
        testWidgets('kosong ${l.toInt()}x${t.toInt()} skala $skala tanpa overflow', (tester) async {
          await _pasang(tester, soal: const [], lebar: l, tinggi: t, skala: skala);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Soal saya',
            'Soal baru',
            'Semua (0)',
            'Belum ada soal',
            'Tulis soal pertamamu. Simpan sebagai draf dulu, ajukan kalau sudah siap.',
          ]));
        });
      }
    }
  });
}
