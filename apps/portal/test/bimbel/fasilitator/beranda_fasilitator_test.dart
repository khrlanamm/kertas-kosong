import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_kelas.dart' show Meet, Pertemuan;
import 'package:portal/data/bimbel/model_presensi.dart' show StatusAbstrak;
import 'package:portal/data/bimbel/model_program.dart' show ProgramBimbel;
import 'package:portal/halaman/bimbel/fasilitator/beranda_fasilitator.dart' show urutPertemuanBeranda;
import 'package:portal/halaman/bimbel/fasilitator/halaman_qr_absen.dart';
import 'package:portal/halaman/bimbel/konsultasi/kartu_konsultasi.dart';
import 'package:portal/layanan/batas_tulis.dart' show GalatTertunda;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/tema.dart' show Jarak, buatTema;
import 'package:portal/util/waktu.dart' show dariWib;
import 'package:portal/widget/bimbel/kode_qr.dart';

import '../bantu/fake_repo_bimbel.dart' show KunciRepo;
import '../bantu/fixture_bimbel.dart';
import 'bantu_fasilitator.dart';
import '../bantu/bantu_telusur.dart';

const String _meetSah = 'https://meet.google.com/abc-defg-hij';

/// Fasilitator mapel pu di kelas A dan B; tiga fase; hanya pertemuan pu yang miliknya.
LingkunganUji _dasar({List<Meet> meet = const [], DateTime? sekarang}) {
  final env = LingkunganUji(sekarang: sekarang);
  env.isiDasar(
    pertemuan: [
      buatPertemuan(),
      buatPertemuan(kelas: 'B', mulai: mulaiUji, selesai: selesaiUji),
      buatPertemuan(mapel: 'pk'),
      buatPertemuan(fase: 2, mulai: DateTime.utc(2027, 3, 15, 1), selesai: DateTime.utc(2027, 3, 15, 3)),
    ],
  );
  env.repo.isiMeet(idProgramContoh, meet);
  for (final id in ['A_pu_1', 'B_pu_1', 'A_pu_2']) {
    env.isiPertemuanSaya(id);
  }
  return env;
}

