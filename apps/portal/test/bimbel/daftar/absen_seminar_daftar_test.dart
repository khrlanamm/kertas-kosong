import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show Pengguna, Peran, StatusPendaftar;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import '../bantu/bantu_seminar.dart';
import '../bantu/bantu_telusur.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_daftar.dart';

// Absen seminar di halaman pendaftaran: daftar di tempat dan tujuan `ke` di formulir, kartu absen di halaman program,
// dan spanduk seminar yang absennya dibuka di /daftar.

const String _keAbsen = '/absen?p=$idSeminar';

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));

FakeRepoBimbel _repoProgram(ProgramBimbel p, {PendaftarProgram? saya}) => FakeRepoBimbel()
  ..isiProgram(p.id, p)
  ..isiPendaftarSaya(p.id, uidPesertaContoh, saya);

/// Pendaftaran seminar milik akun uji.
PendaftarProgram _saya({StatusPendaftar status = StatusPendaftar.diterima, ({DateTime waktu, CaraHadir cara})? hadir}) =>
    pendaftarSeminar(uid: uidPesertaContoh, nama: 'Rani Contoh', status: status, hadir: hadir);

String _lokasiForm({String? ke}) => '/program/$idSeminar/daftar/peserta${ke == null ? '' : '?ke=${Uri.encodeQueryComponent(ke)}'}';

/// Centang persetujuan data lalu kirim.
Future<void> _setujuLaluKirim(WidgetTester tester) async {
  await ketuk(tester, find.descendant(of: find.byKey(const ValueKey('setuju-data')), matching: find.byType(Checkbox)));
  await ketuk(tester, find.byKey(const ValueKey('tombol-kirim')));
}

