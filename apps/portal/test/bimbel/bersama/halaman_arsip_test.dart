import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/model.dart' show StatusPendaftar;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/rute.dart' show tabelRute;
import 'package:portal/rute_bimbel/rute_path.dart';
import 'package:portal/widget/bimbel/bersama/provider_bersama.dart' show pembukaTautanProvider;

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../daftar/bantu_daftar.dart' show programDaftar;
import '../rute/bantu_rute.dart' show pasangRouter, penggunaContoh, penggunaPalsu, ukuranLayar, skalaTeks, waktuSesudahBerakhir;
import 'bantu_bersama.dart' show RepoPengintai, absenUji, pertemuanLengkap, programUji, rekamanYoutube, siapkanLokal, skorUji;

// Peringkat akhir dan perpustakaan program lama (A-03, A-199). Keanggotaan hanya menunjuk satu program dan berpindah begitu orangnya
// mendaftar di program berikutnya, jadi halamannya memeriksa pendaftaran di program itu sendiri.

const String _pid = idProgramContoh;
const String _pidBaru = 'prog-baru';
const String _judul = 'Bimbel UTBK Uji';
const String _judulTertutup = 'Khusus anggota program ini';
final String _peringkat = Rute.programPeringkat(_pid);
final String _perpustakaan = Rute.programPerpustakaan(_pid);

PendaftarProgram _pendaftar({StatusPendaftar status = StatusPendaftar.diterima, PeranProgram peran = PeranProgram.peserta}) => PendaftarProgram(
  uid: uidPesertaContoh,
  programId: _pid,
  peran: peran,
  status: status,
  kelas: peran == PeranProgram.peserta ? 'A' : null,
  data: const DataPendaftar(nama: 'Rani Contoh'),
);

typedef _Pasangan = ({GoRouter router, RepoPengintai repo, List<String> dibuka});

String _lokasi(_Pasangan p) => p.router.routerDelegate.currentConfiguration.last.matchedLocation;