void main() {
  setUpAll(() async {
    await siapkanLokal();
    await muatFontPortal();
  });

  group('kartu pertemuan', () {
    testWidgets('hanya pertemuan slot sendiri pada fase berjalan', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda');
      expect(find.text('Beranda fasilitator'), findsOneWidget);
      expect(find.text('Kamu memegang Penalaran Umum di kelas A dan B.'), findsOneWidget);
      expect(find.text('Penalaran Umum, kelas A'), findsOneWidget);
      expect(find.text('Penalaran Umum, kelas B'), findsOneWidget);
      // Mapel lain dan fase lain tidak tampil.
      expect(find.textContaining('Pengetahuan Kuantitatif'), findsNothing);
      expect(find.textContaining('Fase 2 · '), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Buka layar QR'), findsNWidgets(2));
      expect(find.widgetWithText(OutlinedButton, 'Detail'), findsNWidgets(2));
    });

    testWidgets('pertemuan urut menurut waktu mulai, bukan kelas atau mapel', (tester) async {
      final env = LingkunganUji();
      env.isiDasar(
        pertemuan: [
          buatPertemuan(mulai: mulaiUji.add(const Duration(days: 2)), selesai: selesaiUji.add(const Duration(days: 2))),
          buatPertemuan(kelas: 'B', mulai: mulaiUji, selesai: selesaiUji),
        ],
      );
      for (final id in ['A_pu_1', 'B_pu_1']) {
        env.isiPertemuanSaya(id);
      }
      await env.pasang(tester, lokasi: '/beranda');
      final atasB = tester.getTopLeft(find.text('Penalaran Umum, kelas B')).dy;
      final atasA = tester.getTopLeft(find.text('Penalaran Umum, kelas A')).dy;
      expect(atasB, lessThan(atasA), reason: 'kelas B lebih dulu mulai');
    });

    testWidgets('pilih fase lain menampilkan pertemuannya', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.widgetWithText(ChoiceChip, 'Fase 2'));
      expect(find.text('Penalaran Umum, kelas A'), findsOneWidget);
      expect(find.text('Penalaran Umum, kelas B'), findsNothing);
      expect(find.textContaining('Fase 2 · '), findsOneWidget);
    });

    testWidgets('daftar periksa: jadwal, Meet, rekaman, absen, bonus, abstrak', (tester) async {
      final env = _dasar(meet: [const Meet(id: 'A_pu_1', tautan: _meetSah)]);
      env.repo.isiPertemuan(idProgramContoh, [
        buatPertemuan(absenDibuka: true, absenSampai: selesaiUji, bukaKe: 1, linkRekaman: 'https://youtu.be/abc123'),
        buatPertemuan(kelas: 'B'),
      ]);
      env.isiPertemuanSaya(
        'A_pu_1',
        absen: [buatAbsen('uid-peserta-1', bonus: 2), buatAbsen('uid-peserta-2'), buatAbsen('uid-peserta-3', bonus: 0)],
        abstrak: [buatAbstrak('uid-peserta-4'), buatAbstrak('uid-peserta-5', status: StatusAbstrak.diterima)],
      );
      await env.pasang(tester, lokasi: '/beranda', lebar: 1280, tinggi: 800);

      expect(find.textContaining('Senin, 1 Maret 2027, 08.00 sampai 10.00\u00a0WIB'), findsWidgets);
      expect(find.text('Absen terbuka'), findsOneWidget);
      expect(find.textContaining('Sudah dipasang (meet.google.com)'), findsOneWidget);
      expect(find.textContaining('Sudah dipasang (youtu.be)'), findsOneWidget);
      expect(find.textContaining('Terbuka, 3 hadir'), findsOneWidget);
      expect(find.textContaining('1 dari 3 peserta hadir sudah diberi bonus'), findsOneWidget);
      expect(find.textContaining('1 abstrak menunggu tinjauan'), findsOneWidget);
      // Kartu kelas B: belum ada apa-apa.
      expect(find.textContaining('Belum dipasang'), findsOneWidget);
      expect(find.textContaining('Tertutup, 0 hadir'), findsOneWidget);
      expect(find.textContaining('Belum ada peserta hadir'), findsOneWidget);
      expect(find.textContaining('Tidak ada yang menunggu'), findsOneWidget);
      expect(find.text('Pasang Meet'), findsOneWidget);
      expect(find.text('Ubah Meet'), findsOneWidget);
      expect(find.text('Ubah rekaman'), findsOneWidget);
      expect(find.text('Pasang rekaman'), findsOneWidget);
    });

    testWidgets('abstrak milik peserta yang sudah tercatat hadir tidak dihitung menunggu (b1-15)', (tester) async {
      final env = _dasar();
      env.isiPertemuanSaya(
        'A_pu_1',
        absen: [buatAbsen('uid-peserta-1'), buatAbsen('uid-peserta-2')],
        abstrak: [buatAbstrak('uid-peserta-1')],
      );
      await env.pasang(tester, lokasi: '/beranda');
      expect(find.textContaining('abstrak menunggu tinjauan'), findsNothing);
      expect(find.textContaining('Tidak ada yang menunggu'), findsNWidgets(2));
    });

    testWidgets('pertemuan belum berjadwal', (tester) async {
      final env = _dasar();
      env.repo.isiPertemuan(idProgramContoh, [buatPertemuan(jadwal: false)]);
      await env.pasang(tester, lokasi: '/beranda');
      expect(find.text('Jadwal belum diatur panitia'), findsOneWidget);
      expect(find.text('Belum dijadwalkan'), findsOneWidget);
    });

    testWidgets('panduan fasilitator program', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda');
      expect(find.text('Panduan fasilitator'), findsOneWidget);
      await ketuk(tester, find.text('Panduan fasilitator'));
      expect(find.textContaining('Panduan fasilitator.'), findsOneWidget);
    });

    for (final lebar in [390.0, 1366.0]) {
      testWidgets('panduan satu kalimat pendek rata kiri di dalam kartunya, lebar $lebar (a2-53)', (tester) async {
        temaUji = buatTema();
        addTearDown(() => temaUji = null);
        final contoh = kasusSah('program').first;
        final env = LingkunganUji();
        env.isiDasar(program: ProgramBimbel.dariMap(contoh.id, {...contoh.data, 'panduan': {'fasilitator': 'Pasang Meet sebelum kelas.'}}));
        await env.pasang(tester, lokasi: '/beranda', lebar: lebar);
        await ketuk(tester, find.text('Panduan fasilitator'));
        final teks = find.text('Pasang Meet sebelum kelas.');
        final kartu = find.ancestor(of: teks, matching: find.byType(Card)).first;
        expect(tester.getTopLeft(teks).dx, tester.getTopLeft(kartu).dx + Jarak.s4);
      });
    }

    testWidgets('Konsultasi Jurusan dibuka: kartu di akhir halaman', (tester) async {
      final env = LingkunganUji();
      final kasus = kasusSah('program').first;
      env.isiDasar(program: ProgramBimbel.dariMap(kasus.id, {...kasus.data, 'konsultasi': true}));
      env.isiPertemuanSaya('A_pu_1');
      await env.pasang(tester, lokasi: '/beranda', tinggi: 3000);
      expect(find.byType(KartuKonsultasi), findsOneWidget);
      expect(find.text('Konsultasi Jurusan'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Konsultasi Jurusan')).dy, greaterThan(tester.getTopLeft(find.text('Penalaran Umum, kelas A')).dy));
    });

    testWidgets('Konsultasi Jurusan dibuka, belum ada pertemuan: kartu tetap tampil', (tester) async {
      final env = LingkunganUji();
      final kasus = kasusSah('program').first;
      env.isiDasar(program: ProgramBimbel.dariMap(kasus.id, {...kasus.data, 'konsultasi': true}), pertemuan: const []);
      await env.pasang(tester, lokasi: '/beranda', tinggi: 3000);
      expect(find.text('Belum ada pertemuan'), findsOneWidget);
      expect(find.byType(KartuKonsultasi), findsOneWidget);
    });

    testWidgets('Konsultasi Jurusan belum dibuka: tanpa kartu', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda', tinggi: 3000);
      expect(find.byType(KartuKonsultasi), findsNothing);
    });

    testWidgets('belum ditempatkan di slot', (tester) async {
      final env = _dasar();
      env.repo.isiSlot(idProgramContoh, [buatSlot(fasilitator: ['uid-lain'])]);
      await env.pasang(tester, lokasi: '/beranda');
      expect(find.text('Kamu belum ditempatkan di kelas'), findsOneWidget);
      expect(find.text('Buka layar QR'), findsNothing);
    });

    testWidgets('slot ada tetapi pertemuan belum dibuat', (tester) async {
      final env = _dasar();
      env.repo.isiPertemuan(idProgramContoh, const []);
      await env.pasang(tester, lokasi: '/beranda');
      expect(find.text('Belum ada pertemuan'), findsOneWidget);
    });

    testWidgets('galat memuat pertemuan dengan coba lagi', (tester) async {
      final env = _dasar();
      env.repo.gagal(KunciRepo.pertemuan(idProgramContoh), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      await env.pasang(tester, lokasi: '/beranda');
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('memuat', (tester) async {
      final env = LingkunganUji();
      env.repo.isiProgram(idProgramContoh, programContoh());
      env.repo.isiKeanggotaan(uidFasilitatorContoh, keanggotaanFasilitator());
      await env.pasang(tester, lokasi: '/beranda', tunggu: false);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(CircularProgressIndicator).evaluate().isNotEmpty || find.text('Memuat konteks').evaluate().isNotEmpty, isTrue);
    });

    testWidgets('galat tautan Meet tidak membuat kartu menyesatkan', (tester) async {
      final env = _dasar();
      env.repo.gagal(KunciRepo.meet(idProgramContoh), const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
      await env.pasang(tester, lokasi: '/beranda');
      expect(find.textContaining('Tautan Meet belum bisa dimuat'), findsOneWidget);
    });

    testWidgets('program selesai: hanya dibaca', (tester) async {
      final env = _dasar(sekarang: DateTime.utc(2027, 6, 1, 5));
      await env.pasang(tester, lokasi: '/beranda');
      expect(find.textContaining('Program ini sudah selesai'), findsOneWidget);
      expect(find.text('Pasang Meet'), findsNothing);
      expect(find.text('Pasang rekaman'), findsNothing);
      // Layar yang sama dengan tombol di halaman pertemuan: absennya tidak bisa dibuka lagi (A9-t02).
      expect(find.text('Buka layar QR'), findsNothing);
      await ketuk(tester, find.widgetWithText(OutlinedButton, 'Lihat daftar hadir').first);
      expect(find.byType(HalamanQrAbsen), findsOneWidget);
    });

    testWidgets('program selesai: tautan Meet yang sudah dihapus otomatis tidak ditulis "Belum dipasang" (A-219)', (tester) async {
      final env = _dasar(sekarang: DateTime.utc(2027, 6, 1, 5));
      await env.pasang(tester, lokasi: '/beranda');
      expect(find.text('Penalaran Umum, kelas A'), findsOneWidget);
      expect(find.textContaining('Rekaman: '), findsOneWidget);
      expect(find.textContaining('Tautan Meet'), findsNothing);
      expect(find.textContaining('Belum dipasang'), findsNothing);
    });

    testWidgets('program selesai: galat memuat tautan Meet tidak ditampilkan, karena barisnya tidak ada', (tester) async {
      final env = _dasar(sekarang: DateTime.utc(2027, 6, 1, 5));
      env.repo.gagal(KunciRepo.meet(idProgramContoh), const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
      await env.pasang(tester, lokasi: '/beranda');
      expect(find.textContaining('Program ini sudah selesai'), findsOneWidget);
      expect(find.textContaining('Tautan Meet'), findsNothing);
    });

    testWidgets('tombol membuka layar QR dan detail', (tester) async {
      final env = _dasar();
      env.programKode(absenSampai: selesaiUji);
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.widgetWithText(OutlinedButton, 'Detail').first);
      expect(find.text('Detail palsu A_pu_1'), findsOneWidget);
      env.router.pop();
      await tester.pumpAndSettle();
      await ketuk(tester, find.widgetWithText(FilledButton, 'Buka layar QR').first);
      expect(find.byType(HalamanQrAbsen), findsOneWidget);
      expect(find.text('Absen belum dibuka'), findsOneWidget);
      expect(find.byType(KodeQr), findsNothing);
    });
  });

  group('ubah Meet', () {
    testWidgets('tautan sah disimpan dengan argumen yang benar', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Pasang Meet').first);
      expect(find.textContaining('Tautan Meet: Penalaran Umum, kelas A'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Tautan Meet'), ' $_meetSah ');
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(env.penulis.meet, hasLength(1));
      final m = env.penulis.meet.single;
      expect(m.programId, idProgramContoh);
      expect(m.pertemuanId, 'A_pu_1');
      expect(m.uid, uidFasilitatorContoh);
      expect(m.tautan.trim(), _meetSah);
      expect(find.text('Tautan Meet disimpan.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('360 px dengan teks dua kali: kedua pilihan rapat terbaca utuh di bawah kolom', (tester) async {
      temaUji = buatTema();
      addTearDown(() => temaUji = null);
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda', lebar: 360, tinggi: 740, skala: 2);
      await ketuk(tester, find.text('Pasang Meet').first);
      expect(paragraf(tester, find.textContaining('atau Zoom (zoom.us)')).didExceedMaxLines, isFalse);
    });

    testWidgets('tautan yang sudah ada terisi di kolom', (tester) async {
      final env = _dasar(meet: [const Meet(id: 'A_pu_1', tautan: _meetSah)]);
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Ubah Meet').first);
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Tautan Meet')).controller!.text, _meetSah);
    });

    testWidgets('tautan tidak valid: pesan jelas menyebut host dan tanpa panggilan', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Pasang Meet').first);
      for (final salah in ['https://example.com/rapat', 'https://meet.google.com.evil.example/x', 'https://evilzoom.us/j/1', 'https://meet.google.com@evil.example']) {
        await tester.enterText(find.widgetWithText(TextField, 'Tautan Meet'), salah);
        await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Google Meet (meet.google.com) atau Zoom (zoom.us)'), findsOneWidget, reason: salah);
      }
      expect(env.penulis.meet, isEmpty);
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    // Kolom satu baris di browser menerima tempelan berbaris-baris dengan spasi sebagai ganti barisnya.
    for (final (nama, tempel) in [
      ('tanpa https', 'meet.google.com/abc-defg-hij'),
      ('http', 'http://meet.google.com/abc-defg-hij'),
      ('huruf besar', 'Https://Meet.google.com/abc-defg-hij'),
      ('undangan Kalender', 'Untuk bergabung ke rapat video, klik link ini: $_meetSah Atau panggil: (US) +1 234-567-8901 PIN: 123 456 789#'),
    ]) {
      testWidgets('tempelan $nama dirapikan lalu disimpan (b1-05)', (tester) async {
        final env = _dasar();
        env.penulis.tahan = Completer<void>();
        await env.pasang(tester, lokasi: '/beranda');
        await ketuk(tester, find.text('Pasang Meet').first);
        await tester.enterText(find.widgetWithText(TextField, 'Tautan Meet'), tempel);
        await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
        await tester.pump();
        expect(env.penulis.meet.single.tautan, _meetSah);
        expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Tautan Meet')).controller!.text, _meetSah, reason: 'yang tampil sama dengan yang disimpan');
        env.penulis.tahan!.complete();
        await tester.pumpAndSettle();
        expect(find.text('Tautan Meet disimpan.'), findsOneWidget);
      });
    }

    testWidgets('sesudah ditolak, tempelan yang bisa dirapikan tidak lagi ditandai salah (b1-05)', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Pasang Meet').first);
      final kolom = find.widgetWithText(TextField, 'Tautan Meet');
      await tester.enterText(kolom, 'https://example.com');
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(kolom).decoration!.errorText, isNotNull);
      await tester.enterText(kolom, 'meet.google.com/abc-defg-hij');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(kolom).decoration!.errorText, isNull);
    });

    testWidgets('tautan tanpa kode ruang ditolak dengan contoh (b1-03)', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Pasang Meet').first);
      for (final salah in ['https://meet.google.com', 'Weekly: https://us05web.zoom.us/meeting/tZ0contoh/ics?icsToken=98contoh']) {
        await tester.enterText(find.widgetWithText(TextField, 'Tautan Meet'), salah);
        await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Tautan ini belum memuat kode ruangnya.'), findsOneWidget, reason: salah);
      }
      expect(env.penulis.meet, isEmpty);
    });

    testWidgets('undangan Zoom berulang: yang disimpan tautan ruangnya, bukan berkas kalendernya (A10-t01)', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Pasang Meet').first);
      await tester.enterText(
        find.widgetWithText(TextField, 'Tautan Meet'),
        'Weekly: https://us05web.zoom.us/meeting/tZ0contoh/ics?icsToken=98contoh  Join Zoom Meeting '
        'https://us05web.zoom.us/j/12345678901?pwd=AbC123.1  Meeting ID: 123 4567 8901 Passcode: rahasia',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(env.penulis.meet.single.tautan, 'https://us05web.zoom.us/j/12345678901?pwd=AbC123.1');
    });

    testWidgets('undangan Zoom dengan kode sandi di luar tautannya tidak disimpan diam-diam (A10-t03)', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda', lebar: 360, tinggi: 740, skala: 2);
      await ketuk(tester, find.text('Pasang Meet').first);
      final kolom = find.widgetWithText(TextField, 'Tautan Meet');
      await tester.enterText(kolom, 'Join Zoom Meeting https://us05web.zoom.us/j/12345678901 Meeting ID: 123 4567 8901 Passcode: rahasia');
      await ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      final galat = find.textContaining('Kode sandi di undangan ini tidak ikut di tautannya');
      expect(galat, findsOneWidget);
      expect(paragraf(tester, galat).didExceedMaxLines, isFalse);
      expect(env.penulis.meet, isEmpty);
      await tester.enterText(kolom, 'https://us05web.zoom.us/j/12345678901');
      await ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(env.penulis.meet.single.tautan, 'https://us05web.zoom.us/j/12345678901');
    });

    group('hapus tautan (b1-04)', () {
      String isi(WidgetTester tester) => tester.widget<TextField>(find.widgetWithText(TextField, 'Tautan Meet')).controller!.text;

      Future<LingkunganUji> buka(WidgetTester tester) async {
        final env = _dasar(meet: [const Meet(id: 'A_pu_1', tautan: _meetSah)]);
        await env.pasang(tester, lokasi: '/beranda');
        await ketuk(tester, find.text('Ubah Meet'));
        await ketuk(tester, find.widgetWithText(TextButton, 'Hapus tautan'));
        expect(find.text('Hapus tautan Meet?'), findsOneWidget);
        return env;
      }

      testWidgets('tidak ditawarkan saat memasang pertama kali', (tester) async {
        final env = _dasar();
        await env.pasang(tester, lokasi: '/beranda');
        await ketuk(tester, find.text('Pasang Meet').first);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Hapus tautan'), findsNothing);
      });

      testWidgets('Batal di pertanyaannya tidak menghapus apa pun', (tester) async {
        final env = await buka(tester);
        await ketuk(tester, find.widgetWithText(TextButton, 'Batal').last);
        expect(env.penulis.hapus, isEmpty);
        expect(isi(tester), _meetSah, reason: 'dialognya masih terbuka');
      });

      testWidgets('Hapus menghapus sekali, lalu kartunya kembali belum dipasang', (tester) async {
        final env = await buka(tester);
        await ketuk(tester, find.widgetWithText(FilledButton, 'Hapus'));
        expect(env.penulis.hapus, [(programId: idProgramContoh, pertemuanId: 'A_pu_1')]);
        expect(env.penulis.meet, isEmpty);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Tautan Meet dihapus.'), findsOneWidget);
        env.repo.isiMeet(idProgramContoh, const []);
        await tester.pumpAndSettle();
        expect(find.textContaining('Belum dipasang'), findsNWidgets(2));
      });

      testWidgets('ditolak server: pesannya di dialog, tautannya masih ada', (tester) async {
        final env = await buka(tester);
        env.penulis.galat = const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
        await ketuk(tester, find.widgetWithText(FilledButton, 'Hapus'));
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
        expect(isi(tester), _meetSah);
      });
    });

    group('koneksi terputus saat menyimpan (c4-05)', () {
      Future<Completer<void>> simpan(WidgetTester tester, LingkunganUji env) async {
        final server = Completer<void>();
        env.penulis.galat = GalatTertunda(server.future);
        await env.pasang(tester, lokasi: '/beranda');
        await ketuk(tester, find.text('Pasang Meet').first);
        await tester.enterText(find.widgetWithText(TextField, 'Tautan Meet'), _meetSah);
        await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
        await tester.pump(const Duration(seconds: 1));
        return server;
      }

      testWidgets('spanduknya menetap dan tombolnya hanya Tutup; dialog menutup sendiri begitu tersimpan', (tester) async {
        final env = _dasar();
        final server = await simpan(tester, env);
        for (final detik in [0, 20]) {
          await tester.pump(Duration(seconds: detik));
          expect(find.textContaining('terkirim sendiri begitu tersambung lagi. Jangan tutup tab ini.'), findsOneWidget);
          expect(find.widgetWithText(FilledButton, 'Simpan'), findsNothing);
          expect(find.text('Batal'), findsNothing);
          expect(find.widgetWithText(TextButton, 'Tutup'), findsOneWidget);
        }
        server.complete();
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Tautan Meet disimpan.'), findsOneWidget);
        expect(env.penulis.meet, hasLength(1));
      });

      testWidgets('akhirnya ditolak: pesan Indonesia dan Simpan menyala lagi', (tester) async {
        final server = await simpan(tester, _dasar());
        server.completeError(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));
        await tester.pumpAndSettle();
        expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
        expect(find.textContaining('terkirim sendiri'), findsNothing);
        expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Simpan')).onPressed, isNotNull);
        expect(find.text('Batal'), findsOneWidget);
      });

      testWidgets('Tutup menutup dialognya tanpa mengaku tersimpan', (tester) async {
        final env = _dasar();
        final server = await simpan(tester, env);
        await tester.tap(find.widgetWithText(TextButton, 'Tutup'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Tautan Meet disimpan.'), findsNothing);
        server.complete();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('kosong ditolak', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Pasang Meet').first);
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Tautan Meet belum diisi.'), findsOneWidget);
      expect(env.penulis.meet, isEmpty);
    });

    testWidgets('galat server ditampilkan dan dialog tetap terbuka', (tester) async {
      final env = _dasar();
      env.penulis.galat = const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.');
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Pasang Meet').first);
      await tester.enterText(find.widgetWithText(TextField, 'Tautan Meet'), _meetSah);
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Simpan')).onPressed, isNotNull);
    });

    testWidgets('tombol dinonaktifkan selama proses', (tester) async {
      final env = _dasar();
      env.penulis.tahan = Completer<void>();
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Pasang Meet').first);
      await tester.enterText(find.widgetWithText(TextField, 'Tautan Meet'), _meetSah);
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pump();
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Batal')).onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      env.penulis.tahan!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('batal tidak menyimpan', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Pasang Meet').first);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(env.penulis.meet, isEmpty);
    });
  });

  group('ubah rekaman dan catatan', () {
    testWidgets('simpan tautan rekaman dan catatan', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Pasang rekaman').first);
      await tester.enterText(find.widgetWithText(TextField, 'Tautan rekaman'), 'https://youtu.be/abc123');
      await tester.enterText(find.widgetWithText(TextField, 'Catatan pertemuan'), 'Bahan: bab 1 sampai 3.');
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(env.penulis.rekaman, hasLength(1));
      final r = env.penulis.rekaman.single;
      expect(r.programId, idProgramContoh);
      expect(r.pertemuanId, 'A_pu_1');
      expect(r.uid, uidFasilitatorContoh);
      expect(r.linkRekaman, 'https://youtu.be/abc123');
      expect(r.catatan, 'Bahan: bab 1 sampai 3.');
      expect(find.text('Rekaman dan catatan disimpan.'), findsOneWidget);
    });

    testWidgets('tulisan yang belum disimpan tidak dibuang tanpa bertanya, lewat Batal maupun tombol mundur (A-194)', (tester) async {
      final env = _dasar();
      env.repo.isiPertemuan(idProgramContoh, [buatPertemuan(linkRekaman: 'https://youtu.be/abc123', catatan: 'Lama')]);
      await env.pasang(tester, lokasi: '/beranda');
      final tanya = find.text('Buang perubahan?');
      final catatan = find.widgetWithText(TextField, 'Catatan pertemuan');
      Finder batal() => find.widgetWithText(TextButton, 'Batal').last;

      // Isian yang sama dengan yang tersimpan (spasi di ujung diabaikan) tidak ditanyakan.
      await ketuk(tester, find.text('Ubah rekaman').first);
      await isiTeks(tester, catatan, 'Bab 1');
      await isiTeks(tester, catatan, 'Lama ');
      await ketuk(tester, batal());
      expect(tanya, findsNothing);
      expect(find.byType(AlertDialog), findsNothing);

      await ketuk(tester, find.text('Ubah rekaman').first);
      await isiTeks(tester, catatan, 'Bahas bab 1 sampai 3.');
      await ketuk(tester, batal());
      expect(tanya, findsOneWidget);
      expect(find.text('Isian yang belum disimpan akan hilang.'), findsOneWidget);
      await ketuk(tester, batal());
      expect(find.text('Bahas bab 1 sampai 3.'), findsOneWidget, reason: 'tulisannya tetap ada');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tanya, findsOneWidget);
      await ketuk(tester, find.widgetWithText(FilledButton, 'Buang'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(env.penulis.rekaman, isEmpty);
      expect(find.text('Rekaman dan catatan disimpan.'), findsNothing);

      // Hanya tautannya yang diubah.
      await ketuk(tester, find.text('Ubah rekaman').first);
      await isiTeks(tester, find.widgetWithText(TextField, 'Tautan rekaman'), 'https://youtu.be/baru');
      await ketuk(tester, batal());
      expect(tanya, findsOneWidget);
    });

    testWidgets('tautan Meet ditolak sebagai rekaman', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Pasang rekaman').first);
      await tester.enterText(find.widgetWithText(TextField, 'Tautan rekaman'), _meetSah);
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Itu tautan rapat, bukan rekaman'), findsOneWidget);
      expect(env.penulis.rekaman, isEmpty);
    });

    testWidgets('host lain ditolak dengan pesan host rekaman', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Pasang rekaman').first);
      await tester.enterText(find.widgetWithText(TextField, 'Tautan rekaman'), 'https://example.com/video');
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Google Drive, YouTube, atau rekaman Zoom'), findsWidgets);
      expect(env.penulis.rekaman, isEmpty);
    });

    testWidgets('catatan memuat tautan rapat ditolak', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Pasang rekaman').first);
      await tester.enterText(find.widgetWithText(TextField, 'Catatan pertemuan'), 'Gabung lewat meet.google.com/abc-defg-hij');
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Catatan tidak boleh memuat tautan rapat'), findsOneWidget);
      expect(env.penulis.rekaman, isEmpty);
    });

    testWidgets('tautan kosong boleh (menghapus rekaman)', (tester) async {
      final env = _dasar();
      env.repo.isiPertemuan(idProgramContoh, [buatPertemuan(linkRekaman: 'https://youtu.be/abc123', catatan: 'Lama')]);
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Ubah rekaman').first);
      expect(find.widgetWithText(TextField, 'https://youtu.be/abc123'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'https://youtu.be/abc123'), '');
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(env.penulis.rekaman.single.linkRekaman, '');
      expect(env.penulis.rekaman.single.catatan, isNull, reason: 'catatannya tidak disentuh');
    });

    group('hanya kolom yang diubah yang dikirim (r3-21)', () {
      Future<LingkunganUji> buka(WidgetTester tester, {String rekaman = 'https://youtu.be/abc123'}) async {
        final env = _dasar();
        env.repo.isiPertemuan(idProgramContoh, [buatPertemuan(linkRekaman: rekaman, catatan: 'Lama')]);
        await env.pasang(tester, lokasi: '/beranda');
        await ketuk(tester, find.text(rekaman.isEmpty ? 'Pasang rekaman' : 'Ubah rekaman'));
        return env;
      }

      testWidgets('menulis catatan tidak menyentuh rekaman yang baru dipasang orang lain', (tester) async {
        final env = await buka(tester, rekaman: '');
        env.repo.isiPertemuan(idProgramContoh, [buatPertemuan(linkRekaman: 'https://youtu.be/dariorang', catatan: 'Lama')]);
        await tester.pumpAndSettle();
        await isiTeks(tester, find.widgetWithText(TextField, 'Catatan pertemuan'), 'Bab 2');
        await ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
        expect(env.penulis.rekaman.single.catatan, 'Bab 2');
        expect(env.penulis.rekaman.single.linkRekaman, isNull);
        expect(find.text('Rekaman dan catatan disimpan.'), findsOneWidget);
      });

      testWidgets('tanpa perubahan, dialog tertutup tanpa menulis', (tester) async {
        final env = await buka(tester);
        await isiTeks(tester, find.widgetWithText(TextField, 'Catatan pertemuan'), 'Lama ');
        await ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
        expect(find.byType(AlertDialog), findsNothing);
        expect(env.penulis.rekaman, isEmpty);
        expect(find.text('Rekaman dan catatan disimpan.'), findsNothing);
      });

      testWidgets('tautan lama tanpa berkas tidak menghalangi catatan disimpan (b1-03)', (tester) async {
        final env = await buka(tester, rekaman: 'https://drive.google.com');
        await isiTeks(tester, find.widgetWithText(TextField, 'Catatan pertemuan'), 'Bab 2');
        await ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
        expect(env.penulis.rekaman.single.catatan, 'Bab 2');
      });
    });

    testWidgets('alamat YouTube dari browser ponsel disimpan sebagai www.youtube.com; Drive tanpa berkas ditolak (b1-13, b1-03)', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Pasang rekaman').first);
      final kolom = find.widgetWithText(TextField, 'Tautan rekaman');
      await tester.enterText(kolom, 'https://drive.google.com');
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Tautan ini belum menuju satu rekaman.'), findsOneWidget);
      expect(env.penulis.rekaman, isEmpty);
      await tester.enterText(kolom, 'https://m.youtube.com/watch?v=abc&t=10s');
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(env.penulis.rekaman.single.linkRekaman, 'https://www.youtube.com/watch?v=abc&t=10s');
    });

    testWidgets('rekaman Zoom dengan kode sandi terpisah: diminta menulisnya di catatan sebelum disimpan (A10-t03)', (tester) async {
      final env = _dasar();
      await env.pasang(tester, lokasi: '/beranda', lebar: 360, tinggi: 740, skala: 2);
      await ketuk(tester, find.text('Pasang rekaman').first);
      final kolom = find.widgetWithText(TextField, 'Tautan rekaman');
      await tester.enterText(kolom, 'Rekaman kelas A https://us02web.zoom.us/rec/share/abc Passcode: x1y2');
      await ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      final galat = find.textContaining('Kode sandi di tempelan ini tidak ikut tersimpan.');
      expect(galat, findsOneWidget);
      expect(paragraf(tester, galat).didExceedMaxLines, isFalse);
      expect(env.penulis.rekaman, isEmpty);
      await tester.enterText(find.widgetWithText(TextField, 'Catatan pertemuan'), 'Kode sandi rekaman: x1y2');
      await tester.enterText(kolom, 'https://us02web.zoom.us/rec/share/abc');
      await ketuk(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(env.penulis.rekaman.single.linkRekaman, 'https://us02web.zoom.us/rec/share/abc');
      expect(env.penulis.rekaman.single.catatan, 'Kode sandi rekaman: x1y2');
    });

    testWidgets('koneksi terputus: spanduk menetap, Tutup tidak bertanya, dan dialog menutup sendiri begitu tersimpan (c4-05)', (tester) async {
      final env = _dasar();
      final server = Completer<void>();
      env.penulis.galat = GalatTertunda(server.future);
      await env.pasang(tester, lokasi: '/beranda');
      Future<void> simpan() async {
        await ketuk(tester, find.text('Pasang rekaman').first);
        await tester.enterText(find.widgetWithText(TextField, 'Catatan pertemuan'), 'Bab 1');
        await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
        await tester.pump(const Duration(seconds: 1));
        expect(find.textContaining('Rekaman dan catatan ini terkirim sendiri begitu tersambung lagi.'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Simpan'), findsNothing);
        expect(find.text('Batal'), findsNothing);
      }

      await simpan();
      await tester.tap(find.widgetWithText(TextButton, 'Tutup'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Buang perubahan?'), findsNothing);

      await simpan();
      server.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Rekaman dan catatan disimpan.'), findsOneWidget);
    });

    testWidgets('galat server ditampilkan', (tester) async {
      final env = _dasar();
      env.penulis.galat = const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
      await env.pasang(tester, lokasi: '/beranda');
      await ketuk(tester, find.text('Pasang rekaman').first);
      await tester.enterText(find.widgetWithText(TextField, 'Catatan pertemuan'), 'Halo');
      await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
      await tester.pumpAndSettle();
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        final nama = '${lebar.toInt()}x${tinggi.toInt()} skala $skala';

        testWidgets('beranda dengan kartu penuh, $nama', (tester) async {
          final env = _dasar(meet: [const Meet(id: 'A_pu_1', tautan: _meetSah)]);
          env.repo.isiPertemuan(idProgramContoh, [
            buatPertemuan(absenDibuka: true, absenSampai: selesaiUji, bukaKe: 1, linkRekaman: 'https://drive.google.com/file/d/1/view', catatan: 'Catatan'),
            buatPertemuan(kelas: 'B'),
          ]);
          env.isiPertemuanSaya('A_pu_1', absen: [buatAbsen('uid-peserta-1', bonus: 1)], abstrak: [buatAbstrak('uid-peserta-4')]);
          await env.pasang(tester, lokasi: '/beranda', lebar: lebar, tinggi: tinggi, skala: skala);
// Telusuri seluruh beranda bertahap: kartu kelas A yang penuh sampai kartu kelas B di bawahnya.
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Beranda fasilitator',
            'Penalaran Umum, kelas A',
            'Absen terbuka',
            'Tautan Meet: Sudah dipasang (meet.google.com)',
            'Ubah Meet',
            'Rekaman: Sudah dipasang (drive.google.com)',
            'Absen: Terbuka, 1 hadir',
            'Bonus: 1 dari 1 peserta hadir sudah diberi bonus',
            'Abstrak: 1 abstrak menunggu tinjauan',
            'Buka layar QR',
            'Penalaran Umum, kelas B',
            'Pasang Meet',
            'Pasang rekaman',
            'Abstrak: Tidak ada yang menunggu',
          ]));
          expect(h.posisiAkhir, h.maksimum);
        });

        testWidgets('dialog Meet dan rekaman, $nama', (tester) async {
          final env = _dasar();
          await env.pasang(tester, lokasi: '/beranda', lebar: lebar, tinggi: tinggi, skala: skala);
          await ketuk(tester, find.text('Pasang Meet').first);
          await tester.enterText(find.widgetWithText(TextField, 'Tautan Meet'), 'https://example.com');
          await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          // Tautan yang bukan Meet ditolak: dialog tetap terbuka dengan isian dan kedua tombolnya.
          expect(find.byType(AlertDialog), findsOneWidget);
          expect(find.widgetWithText(TextField, 'Tautan Meet'), findsOneWidget);
          expect(find.widgetWithText(FilledButton, 'Simpan'), findsOneWidget);
          await tester.tap(find.text('Batal'));
          await tester.pumpAndSettle();
          await ketuk(tester, find.text('Pasang rekaman').first);
          await tester.enterText(find.widgetWithText(TextField, 'Tautan rekaman'), _meetSah);
          await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          // Tautan Meet ditolak sebagai rekaman: dialog tetap terbuka dengan kedua isiannya.
          expect(find.byType(AlertDialog), findsOneWidget);
          expect(find.widgetWithText(TextField, 'Tautan rekaman'), findsOneWidget);
          expect(find.widgetWithText(TextField, 'Catatan pertemuan'), findsOneWidget);
        });

        testWidgets('keadaan kosong dan galat, $nama', (tester) async {
          final env = _dasar();
          env.repo.isiSlot(idProgramContoh, const []);
          await env.pasang(tester, lokasi: '/beranda', lebar: lebar, tinggi: tinggi, skala: skala);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Beranda fasilitator',
            'Panduan fasilitator',
            'Kamu belum ditempatkan di kelas',
            'Panitia akan menempatkanmu di kelas dan mapel tertentu. Setelah itu pertemuannya tampil di sini.',
          ]));
          expect(find.text('Kamu belum ditempatkan di kelas'), findsOneWidget);
        });
      }
    }
  });

  test('urutPertemuanBeranda: hari ini dan sesudahnya dulu, lalu yang sudah lewat dari yang terbaru', () {
    final sekarang = DateTime.utc(2027, 3, 3, 5);
    Pertemuan p(int n, DateTime? mulai) => Pertemuan(id: 'A_pu_$n', kelas: 'A', mapel: 'pu', fase: n, mulai: mulai, selesai: mulai?.add(const Duration(hours: 1)));
    final daftar = [
      p(1, DateTime.utc(2027, 3, 1, 5)),
      p(2, DateTime.utc(2027, 3, 2, 5)),
      p(3, DateTime.utc(2027, 3, 3, 2)),
      p(4, DateTime.utc(2027, 3, 4, 5)),
      p(5, null),
    ]..sort((a, b) => urutPertemuanBeranda(a, b, sekarang));
    expect([for (final x in daftar) x.id], ['A_pu_3', 'A_pu_4', 'A_pu_5', 'A_pu_2', 'A_pu_1']);
  });

  group('urutPertemuanBeranda: dua kelas pada malam yang sama (c4-13)', () {
    DateTime wib(int hari, int jam, [int menit = 0]) => dariWib(DateTime.utc(2027, 3, hari), TimeOfDay(hour: jam, minute: menit));
    Pertemuan p(String kelas, DateTime? mulai, DateTime? selesai, {DateTime? absenSampai}) =>
        buatPertemuan(kelas: kelas, mulai: mulai, selesai: selesai, jadwal: mulai != null, absenDibuka: absenSampai != null, absenSampai: absenSampai);
    List<String> urut(List<Pertemuan> semua, DateTime sekarang) => [
      for (final x in [...semua]..sort((a, b) => urutPertemuanBeranda(a, b, sekarang))) x.kelas,
    ];

    test('kelas yang absennya terbuka di atas kelas yang sudah selesai malam itu, sebelum dan sesudah tengah malam', () {
      final daftar = [p('B', wib(3, 19), wib(3, 21)), p('A', wib(3, 23, 31), wib(4, 1), absenSampai: wib(4, 1))];
      expect(urut(daftar, wib(3, 23, 55)), ['A', 'B']);
      expect(urut(daftar, wib(4, 0, 5)), ['A', 'B']);
    });

    test('yang berlangsung, yang nanti malam, yang selesai hari ini (terbaru dulu), besok, belum berjadwal, lalu kemarin', () {
      final daftar = [
        p('G', wib(2, 19), wib(2, 21)),
        p('F', null, null),
        p('E', wib(4, 8), wib(4, 10)),
        p('D', wib(3, 8), wib(3, 10)),
        p('C', wib(3, 13), wib(3, 15)),
        p('B', wib(3, 20), wib(3, 22)),
        p('A', wib(3, 16), wib(3, 18)),
      ];
      expect(urut(daftar, wib(3, 17)), ['A', 'B', 'C', 'D', 'E', 'F', 'G']);
    });

    test('kelas selesai yang absennya dibuka lagi naik ke atas', () {
      final daftar = [p('B', wib(3, 20), wib(3, 22)), p('A', wib(3, 8), wib(3, 10), absenSampai: wib(3, 18))];
      expect(urut(daftar, wib(3, 17)), ['A', 'B']);
      expect(urut(daftar, wib(3, 18)), ['B', 'A'], reason: 'sesudah absennya tertutup');
    });
  });
}