void main() {
  setUpAll(siapkanLokal);

  group('formulir: daftar di tempat dan tujuan ke', () {
    testWidgets('di luar periode pendaftaran tetapi absen dibuka: formulir tampil, terkirim, lalu kembali ke absen', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'diterima'});
      final p = await pasangDaftar(tester, lokasi: _lokasiForm(ke: _keAbsen), repo: _repoProgram(seminarContoh()), fungsi: fungsi, sekarang: sekarangSeminar);
      expect(find.textContaining('Daftar di tempat. Absen seminar sedang dibuka'), findsOneWidget);
      await _setujuLaluKirim(tester);
      expect(fungsi.panggilanUntuk(Kontrak.callableDaftarProgram).single.data['programId'], idSeminar);
      expect(p.router.state.uri.toString(), _keAbsen);
      expect(find.text('Absen palsu $_keAbsen'), findsOneWidget);
      expect(find.text('Pendaftaranmu terkirim. Kamu sudah terdaftar.'), findsOneWidget);
    });

    testWidgets('daftar di tempat seminar berpertanyaan wajib: dijawab dulu, lalu terkirim dan kembali ke absen', (tester) async {
      final bertanya = seminarContoh(
        timpa: {
          'pendaftaran': {
            'peserta': {
              'info': '',
              'pertanyaan': [
                {'id': 'asal', 'label': 'Asal info', 'jenis': 'teks', 'wajib': true, 'maks': 100},
              ],
              'jenjang': ['sma'],
            },
          },
        },
      );
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'diterima'});
      final p = await pasangDaftar(tester, lokasi: _lokasiForm(ke: _keAbsen), repo: _repoProgram(bertanya), fungsi: fungsi, sekarang: sekarangSeminar);
      await _setujuLaluKirim(tester);
      expect(fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), isEmpty);
      final kolom = find.descendant(of: find.byKey(const ValueKey('pertanyaan-asal')), matching: find.byType(TextField));
      await tester.ensureVisible(kolom);
      await tester.enterText(kolom, 'Poster');
      await tester.pumpAndSettle();
      // Selama tampil, pesan kiriman yang ditolak menutupi tombol kirim.
      await tutupPesan(tester);
      await ketuk(tester, find.byKey(const ValueKey('tombol-kirim')));
      expect(fungsi.panggilanUntuk(Kontrak.callableDaftarProgram).single.data['isian'], {
        'asal': {'teks': 'Poster'},
      });
      expect(p.router.state.uri.toString(), _keAbsen);
    });

    testWidgets('daftar di tempat: jenjang yang tidak diterima tetap ditahan', (tester) async {
      final khusus = seminarContoh(
        timpa: {
          'pendaftaran': {
            'peserta': {'info': '', 'pertanyaan': <Object?>[], 'jenjang': ['s1']},
          },
        },
      );
      await pasangDaftar(tester, lokasi: _lokasiForm(ke: _keAbsen), repo: _repoProgram(khusus), sekarang: sekarangSeminar);
      expect(find.text('Pendaftaran ini bukan untuk statusmu'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
    });

    testWidgets('daftar di tempat: Ubah di profil membawa tujuan absen, kembali ke formulir yang sama', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'diterima'});
      final p = await pasangDaftar(tester, lokasi: _lokasiForm(ke: _keAbsen), repo: _repoProgram(seminarContoh()), fungsi: fungsi, sekarang: sekarangSeminar);
      await ketuk(tester, find.text('Ubah di profil'));
      expect(p.lokasi, '/profil');
      expect(find.text('Profil palsu ke=${_lokasiForm(ke: _keAbsen)}'), findsOneWidget);
      await ketuk(tester, find.text('Kembali palsu'));
      await _setujuLaluKirim(tester);
      expect(fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), hasLength(1));
      expect(p.router.state.uri.toString(), _keAbsen);
    });

    group('pendaftarannya tersimpan, jawaban servernya belum atau tidak sampai', () {
      const putus = GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau);
      final kirim = find.byKey(const ValueKey('tombol-kirim'));

      Future<(Pasangan, Completer<Map<String, Object?>>)> kirimTertahan(WidgetTester tester, {String? ke}) async {
        final fungsi = FakeFungsiBimbel();
        final tahan = fungsi.tahan(Kontrak.callableDaftarProgram);
        final p = await pasangDaftar(tester, lokasi: _lokasiForm(ke: ke), repo: _repoProgram(seminarContoh()), fungsi: fungsi, sekarang: sekarangSeminar);
        await ketuk(tester, find.descendant(of: find.byKey(const ValueKey('setuju-data')), matching: find.byType(Checkbox)));
        await tester.ensureVisible(kirim);
        await tester.tap(kirim);
        await tester.pump();
        return (p, tahan);
      }

      Future<void> tiba(WidgetTester tester, Pasangan p, [StatusPendaftar status = StatusPendaftar.diterima]) async {
        p.repo.isiPendaftarSaya(idSeminar, uidPesertaContoh, _saya(status: status));
        await tester.pump();
        await tester.pump();
      }

      testWidgets('formulir tetap "Mengirim" selama menunggu; jawaban yang hilang diganti jalan ke absen', (tester) async {
        final (p, tahan) = await kirimTertahan(tester, ke: _keAbsen);
        await tiba(tester, p);
        expect(find.text('Mengirim'), findsOneWidget);
        expect(find.textContaining('sudah ditutup'), findsNothing);
        tahan.completeError(putus);
        await tester.pumpAndSettle();
        expect(find.text('Kamu sudah terdaftar di seminar ini.'), findsOneWidget);
        expect(find.text('Absen sedang dibuka. Lanjutkan dengan absen.'), findsOneWidget);
        expect(find.text(GalatBimbel.pesanTakTerjangkau), findsNothing, reason: 'tidak menyuruh mencoba lagi');
        await ketuk(tester, _tombol('Absen sekarang'));
        expect(p.router.state.uri.toString(), _keAbsen);
      });

      testWidgets('pendaftarannya baru terbaca sesudah galat: galatnya diganti jalan ke absen', (tester) async {
        final (p, tahan) = await kirimTertahan(tester);
        tahan.completeError(putus);
        await tester.pumpAndSettle();
        expect(kirim, findsOneWidget);
        await tiba(tester, p);
        await tester.pumpAndSettle();
        expect(kirim, findsNothing);
        await tutupPesan(tester);
        await ketuk(tester, _tombol('Absen sekarang'));
        expect(p.router.state.uri.toString(), _keAbsen);
      });

      testWidgets('masih menunggu panitia: minta bantuan di lokasi', (tester) async {
        final (p, tahan) = await kirimTertahan(tester, ke: _keAbsen);
        await tiba(tester, p, StatusPendaftar.menunggu);
        tahan.completeError(putus);
        await tester.pumpAndSettle();
        expect(find.text('Pendaftaranmu menunggu panitia. Minta bantuan panitia di lokasi.'), findsOneWidget);
        expect(_tombol('Absen sekarang'), findsNothing);
        expect(_tombol('Ke beranda'), findsOneWidget);
      });
    });

    testWidgets('sudah hadir membuka formulir lagi: pendaftaran ditutup, tidak disuruh absen', (tester) async {
      final saya = _saya(hadir: (waktu: DateTime.utc(2027, 3, 6, 1, 10), cara: CaraHadir.qr));
      await pasangDaftar(tester, lokasi: _lokasiForm(ke: _keAbsen), repo: _repoProgram(seminarContoh(), saya: saya), sekarang: sekarangSeminar);
      expect(find.text('Pendaftaran peserta sudah ditutup'), findsOneWidget);
      expect(_tombol('Absen sekarang'), findsNothing);
    });

    testWidgets('di luar periode pendaftaran dan absen ditutup: pendaftaran tetap tertutup', (tester) async {
      final ditutup = seminarContoh(nama: 'seminar dengan absen ditutup setelah dibuka ulang');
      await pasangDaftar(tester, lokasi: _lokasiForm(ke: _keAbsen), repo: _repoProgram(ditutup), sekarang: sekarangSeminar);
      expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
      expect(find.textContaining('sudah ditutup'), findsWidgets);
    });

    testWidgets('daftar di tempat tetap mengikuti kuota', (tester) async {
      final penuh = seminarContoh(timpa: {'kuota': 2, 'jumlahPendaftar': 2});
      await pasangDaftar(tester, lokasi: _lokasiForm(ke: _keAbsen), repo: _repoProgram(penuh), sekarang: sekarangSeminar);
      expect(find.text('Kuota pendaftaran sudah penuh.'), findsOneWidget);
      expect(find.byKey(const ValueKey('tombol-kirim')), findsNothing);
    });

    for (final ke in ['https://contoh.example/absen', '//contoh.example', r'/\contoh.example', 'absen?p=1', '/${'a' * 600}']) {
      testWidgets('ke tidak aman diabaikan: "${ke.length > 40 ? '${ke.substring(0, 40)}...' : ke}"', (tester) async {
        final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'diterima'});
        final s = seminarDaftar();
        final repo = FakeRepoBimbel()
          ..isiProgram(s.id, s)
          ..isiPendaftarSaya(s.id, uidPesertaContoh, null);
        final p = await pasangDaftar(tester, lokasi: '/program/${s.id}/daftar/peserta?ke=${Uri.encodeQueryComponent(ke)}', repo: repo, fungsi: fungsi);
        await _setujuLaluKirim(tester);
        expect(fungsi.panggilanUntuk(Kontrak.callableDaftarProgram), hasLength(1));
        // Layar sukses biasa, tanpa berpindah.
        expect(find.text('Pendaftaranmu terkirim'), findsOneWidget);
        expect(p.router.state.uri.path, '/program/${s.id}/daftar/peserta');
      });
    }

    testWidgets('ke aman di dalam periode pendaftaran juga dipakai', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableDaftarProgram, {'status': 'menunggu'});
      final s = seminarDaftar();
      final repo = FakeRepoBimbel()
        ..isiProgram(s.id, s)
        ..isiPendaftarSaya(s.id, uidPesertaContoh, null);
      final p = await pasangDaftar(tester, lokasi: '/program/${s.id}/daftar/peserta?ke=${Uri.encodeQueryComponent('/absen?p=${s.id}')}', repo: repo, fungsi: fungsi);
      expect(find.textContaining('Daftar di tempat'), findsNothing);
      await _setujuLaluKirim(tester);
      expect(p.router.state.uri.toString(), '/absen?p=${s.id}');
      expect(find.text('Pendaftaranmu terkirim dan menunggu panitia.'), findsOneWidget);
    });
  });

  group('halaman program seminar', () {
    testWidgets('terdaftar dan absen dibuka: kartu absen dengan tombol Absen', (tester) async {
      final p = await pasangDaftar(tester, lokasi: '/program/$idSeminar', repo: _repoProgram(seminarContoh(), saya: _saya()), sekarang: sekarangSeminar);
      expect(find.byKey(const ValueKey('kartu-absen-seminar')), findsOneWidget);
      expect(find.textContaining('Absen sedang dibuka sampai 12.00 WIB'), findsOneWidget);
      await ketuk(tester, _tombol('Absen'));
      expect(p.router.state.uri.toString(), _keAbsen);
    });

    testWidgets('sudah hadir: jam hadir, tanpa tombol Absen dan tanpa Batalkan pendaftaran', (tester) async {
      final saya = _saya(hadir: (waktu: DateTime.utc(2027, 3, 6, 1, 10), cara: CaraHadir.qr));
      // Masih di dalam periode pendaftaran supaya pembatalan sebenarnya diizinkan, kecuali karena sudah hadir.
      await pasangDaftar(tester, lokasi: '/program/$idSeminar', repo: _repoProgram(seminarContoh(), saya: saya), sekarang: waktuBuka);
      expect(find.text('Kamu tercatat hadir pada 6 Mar 2027, 08.10 WIB.'), findsOneWidget);
      expect(_tombol('Absen'), findsNothing);
      expect(find.text('Batalkan pendaftaran'), findsNothing);
    });

    testWidgets('ditolak sesudah tercatat hadir: hanya kartu statusnya; yang diterima tetap melihat jam hadirnya sesudah absen ditutup (A-212)', (tester) async {
      const jam = 'Kamu tercatat hadir pada 6 Mar 2027, 08.10 WIB.';
      final hadir = (waktu: DateTime.utc(2027, 3, 6, 1, 10), cara: CaraHadir.qr);
      for (final program in [seminarContoh(), seminarContoh(nama: 'seminar dengan absen ditutup setelah dibuka ulang')]) {
        await pasangDaftar(tester, lokasi: '/program/$idSeminar', repo: _repoProgram(program, saya: _saya(status: StatusPendaftar.ditolak, hadir: hadir)), sekarang: sekarangSeminar);
        expect(find.byKey(const ValueKey('kartu-absen-seminar')), findsNothing);
        expect(find.text(jam), findsNothing);
        await pasangDaftar(tester, lokasi: '/program/$idSeminar', repo: _repoProgram(program, saya: _saya(hadir: hadir)), sekarang: sekarangSeminar);
        expect(find.text(jam), findsOneWidget);
      }
    });

    testWidgets('masih menunggu saat absen dibuka: minta bantuan panitia, tanpa tombol Absen', (tester) async {
      await pasangDaftar(tester, lokasi: '/program/$idSeminar', repo: _repoProgram(seminarContoh(), saya: _saya(status: StatusPendaftar.menunggu)), sekarang: sekarangSeminar);
      expect(find.textContaining('Minta bantuan panitia di lokasi.'), findsOneWidget);
      expect(_tombol('Absen'), findsNothing);
    });

    testWidgets('sudah terdaftar, sudah hadir, atau ditolak: tidak diajak daftar di tempat', (tester) async {
      final hadir = (waktu: DateTime.utc(2027, 3, 6, 1, 10), cara: CaraHadir.qr);
      for (final (saya, status) in [
        (_saya(), 'Kamu sudah terdaftar. Sampai jumpa di acara!'),
        (_saya(hadir: hadir), 'Kamu sudah hadir. Terima kasih sudah datang.'),
        (_saya(status: StatusPendaftar.menunggu), 'Pendaftaranmu sudah masuk dan sedang diverifikasi panitia.'),
        (_saya(status: StatusPendaftar.ditolak), 'Kamu tidak bisa mendaftar lagi di program ini.'),
      ]) {
        await pasangDaftar(tester, lokasi: '/program/$idSeminar', repo: _repoProgram(seminarContoh(), saya: saya), sekarang: sekarangSeminar);
        expect(find.textContaining(status), findsOneWidget);
        expect(find.textContaining('daftar di tempat'), findsNothing, reason: status);
        expect(find.text('Pendaftaran sudah ditutup.'), findsOneWidget, reason: status);
      }
    });

    testWidgets('belum terdaftar, periode lewat, absen dibuka: Daftar di tempat membuka formulir dengan ke', (tester) async {
      final p = await pasangDaftar(tester, lokasi: '/program/$idSeminar', repo: _repoProgram(seminarContoh()), sekarang: sekarangSeminar);
      expect(find.byKey(const ValueKey('kartu-absen-seminar')), findsNothing);
      expect(find.textContaining('masih bisa daftar di tempat'), findsOneWidget);
      await ketuk(tester, _tombol('Daftar di tempat'));
      expect(p.lokasi, '/program/$idSeminar/daftar/peserta');
      expect(p.router.state.uri.queryParameters['ke'], _keAbsen);
    });

    testWidgets('belum terdaftar dan absen tidak dibuka setelah periode lewat: tanpa tombol daftar', (tester) async {
      await pasangDaftar(tester, lokasi: '/program/$idSeminar', repo: _repoProgram(seminarBelumAbsen()), sekarang: sekarangSeminar);
      expect(_tombol('Daftar di tempat'), findsNothing);
      expect(_tombol('Daftar seminar'), findsNothing);
    });

    testWidgets('belum terdaftar di dalam periode dan absen dibuka: Daftar seminar membawa ke absen', (tester) async {
      final p = await pasangDaftar(tester, lokasi: '/program/$idSeminar', repo: _repoProgram(seminarContoh()), sekarang: waktuBuka);
      await ketuk(tester, _tombol('Daftar seminar'));
      expect(p.router.state.uri.queryParameters['ke'], _keAbsen);
    });
  });

  group('/daftar', () {
    testWidgets('spanduk seminar yang absennya dibuka, juga saat tidak ada pendaftaran bimbel', (tester) async {
      final repo = FakeRepoBimbel()..isiProgramTerbit([seminarContoh(), seminarBelumAbsen()]);
      final p = await pasangDaftar(tester, repo: repo, sekarang: sekarangSeminar);
      expect(find.text('Absen $judulSeminar sedang dibuka'), findsOneWidget);
      expect(find.textContaining('Sampai 12.00 WIB.'), findsOneWidget);
      expect(find.text('Belum ada pendaftaran yang dibuka.'), findsOneWidget);
      await ketuk(tester, _tombol('Absen'));
      expect(p.router.state.uri.toString(), _keAbsen);
    });

    testWidgets('spanduk bagi admin: Buka layar QR di seminar asli, Absen di seminar uji (A-200)', (tester) async {
      const admin = Pengguna(uid: uidPesertaContoh, nama: 'Panitia Contoh', email: 'panitia@contoh.id', peran: Peran.admin);
      final uji = seminarContoh(timpa: {'uji': true});
      Future<Pasangan> buka(List<ProgramBimbel> daftar, Pengguna pengguna) =>
          pasangDaftar(tester, repo: FakeRepoBimbel()..isiProgramTerbit(daftar), sekarang: sekarangSeminar, pengguna: pengguna);

      const suruhPindai = 'Pindai QR di layar panitia, atau ketik kodenya di halaman absen.';
      const suruhTampilkan = 'Tampilkan QR dan kodenya kepada peserta lewat layar QR.';
      var p = await buka([seminarContoh()], admin);
      expect(_tombol('Absen'), findsNothing);
      expect(find.text('Sampai 12.00 WIB. $suruhTampilkan'), findsOneWidget);
      expect(find.textContaining('Pindai QR'), findsNothing, reason: 'akun admin tidak bisa absen di seminar asli');
      await ketuk(tester, _tombol('Buka layar QR'));
      expect(p.router.state.uri.toString(), '/admin/program/$idSeminar/qr');

      p = await buka([uji], admin);
      expect(_tombol('Buka layar QR'), findsNothing);
      expect(find.textContaining(suruhPindai), findsOneWidget);
      await ketuk(tester, _tombol('Absen'));
      expect(p.router.state.uri.toString(), _keAbsen);

      // Spanduk gabungan: tiap seminar dengan tombolnya sendiri.
      final kedua = ProgramBimbel.dariMap('seminar-2', {...kasusSah('program').firstWhere((k) => k.nama == 'seminar dengan absen dibuka').data, 'uji': true});
      await buka([seminarContoh(), kedua], admin);
      Finder dalam(String id, String teks) => find.descendant(of: find.byKey(ValueKey('spanduk-absen-$id')), matching: find.text(teks));
      expect(find.byKey(const ValueKey('spanduk-absen-gabungan')), findsOneWidget);
      expect(dalam(idSeminar, 'Buka layar QR'), findsOneWidget);
      expect(dalam(idSeminar, 'Absen'), findsNothing);
      expect(dalam('seminar-2', 'Absen'), findsOneWidget);
      // Campuran: satu kalimat tidak bisa benar untuk keduanya, jadi cukup tombol tiap barisnya.
      expect(find.textContaining('Pindai QR'), findsNothing);
      expect(find.textContaining('Tampilkan QR'), findsNothing);
      expect(find.text('Sampai 12.00 WIB'), findsWidgets);

      final asli = ProgramBimbel.dariMap('seminar-2', kasusSah('program').firstWhere((k) => k.nama == 'seminar dengan absen dibuka').data);
      await buka([seminarContoh(), asli], admin);
      expect(find.text(suruhTampilkan), findsOneWidget);
      expect(find.textContaining('Pindai QR'), findsNothing);
      await buka([seminarContoh(), asli], penggunaLengkap());
      expect(find.text(suruhPindai), findsOneWidget);

      await buka([seminarContoh()], penggunaLengkap());
      expect(_tombol('Absen'), findsOneWidget);
      expect(_tombol('Buka layar QR'), findsNothing);
    });

    testWidgets('spanduk di atas kartu program bimbel', (tester) async {
      final repo = FakeRepoBimbel()..isiProgramTerbit([programDaftar(), seminarContoh()]);
      await pasangDaftar(tester, repo: repo, sekarang: waktuBuka);
      expect(find.text('Absen $judulSeminar sedang dibuka'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Absen $judulSeminar sedang dibuka')).dy, lessThan(tester.getTopLeft(find.text('Bimbel UTBK Angkatan Contoh')).dy));
    });

    testWidgets('tanpa spanduk untuk seminar yang absennya ditutup atau seminar uji', (tester) async {
      final repo = FakeRepoBimbel()
        ..isiProgramTerbit([
          seminarContoh(nama: 'seminar dengan absen ditutup setelah dibuka ulang'),
          seminarContoh(timpa: {'uji': true}),
        ]);
      await pasangDaftar(tester, repo: repo, sekarang: sekarangSeminar);
      expect(find.textContaining('sedang dibuka'), findsNothing);
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          await pasangDaftar(tester, lokasi: '/program/$idSeminar', repo: _repoProgram(seminarContoh(), saya: _saya()), sekarang: sekarangSeminar, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(find.byKey(const ValueKey('kartu-absen-seminar')), findsOneWidget);
          expect(tester.takeException(), isNull);
          await pasangDaftar(tester, lokasi: '/program/$idSeminar', repo: _repoProgram(seminarContoh()), sekarang: sekarangSeminar, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(_tombol('Daftar di tempat'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await pasangDaftar(tester, repo: FakeRepoBimbel()..isiProgramTerbit([programDaftar(), seminarContoh()]), sekarang: waktuBuka, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(find.text('Absen $judulSeminar sedang dibuka'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await pasangDaftar(tester, lokasi: _lokasiForm(ke: _keAbsen), repo: _repoProgram(seminarContoh()), sekarang: sekarangSeminar, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(find.byKey(const ValueKey('tombol-kirim')), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