/// Pasang [lokasi] dengan tabel rute aplikasi. Program lamanya selesai, dan akunnya anggota menunggu di program baru, atau tanpa
/// keanggotaan bila [pindah] false.
Future<_Pasangan> _pasang(
  WidgetTester tester,
  String lokasi, {
  PendaftarProgram? saya,
  bool pindah = false,
  bool admin = false,
  bool pendaftaranGagal = false,
  double lebar = 390,
  double tinggi = 844,
  double skala = 1.0,
}) async {
  final lama = programUji(status: StatusProgram.selesai);
  final repo = RepoPengintai()
    ..isiProgramTerbit([lama])
    ..isiProgram(_pid, lama)
    ..isiProgram(_pidBaru, programDaftar(id: _pidBaru))
    ..isiKeanggotaan(uidPesertaContoh, pindah ? const Keanggotaan(uid: uidPesertaContoh, programId: _pidBaru, nama: 'Rani Contoh') : null)
    ..isiPertemuan(_pid, pertemuanLengkap())
    ..isiMateri(_pid, 'A_pu_1', const [])
    ..isiAbsenPertemuan(_pid, 'A_pu_1', [absenUji('A_pu_1', uidPesertaContoh)])
    ..isiPeringkat(_pid, [skorUji('u1', 'Andi Satu', 100), skorUji(uidPesertaContoh, 'Rani Contoh', 60)])
    ..isiAbsenSaya(_pid, uidPesertaContoh, [absenUji('A_pu_1', uidPesertaContoh)])
    ..isiAbstrakSaya(_pid, uidPesertaContoh, const []);
  if (pendaftaranGagal) {
    repo.gagal(KunciRepo.pendaftarSaya(_pid, uidPesertaContoh), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
  } else {
    repo.isiPendaftarSaya(_pid, uidPesertaContoh, saya);
  }
  addTearDown(repo.tutup);
  final router = GoRouter(initialLocation: lokasi, routes: tabelRute());
  final dibuka = <String>[];
  await pasangRouter(
    tester,
    router,
    [
      ...overrideBimbel(repo: repo, fungsi: FakeFungsiBimbel(), uid: uidPesertaContoh, sekarang: waktuSesudahBerakhir),
      penggunaPalsu(penggunaContoh(admin: admin)),
      pembukaTautanProvider.overrideWithValue((url) async {
        dibuka.add(url);
        return true;
      }),
    ],
    lebar: lebar,
    tinggi: tinggi,
    skala: skala,
  );
  return (router: router, repo: repo, dibuka: dibuka);
}

Future<void> _ketuk(WidgetTester tester, String teks) async {
  await tester.ensureVisible(find.text(teks).first);
  await tester.pump();
  await tester.tap(find.text(teks).first);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(siapkanLokal);

  for (final (nama, pindah) in [('tanpa keanggotaan', false), ('yang keanggotaannya sudah di program lain', true)]) {
    testWidgets('peserta $nama: peringkat akhir dengan barisnya sendiri dan lencananya', (tester) async {
      final p = await _pasang(tester, _peringkat, saya: _pendaftar(), pindah: pindah, tinggi: 3000);
      expect(find.descendant(of: find.byType(AppBar), matching: find.text('Peringkat akhir')), findsOneWidget);
      expect(find.text(_judul), findsOneWidget, reason: 'program mana yang sedang dilihat');
      expect(find.text('Andi S.'), findsOneWidget);
      expect(find.text('Kamu'), findsOneWidget);
      expect(find.text('Lencanamu'), findsOneWidget);
      // Riwayat poin mengikuti keanggotaan sekarang.
      expect(find.text('Riwayat poin saya'), findsNothing);
      expect(p.repo.peringkatDibaca, [null]);
    });

    testWidgets('peserta $nama: perpustakaan tanpa jalan ke halaman pertemuan, yang khusus anggota', (tester) async {
      final p = await _pasang(tester, _perpustakaan, saya: _pendaftar(), pindah: pindah, tinggi: 3000);
      expect(find.descendant(of: find.byType(AppBar), matching: find.text('Perpustakaan')), findsOneWidget);
      expect(find.text(_judul), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
      await _ketuk(tester, 'Sesi PU A fase 1');
      expect(_lokasi(p), _perpustakaan);
      // Rekaman, materi, dan kehadirannya tetap ada di kartu.
      await tester.tap(find.textContaining('YouTube').first);
      await tester.pumpAndSettle();
      expect(p.dibuka, [rekamanYoutube]);
      await _ketuk(tester, 'Materi dan kehadiran');
      expect(find.text('1 hadir'), findsOneWidget);
    });
  }

  testWidgets('tentor yang pernah diterima: perpustakaan dan peringkat tanpa baris "Kamu"', (tester) async {
    await _pasang(tester, _perpustakaan, saya: _pendaftar(peran: PeranProgram.tentor), tinggi: 3000);
    expect(find.text('Sesi PU A fase 1'), findsOneWidget);
    await _pasang(tester, _peringkat, saya: _pendaftar(peran: PeranProgram.tentor), tinggi: 3000);
    expect(find.text('Andi S.'), findsOneWidget);
    expect(find.text('Kamu'), findsNothing);
    expect(find.text('Lencanamu'), findsNothing);
  });

  testWidgets('admin tanpa pendaftaran di sana ikut melihatnya', (tester) async {
    await _pasang(tester, _peringkat, admin: true, tinggi: 3000);
    expect(find.text('Andi S.'), findsOneWidget);
    expect(find.text(_judulTertutup), findsNothing);
  });

  for (final (nama, saya) in [
    ('tidak pernah mendaftar', null),
    ('ditolak', _pendaftar(status: StatusPendaftar.ditolak)),
    ('masih menunggu saat program selesai', _pendaftar(status: StatusPendaftar.menunggu)),
  ]) {
    testWidgets('yang $nama: khusus anggota program itu, dan datanya tidak dibaca', (tester) async {
      for (final lokasi in [_peringkat, _perpustakaan]) {
        final p = await _pasang(tester, lokasi, saya: saya);
        expect(find.text(_judulTertutup), findsOneWidget, reason: lokasi);
        expect(find.text('Andi S.'), findsNothing);
        expect(find.text('Sesi PU A fase 1'), findsNothing);
        expect(p.repo.peringkatDibaca, isEmpty);
        await _ketuk(tester, 'Lihat program');
        expect(_lokasi(p), Rute.program(_pid));
      }
    });
  }

  testWidgets('pendaftaran gagal dimuat: galat dengan Coba lagi, bukan "khusus anggota"', (tester) async {
    final p = await _pasang(tester, _peringkat, pendaftaranGagal: true, tinggi: 3000);
    expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
    expect(find.text(_judulTertutup), findsNothing);
    expect(find.text('Coba lagi'), findsOneWidget);
    // Repo palsu langsung menyampaikan data barunya ke aliran yang tadi gagal.
    p.repo.isiPendaftarSaya(_pid, uidPesertaContoh, _pendaftar());
    await tester.pumpAndSettle();
    expect(find.text('Andi S.'), findsOneWidget);
  });

  testWidgets('dari halaman program: Peringkat akhir dan Perpustakaan, lalu kembali ke sana', (tester) async {
    final p = await _pasang(tester, Rute.program(_pid), saya: _pendaftar());
    expect(find.text('Buka beranda'), findsNothing);
    await _ketuk(tester, 'Peringkat akhir');
    expect(_lokasi(p), _peringkat);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await _ketuk(tester, 'Perpustakaan');
    expect(_lokasi(p), _perpustakaan);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(_lokasi(p), Rute.program(_pid));
  });

  testWidgets('dibuka langsung dari alamatnya: tombol kembali menuju halaman program', (tester) async {
    final p = await _pasang(tester, _perpustakaan, saya: _pendaftar());
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(_lokasi(p), Rute.program(_pid));
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          for (final (lokasi, saya) in [(_peringkat, _pendaftar()), (_perpustakaan, _pendaftar()), (_perpustakaan, null)]) {
            await _pasang(tester, lokasi, saya: saya, lebar: lebar, tinggi: tinggi, skala: skala);
            expect(tester.takeException(), isNull, reason: lokasi);
          }
        });
      }
    }
  });
}
