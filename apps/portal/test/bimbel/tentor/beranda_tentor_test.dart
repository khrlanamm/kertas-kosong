import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart' show GoRouter;
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart' show Orang;
import 'package:portal/data/bimbel/model_bank.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_program.dart' show ProgramBimbel;
import 'package:portal/tema.dart' show Jarak, buatTema;

import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../bersama/bantu_galat.dart' show RepoHitung;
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
      expect(find.text('Selasa, 2 Maret 2027, 09.00 sampai 11.00\u00a0WIB'), findsOneWidget);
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

    group('satu kelas pukul 19.00 sampai 21.00 WIB', () {
      const meetSah = 'https://meet.google.com/abc-defg-hij';
      final mulai = DateTime.utc(2027, 3, 5, 12);
      DateTime jam(int j, [int menit = 0]) => DateTime.utc(2027, 3, 5, j - 7, menit);
      final geser = GeserJadwal(
        mulaiLama: DateTime.utc(2027, 3, 4, 12),
        selesaiLama: DateTime.utc(2027, 3, 4, 14),
        mulaiBaru: mulai,
        selesaiBaru: DateTime.utc(2027, 3, 5, 14),
        alasan: 'Bentrok dengan ujian sekolah.',
        olehPeran: 'fasilitator',
        pada: DateTime.utc(2027, 3, 1),
      );

      /// Beranda pada [sekarang] dengan pertemuan itu di fase 1 dan satu pertemuan minggu depan di fase 2. [meet] null = belum terbaca.
      Future<(FakeRepoBimbel, GoRouter)> pasang(
        WidgetTester tester,
        DateTime sekarang, {
        List<Meet>? meet = const [Meet(id: 'A_pk_1', tautan: meetSah)],
        DateTime? absenSampai,
        ProgramBimbel? program,
        bool digeser = false,
        bool meetGagal = false,
        PembukaPalsu? pembuka,
        FakeRepoBimbel? repoLain,
        double lebar = 390,
        double skala = 1,
      }) async {
        final repo = repoLain ?? FakeRepoBimbel();
        isiDasbor(
          repo,
          program: program,
          pertemuan: [
            pertemuanUji('A', 'pk', 1, mulai: mulai, absenSampai: absenSampai, riwayat: [if (digeser) geser]),
            pertemuanUji('A', 'pk', 2, mulai: DateTime.utc(2027, 3, 12, 12)),
          ],
        );
        isiMateriKosong(repo);
        repo.isiAbsenPertemuan(pid, 'A_pk_1', const []);
        repo.isiBankSoalSaya(uidTentorContoh, const []);
        if (meet != null) repo.isiMeet(pid, meet);
        if (meetGagal) repo.gagal(KunciRepo.meet(pid), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
        final router = await pasangBeranda(
          tester,
          repo: repo,
          konteks: program == null ? null : konteksUji(program: program),
          sekarang: sekarang,
          pembuka: pembuka,
          lebar: lebar,
          skala: skala,
        );
        return (repo, router);
      }

      testWidgets('labelnya mengikuti jam, termasuk Sedang berlangsung (c3-21)', (tester) async {
        for (final (waktu, sampai, label) in <(DateTime, DateTime?, String)>[
          (jam(18, 59), null, 'Terjadwal'),
          (jam(19), null, 'Sedang berlangsung'),
          (jam(20, 59), null, 'Sedang berlangsung'),
          (jam(19, 30), jam(21), 'Absen terbuka'),
          (jam(21), null, 'Selesai'),
        ]) {
          await pasang(tester, waktu, absenSampai: sampai);
          for (final l in ['Sedang berlangsung', 'Absen terbuka', 'Selesai']) {
            expect(find.text(l), l == label ? findsOneWidget : findsNothing, reason: '$waktu $l');
          }
          expect(find.text('Terjadwal'), label == 'Terjadwal' ? findsNWidgets(2) : findsOneWidget, reason: 'pertemuan minggu depan selalu Terjadwal');
        }
      });

      testWidgets('jadwal yang digeser bertanda dengan jadwal semula dan alasannya (r3-23)', (tester) async {
        await pasang(tester, jam(12), digeser: true);
        expect(find.text('Jumat, 5 Maret 2027, 19.00 sampai 21.00\u00a0WIB'), findsOneWidget);
        expect(find.text('Jadwal digeser'), findsOneWidget);
        expect(find.text('Semula Kamis, 4 Maret 2027, 19.00 sampai 21.00\u00a0WIB.'), findsOneWidget);
        expect(find.text('Alasan: Bentrok dengan ujian sekolah.'), findsOneWidget);
        await pasang(tester, jam(12));
        expect(find.text('Jadwal digeser'), findsNothing);
      });

      testWidgets('Lihat detail membuka halaman pertemuannya; tidak ada untuk pertemuan yang belum dibuat (r3-23)', (tester) async {
        final (_, router) = await pasang(tester, jam(12));
        expect(find.text('Lihat detail'), findsNWidgets(2), reason: 'fase 3 belum dibuat panitia');
        await sentuh(tester, find.text('Lihat detail').first);
        await tunggu(tester);
        expect(router.state.uri.path, '/pertemuan/$pid/A_pk_1');
      });

      testWidgets('tombol Meet pada hari mengajar (b1-24)', (tester) async {
        final pembuka = PembukaPalsu();
        await pasang(tester, jam(19, 30), pembuka: pembuka);
        await sentuh(tester, find.text('Buka Google Meet'));
        expect(pembuka.dibuka, [Uri.parse(meetSah)]);

        await pasang(tester, jam(17));
        expect(find.text('Meet aktif pukul 18.45 WIB'), findsOneWidget);
        // Dua puluh empat jam sebelum mulai baru tampil; pertemuan minggu depan dan yang selesai tidak.
        await pasang(tester, mulai.subtract(const Duration(hours: 24)));
        expect(find.textContaining('Meet aktif pukul'), findsOneWidget);
        for (final waktu in [mulai.subtract(const Duration(hours: 24, minutes: 1)), jam(21)]) {
          await pasang(tester, waktu, meet: const []);
          expect(find.textContaining('Meet'), findsNothing, reason: '$waktu');
        }
      });

      testWidgets('tautan yang belum dipasang menyebut siapa yang memasangnya; selama dimuat tidak menuduh', (tester) async {
        const minta = 'Minta fasilitator kelas ini memasangnya.';
        await pasang(tester, jam(18), meet: const []);
        expect(find.text('Tautan Meet belum diisi'), findsOneWidget);
        expect(find.text(minta), findsOneWidget);
        await pasang(tester, jam(18), meet: null);
        expect(find.text('Tautan Meet belum diisi'), findsNothing);
        expect(find.text(minta), findsNothing);
      });

      testWidgets('tautan yang gagal dimuat: satu galat dengan coba lagi, tanpa "belum diisi"', (tester) async {
        final repo = RepoHitung();
        await pasang(tester, jam(18), meet: null, meetGagal: true, repoLain: repo);
        expect(find.text('Tautan Meet belum bisa dimuat.'), findsOneWidget);
        expect(find.text('Tautan Meet belum diisi'), findsNothing);
        expect(find.textContaining('Minta fasilitator'), findsNothing);
        final awal = repo.hitung(KunciRepo.meet(pid));
        await sentuh(tester, find.text('Coba lagi'));
        await tunggu(tester);
        expect(repo.hitung(KunciRepo.meet(pid)), awal + 1, reason: 'Coba lagi membuka langganan baru ke sumber');
        repo.isiMeet(pid, const [Meet(id: 'A_pk_1', tautan: meetSah)]);
        await tunggu(tester);
        expect(find.text('Tautan Meet belum bisa dimuat.'), findsNothing);
        expect(find.text('Meet aktif pukul 18.45 WIB'), findsOneWidget);
      });

      testWidgets('program selesai: Meet tidak dibaca dan tidak ditawarkan', (tester) async {
        final repo = RepoHitung();
        await pasang(tester, jam(19, 30), program: programSelesaiUji(), meet: null, meetGagal: true, absenSampai: jam(21), repoLain: repo);
        expect(find.textContaining('Meet'), findsNothing);
        expect(repo.hitung(KunciRepo.meet(pid)), 0, reason: 'rules menolaknya untuk anggota');
        expect(find.text('Absen terbuka'), findsNothing, reason: 'server menolak absen di program yang sudah berakhir');
        expect(find.text('Lihat detail'), findsNWidgets(2));
      });

      testWidgets('360 px dengan teks dua kali: tanda geser, Meet, dan kedua tombolnya muat', (tester) async {
        for (final meet in [null, const <Meet>[]]) {
          await pasang(tester, jam(19, 30), digeser: true, meet: meet ?? const [Meet(id: 'A_pk_1', tautan: meetSah)], lebar: 360, skala: 2);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll(['Jadwal digeser', 'Kelola materi', 'Lihat detail', meet == null ? 'Buka Google Meet' : 'Minta fasilitator kelas ini memasangnya.']));
          expect(tester.takeException(), isNull);
        }
      });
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

    for (final (keadaan, isi, teks) in <(String, void Function(FakeRepoBimbel), List<String>)>[
      ('kosong', (r) => r.isiSlot(pid, []), ['Belum ada slot untukmu']),
      ('memuat', (r) {}, ['Memuat jadwal mengajarmu']),
      (
        'galat',
        (r) => r.gagal(KunciRepo.slot(pid), FirebaseException(plugin: 'cloud_firestore', code: 'unavailable')),
        ['Server tidak dapat dihubungi. Periksa koneksi lalu coba lagi.', 'Coba lagi'],
      ),
    ]) {
      testWidgets('keadaan $keadaan tanpa overflow pada ukuran terkecil dan skala 2', (tester) async {
        final repo = FakeRepoBimbel();
        repo.isiKeanggotaan(uidTentorContoh, keanggotaanTentorContoh());
        repo.isiProgram(pid, programUji());
        isi(repo);
        await pasangBeranda(tester, repo: repo, lebar: 360, tinggi: 640, skala: 2.0, tunggu: keadaan != 'memuat');
        await tester.pump(const Duration(milliseconds: 200));
        final h = await telusuriSemua(tester);
        expect(h.teks, containsAll([
          'Beranda tentor',
          'Slot mengajarmu',
          ...teks,
          'Soal saya',
          'Memuat ringkasan soalmu...',
          'Panduan tentor',
          'Yang bisa kamu lakukan sebagai tentor',
        ]));
      });
    }
  });

  test('Timestamp dipakai di fixture (jaga impor)', () => expect(Timestamp.fromDate(sekarangUji).toDate().toUtc(), sekarangUji));
  test('StatusBank punya empat nilai', () => expect(StatusBank.values, hasLength(4)));
}
