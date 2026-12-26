import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart' show Orang;
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/tema.dart' show Jarak, buatTema;

import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_tentor.dart';
import '../bantu/bantu_telusur.dart';

void main() {
  setUpAll(siapkanLokal);

  const pid = idProgramContoh;

  FakeRepoBimbel repoLengkap({bool duaSlot = true}) {
    final repo = FakeRepoBimbel();
    isiDasbor(repo, duaSlot: duaSlot);
    isiMateriKosong(repo);
    repo.isiMateri(pid, 'A_pk_1', [materiUji(n: 1), materiUji(n: 2, jenis: JenisMateri.berkas)]);
    repo.isiAbsenPertemuan(pid, 'A_pk_1', [absenContoh(), absenContoh(), absenContoh()]);
    repo.isiAbsenPertemuan(pid, 'B_pm_2', const []);
    repo.isiBankSoalSaya(uidTentorContoh, const []);
    return repo;
  }

  group('beranda tentor', () {
    testWidgets('kartu per slot dengan tiga pertemuan: jadwal, materi, rekaman, hadir', (tester) async {
      await pasangBeranda(tester, repo: repoLengkap());
      expect(find.text('Bimbel UTBK Angkatan Contoh'), findsOneWidget);
      expect(find.text('Kelas A · Pengetahuan Kuantitatif'), findsOneWidget);
      expect(find.text('Kelas B · Penalaran Matematika'), findsOneWidget);
      expect(find.text('Fasilitator: Dewi Contoh'), findsNWidgets(2));
      // Tiga fase per slot.
      expect(find.text('Fase 1'), findsNWidgets(2));
      // A_pk_1 sudah mulai: jadwal WIB, dua materi, rekaman, tiga hadir.
      expect(find.textContaining('2 Maret 2027, 09.00 WIB'), findsOneWidget);
      expect(find.text('2 materi'), findsOneWidget);
      expect(find.text('Rekaman sudah ada (youtu.be)'), findsOneWidget);
      expect(find.text('Hadir: 3 peserta'), findsOneWidget);
      // Yang belum dijadwalkan.
      expect(find.text('Belum dijadwalkan'), findsWidgets);
      expect(find.text('Belum ada materi'), findsWidgets);
      expect(find.text('Rekaman belum ada'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('pertemuan yang belum dibuat panitia: tombol kelola materi nonaktif', (tester) async {
      await pasangBeranda(tester, repo: repoLengkap());
      expect(find.text('Pertemuan ini belum disiapkan panitia.'), findsNWidgets(2));
      final tombol = tester.widgetList<FilledButton>(find.widgetWithText(FilledButton, 'Kelola materi')).toList();
      expect(tombol, hasLength(6));
      expect(tombol.where((t) => t.onPressed == null), hasLength(2));
    });

    testWidgets('hadir hanya muncul untuk pertemuan yang sudah mulai', (tester) async {
      await pasangBeranda(tester, repo: repoLengkap(duaSlot: false));
      expect(find.textContaining('Hadir:'), findsOneWidget);
    });

    testWidgets('slot kosong menampilkan penjelasan', (tester) async {
      final repo = FakeRepoBimbel();
      isiDasbor(repo, slot: const []);
      repo.isiBankSoalSaya(uidTentorContoh, const []);
      await pasangBeranda(tester, repo: repo);
      expect(find.text('Belum ada slot untukmu'), findsOneWidget);
      expect(find.text('Soal saya'), findsOneWidget);
    });

    testWidgets('slot milik tentor lain tidak ditampilkan', (tester) async {
      final repo = FakeRepoBimbel();
      isiDasbor(repo, slot: [slotUji(tentor: const [Orang(uid: 'uid-lain', nama: 'Orang Lain')])]);
      repo.isiBankSoalSaya(uidTentorContoh, const []);
      await pasangBeranda(tester, repo: repo);
      expect(find.text('Belum ada slot untukmu'), findsOneWidget);
      expect(find.textContaining('Kelas A'), findsNothing);
    });

    testWidgets('memuat saat slot belum tiba', (tester) async {
      final repo = FakeRepoBimbel();
      repo.isiKeanggotaan(uidTentorContoh, keanggotaanTentorContoh());
      repo.isiProgram(pid, programUji());
      await pasangBeranda(tester, repo: repo);
      expect(find.text('Memuat jadwal mengajarmu'), findsOneWidget);
    });

    testWidgets('pertemuan belum tiba: kartu slot tampil dengan keterangan memuat tanpa animasi', (tester) async {
      final repo = FakeRepoBimbel();
      repo.isiKeanggotaan(uidTentorContoh, keanggotaanTentorContoh());
      repo.isiProgram(pid, programUji());
      repo.isiSlot(pid, [slotUji()]);
      repo.isiBankSoalSaya(uidTentorContoh, const []);
      await pasangBeranda(tester, repo: repo);
      expect(find.text('Kelas A · Pengetahuan Kuantitatif'), findsOneWidget);
      expect(find.text('Jadwal: memuat...'), findsNWidgets(3));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      final tombol = tester.widgetList<FilledButton>(find.widgetWithText(FilledButton, 'Kelola materi'));
      expect(tombol.every((t) => t.onPressed == null), isTrue);
    });

    testWidgets('galat membaca slot: pesan Indonesia dan tombol coba lagi', (tester) async {
      final repo = FakeRepoBimbel();
      repo.isiKeanggotaan(uidTentorContoh, keanggotaanTentorContoh());
      repo.isiProgram(pid, programUji());
      repo.gagal(KunciRepo.slot(pid), FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await pasangBeranda(tester, repo: repo);
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      await sentuh(tester, find.text('Coba lagi'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('galat membaca pertemuan menampilkan pesan', (tester) async {
      final repo = FakeRepoBimbel();
      isiDasbor(repo);
      repo.gagal(KunciRepo.pertemuan(pid), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
      await pasangBeranda(tester, repo: repo);
      expect(find.text('Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.'), findsOneWidget);
    });

    testWidgets('galat membaca materi satu pertemuan tidak merusak kartu', (tester) async {
      final repo = repoLengkap(duaSlot: false);
      repo.gagal(KunciRepo.materi(pid, 'A_pk_2'), FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await pasangBeranda(tester, repo: repo);
      expect(find.text('Materi: tidak bisa dimuat'), findsOneWidget);
    });

    testWidgets('jumlah hadir yang gagal dimuat tidak merusak kartu', (tester) async {
      final repo = repoLengkap(duaSlot: false);
      repo.gagal(KunciRepo.absenPertemuan(pid, 'A_pk_1'), FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await pasangBeranda(tester, repo: repo);
      expect(find.text('Jumlah hadir belum tersedia'), findsOneWidget);
    });

    testWidgets('Soal saya: ringkasan per status dan tautan ke halaman soal', (tester) async {
      final repo = repoLengkap(duaSlot: false);
      repo.isiBankSoalSaya(uidTentorContoh, [soalBankContoh(), soalBankContoh()]);
      final router = await pasangBeranda(tester, repo: repo);
      expect(find.textContaining('draf'), findsWidgets);
      await sentuh(tester, find.text('Buka Soal saya'));
      await tunggu(tester);
      expect(router.state.uri.path, '/soal-saya');
      expect(find.text('Halaman soal saya'), findsOneWidget);
    });

    testWidgets('Soal saya: belum ada soal', (tester) async {
      await pasangBeranda(tester, repo: repoLengkap(duaSlot: false));
      expect(find.textContaining('Kamu belum menulis soal'), findsOneWidget);
    });

    testWidgets('Soal saya: galat ringkasan tidak merusak beranda', (tester) async {
      final repo = repoLengkap(duaSlot: false);
      repo.gagal(KunciRepo.bankSoalSaya(uidTentorContoh), FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
      await pasangBeranda(tester, repo: repo);
      expect(find.text('Ringkasan soal belum bisa dimuat.'), findsOneWidget);
    });

    testWidgets('panduan tentor dari program tampil lewat Konten', (tester) async {
      await pasangBeranda(tester, repo: repoLengkap(duaSlot: false));
      await sentuh(tester, find.text('Panduan tentor'));
      expect(find.textContaining('Panduan tentor.', findRichText: true), findsOneWidget);
    });

    for (final lebar in [390.0, 1366.0]) {
      testWidgets('panduan satu kalimat pendek rata kiri di dalam kartunya, lebar $lebar (a2-53)', (tester) async {
        temaUji = buatTema();
        addTearDown(() => temaUji = null);
        final repo = FakeRepoBimbel();
        final program = programUji(timpa: {'panduan': <String, Object?>{'tentor': 'Unggah materi H-1.'}});
        isiDasbor(repo, program: program);
        isiMateriKosong(repo);
        repo.isiBankSoalSaya(uidTentorContoh, const []);
        await pasangBeranda(tester, repo: repo, konteks: konteksUji(program: program), lebar: lebar);
        await sentuh(tester, find.text('Panduan tentor'));
        await tunggu(tester);
        final teks = find.text('Unggah materi H-1.');
        final kartu = find.ancestor(of: teks, matching: find.byType(Card)).first;
        expect(tester.getTopLeft(teks).dx, tester.getTopLeft(kartu).dx + Jarak.s4);
      });
    }

    testWidgets('panduan kosong menampilkan keterangan', (tester) async {
      final repo = FakeRepoBimbel();
      final program = programUji(timpa: {'panduan': <String, Object?>{'peserta': '', 'tentor': '', 'fasilitator': ''}});
      isiDasbor(repo, program: program);
      isiMateriKosong(repo);
      repo.isiBankSoalSaya(uidTentorContoh, const []);
      await pasangBeranda(tester, repo: repo, konteks: konteksUji(program: program));
      await sentuh(tester, find.text('Panduan tentor'));
      expect(find.text('Panitia belum menulis panduan tentor untuk program ini.'), findsOneWidget);
    });

    testWidgets('Konsultasi Jurusan dibuka: kartu sesudah Soal saya, Buka membawa ke /konsultasi', (tester) async {
      final repo = FakeRepoBimbel();
      final program = programUji(timpa: {'konsultasi': true});
      isiDasbor(repo, program: program);
      isiMateriKosong(repo);
      repo.isiBankSoalSaya(uidTentorContoh, const []);
      final router = await pasangBeranda(tester, repo: repo, konteks: konteksUji(program: program), tinggi: 3000);
      expect(find.text('Konsultasi Jurusan'), findsOneWidget);
      final y = tester.getTopLeft(find.text('Konsultasi Jurusan')).dy;
      expect(y, greaterThan(tester.getTopLeft(find.text('Soal saya')).dy));
      expect(y, lessThan(tester.getTopLeft(find.text('Panduan tentor')).dy));
      await sentuh(tester, find.text('Buka'));
      await tunggu(tester);
      expect(router.state.uri.path, '/konsultasi');
    });

    testWidgets('Konsultasi Jurusan belum dibuka: tanpa kartu', (tester) async {
      await pasangBeranda(tester, repo: repoLengkap(duaSlot: false));
      expect(find.text('Konsultasi Jurusan'), findsNothing);
    });

    testWidgets('penjelasan singkat apa yang bisa dilakukan tentor', (tester) async {
      await pasangBeranda(tester, repo: repoLengkap(duaSlot: false));
      expect(find.text('Yang bisa kamu lakukan sebagai tentor'), findsOneWidget);
      // Terlipat di awal; dibuka dengan ketukan.
      expect(find.textContaining('maksimal 20 MB'), findsNothing);
      await tester.ensureVisible(find.text('Yang bisa kamu lakukan sebagai tentor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yang bisa kamu lakukan sebagai tentor'));
      await tester.pumpAndSettle();
      expect(find.textContaining('maksimal 20 MB'), findsOneWidget);
    });

    testWidgets('program selesai: baca saja', (tester) async {
      final repo = FakeRepoBimbel();
      final program = programSelesaiUji();
      isiDasbor(repo, program: program);
      isiMateriKosong(repo);
      repo.isiMateri(pid, 'A_pk_1', [materiUji(n: 1)]);
      repo.isiAbsenPertemuan(pid, 'A_pk_1', const []);
      repo.isiBankSoalSaya(uidTentorContoh, const []);
      await pasangBeranda(tester, repo: repo, konteks: konteksUji(program: program));
      expect(find.textContaining('Program ini sudah selesai'), findsOneWidget);
      expect(find.text('Kelola materi'), findsNothing);
      expect(find.text('Lihat materi'), findsWidgets);
    });

    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('tanpa overflow ${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          await pasangBeranda(tester, repo: repoLengkap(), lebar: lebar, tinggi: tinggi, skala: skala);
// Telusuri seluruh beranda bertahap: kedua slot dengan semua fasenya, Soal saya, dan penjelasan di paling bawah.
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Beranda tentor',
            'Slot mengajarmu',
            'Kelas A · Pengetahuan Kuantitatif',
            'Fase 1',
            '2 materi',
            'Hadir: 3 peserta',
            'Kelola materi',
            'Fase 3',
            'Kelas B · Penalaran Matematika',
            'Pertemuan ini belum disiapkan panitia.',
            'Buka Soal saya',
            'Panduan tentor',
            'Yang bisa kamu lakukan sebagai tentor',
          ]));
          expect(h.posisiAkhir, h.maksimum);
        });
      }
    }

    testWidgets('keadaan kosong, memuat, dan galat tanpa overflow pada ukuran terkecil dan skala 2', (tester) async {
      final repo = FakeRepoBimbel();
      repo.isiKeanggotaan(uidTentorContoh, keanggotaanTentorContoh());
      repo.isiProgram(pid, programUji());
      repo.gagal(KunciRepo.slot(pid), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
      await pasangBeranda(tester, repo: repo, lebar: 360, tinggi: 640, skala: 2.0);
      final h = await telusuriSemua(tester);
      expect(h.teks, containsAll([
        'Beranda tentor',
        'Slot mengajarmu',
        'Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.',
        'Coba lagi',
        'Soal saya',
        'Memuat ringkasan soalmu...',
        'Panduan tentor',
        'Yang bisa kamu lakukan sebagai tentor',
      ]));
    });
  });

  test('Timestamp dipakai di fixture (jaga impor)', () => expect(Timestamp.fromDate(sekarangUji).toDate().toUtc(), sekarangUji));
  test('StatusBank punya empat nilai', () => expect(StatusBank.values, hasLength(4)));
}
