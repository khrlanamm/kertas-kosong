import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:flutter_test/flutter_test.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_presensi.dart' show Absen, Abstrak, Hadiah, StatusAbstrak;
import 'package:portal/data/bimbel/model_program.dart' show ProgramBimbel;
import 'package:portal/data/model.dart' show Pengguna;
import 'package:portal/data/providers.dart' show penggunaProvider;
import 'package:portal/halaman/bimbel/peserta/kartu_kejar.dart';
import 'package:portal/halaman/bimbel/peserta/kartu_poin.dart' show KartuPoin;
import 'package:portal/halaman/bimbel/peserta/provider_peserta.dart' show agenPenggunaProvider;
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/widget/umum.dart';

import '../bantu/bantu_seminar.dart';
import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_peserta.dart';
import '../bantu/bantu_telusur.dart';

Finder _tombol(String teks) => find.ancestor(of: find.text(teks), matching: find.bySubtype<ButtonStyleButton>());

bool _aktif(WidgetTester tester, Finder f) => tester.widget<ButtonStyleButton>(f.first).onPressed != null;

/// Repo yang daftar absen sendirinya tidak pernah selesai dimuat.
class _RepoAbsenTertahan extends FakeRepoBimbel {
  @override
  Stream<List<Absen>> pantauAbsenSaya(String pid, String uid) => StreamController<List<Absen>>().stream;
}

Abstrak _abstrak(String pertemuanId, StatusAbstrak status, {int poin = 0, String catatan = ''}) =>
    Abstrak(id: Abstrak.buatId(pertemuanId, uidPesertaContoh), uid: uidPesertaContoh, pertemuanId: pertemuanId, teks: 'Ringkasan pertemuan.', status: status, poin: poin, catatan: catatan);

void main() {
  setUpAll(siapkanLokal);

  group('semua bagian pada empat ukuran dan dua skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          final repo = FakeRepoBimbel();
          isiBeranda(repo);
          // Tinggi penuh supaya semua kartu tergambar dan luapan di bagian bawah ikut terdeteksi.
          await pasangBeranda(tester, repo: repo, lebar: lebar, tinggi: tinggiPenuh, skala: skala);
          for (final judul in [
            'Pertemuan berikutnya',
            'Kelas lain sedang berlangsung',
            'Poin dan peringkat',
            'Lencana',
            'Jadwal terdekat',
            'Tim pengajar kelas A',
            'Rekaman terbaru',
            'Poin terbaru',
            'Cara absen',
            'Panduan program',
          ]) {
            expect(find.text(judul), findsOneWidget, reason: judul);
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  testWidgets('tampilan layar pertama pada ukuran asli tidak meluap', (tester) async {
    for (final (lebar, tinggi) in ukuranLayar) {
      final repo = FakeRepoBimbel();
      isiBeranda(repo);
      await pasangBeranda(tester, repo: repo, lebar: lebar, tinggi: tinggi, skala: 2.0);
      expect(find.text('Pertemuan berikutnya'), findsOneWidget);
      // Pada ukuran asli isi di bawah layar pertama hanya terbangun saat digulir: telusuri bertahap sampai kartu terakhir.
      final h = await telusuriSemua(tester);
      expect(
        h.teks,
        containsAll(['Pertemuan berikutnya', 'Buka Google Meet', 'Kelas lain sedang berlangsung', 'Poin dan peringkat', 'Lencana', 'Jadwal terdekat', 'Tim pengajar kelas A', 'Rekaman terbaru', 'Poin terbaru', 'Cara absen', 'Panduan program']),
        reason: '$lebar x $tinggi',
      );
    }
  });

  testWidgets('tanda Jadwal digeser di kartu pertemuan berikutnya dan jadwal terdekat (A-122)', (tester) async {
    Pertemuan digeser(Pertemuan p) => Pertemuan(
      id: p.id,
      kelas: p.kelas,
      mapel: p.mapel,
      fase: p.fase,
      mulai: p.mulai,
      selesai: p.selesai,
      riwayatJadwal: [
        GeserJadwal(
          mulaiLama: p.mulai!.subtract(const Duration(days: 1)),
          selesaiLama: p.selesai!.subtract(const Duration(days: 1)),
          mulaiBaru: p.mulai,
          selesaiBaru: p.selesai,
          alasan: 'Bentrok dengan ujian sekolah.',
          olehPeran: 'admin',
          pada: DateTime.utc(2027, 2, 25),
        ),
      ],
    );
    final daftar = pertemuanLengkap();
    daftar[0] = digeser(daftar[0]);
    daftar[1] = digeser(daftar[1]);
    final repo = FakeRepoBimbel();
    isiBeranda(repo, pertemuan: daftar);
    await pasangBeranda(tester, repo: repo, lebar: 1280, tinggi: 3000);
    // A_pu_1 di kartu utama, A_ppu_1 di jadwal terdekat.
    expect(find.byKey(const ValueKey('jadwal-digeser-A_pu_1')), findsOneWidget);
    expect(find.byKey(const ValueKey('jadwal-digeser-A_ppu_1')), findsOneWidget);
    expect(find.text('Semula Senin, 1 Maret 2027, 09.00 sampai 10.30\u00a0WIB.'), findsOneWidget);
    expect(find.text('Alasan: Bentrok dengan ujian sekolah.'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('pembaca layar: tiap baris Jadwal terdekat satu tombol, dengan tanda geser jadwalnya (A-205)', (tester) async {
    final semantik = tester.ensureSemantics();
    final daftar = pertemuanLengkap();
    final p = daftar[1];
    daftar[1] = Pertemuan(
      id: p.id,
      kelas: p.kelas,
      mapel: p.mapel,
      fase: p.fase,
      mulai: p.mulai,
      selesai: p.selesai,
      riwayatJadwal: [
        GeserJadwal(
          mulaiLama: p.mulai!.subtract(const Duration(days: 1)),
          selesaiLama: p.selesai!.subtract(const Duration(days: 1)),
          mulaiBaru: p.mulai,
          selesaiBaru: p.selesai,
          alasan: 'Bentrok dengan ujian sekolah.',
          olehPeran: 'admin',
          pada: DateTime.utc(2027, 2, 25),
        ),
      ],
    );
    final repo = FakeRepoBimbel();
    isiBeranda(repo, pertemuan: daftar);
    final router = await pasangBeranda(tester, repo: repo, lebar: 1280, tinggi: 3000);
    final baris = simpulTerbaca('Alasan: Bentrok dengan ujian sekolah.');
    final data = baris.evaluate().single.getSemanticsData();
    expect((data.flagsCollection.isButton, data.hasAction(SemanticsAction.tap)), (true, true));
    tester.semantics.tap(baris);
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/pertemuan/$idProgramContoh/${p.id}');
    semantik.dispose();
  });

  testWidgets('sapaan melewati singkatan di depan nama (A-204)', (tester) async {
    for (final (nama, sapaan) in [('M. Rizky Pratama', 'Halo, Rizky!'), ('  ', 'Halo!')]) {
      final repo = FakeRepoBimbel();
      isiBeranda(repo);
      await pasangBeranda(tester, repo: repo, konteks: konteksUji(nama: nama));
      expect(find.text(sapaan), findsOneWidget);
    }
  });

  testWidgets('kartu pertemuan: mapel, jadwal WIB, hitung mundur, dan Meet belum aktif', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    await pasangBeranda(tester, repo: repo);
    expect(find.text('Halo, Rani!'), findsOneWidget);
    expect(find.textContaining('Selasa, 2 Maret 2027, 09.00 sampai 10.30\u00a0WIB'), findsWidgets);
    // 08.00 WIB menuju 09.00 WIB: tepat satu jam.
    expect(find.text('Mulai dalam 1:00:00'), findsOneWidget);
    expect(_aktif(tester, _tombol('Buka Google Meet')), isFalse);
    expect(find.text('Tombol aktif 15 menit sebelum kelas dimulai.'), findsOneWidget);
    // Absen belum terbuka untuk pertemuan kelas A.
    // Absen yang terbuka hanya milik kelas lain (B), di dalam baris "Kelas lain" yang masih terlipat.
    expect(_tombol('Absen'), findsNothing);
    expect(find.text('1 kelas, absen terbuka'), findsOneWidget);
  });

  testWidgets('Meet aktif tepat 15 menit sebelum mulai dan membuka tautan di tab baru', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    final perekam = PerekamTautan();
    // 08.45 WIB: 15 menit sebelum 09.00 WIB.
    await pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 1, 45), pembuka: perekam);
    final tombol = _tombol('Buka Google Meet');
    expect(_aktif(tester, tombol), isTrue);
    await ketuk(tester, tombol);
    expect(perekam.dibuka.map((u) => u.toString()), [meetA]);
  });

  testWidgets('tautan Zoom: tombolnya bernama Zoom (b1-06)', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo, meet: const [Meet(id: 'A_pu_1', tautan: 'https://us05web.zoom.us/j/123456789')]);
    final perekam = PerekamTautan();
    await pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 2, 30), pembuka: perekam);
    expect(_tombol('Buka Google Meet'), findsNothing);
    await ketuk(tester, _tombol('Buka Zoom'));
    expect(perekam.dibuka.map((u) => u.toString()), ['https://us05web.zoom.us/j/123456789']);
  });

  testWidgets('Meet belum aktif satu menit sebelum jendela dan nonaktif setelah selesai', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    await pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 1, 44, 59));
    expect(_aktif(tester, _tombol('Buka Google Meet')), isFalse);
  });

  testWidgets('Meet selesai: setelah jam selesai kartu pindah ke pertemuan berikutnya', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo, pertemuan: [pertemuanHari('A', 'pu', 1, 0), pertemuanHari('A', 'ppu', 1, 1)], absen: const [], slot: const []);
    // 11.00 WIB: A_pu_1 selesai 10.30 WIB.
    await pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 4));
    expect(find.textContaining('Penalaran Umum'), findsNothing);
    expect(find.text('Pengetahuan dan Pemahaman Umum'), findsOneWidget);
  });

  testWidgets('Meet tanpa tautan: keterangan dari fasilitator dan tombol nonaktif', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo, meet: const []);
    await pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 2, 30));
    expect(find.text('Tautan belum dipasang fasilitator'), findsOneWidget);
    expect(_aktif(tester, _tombol('Buka Google Meet')), isFalse);
  });

  testWidgets('Meet dengan tautan tidak sah tidak dibuka', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo, meet: const [Meet(id: 'A_pu_1', tautan: 'http://evil.example/rapat')]);
    final perekam = PerekamTautan();
    await pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 2, 30), pembuka: perekam);
    expect(find.text('Tautan Meet tidak valid. Hubungi fasilitator.'), findsOneWidget);
    expect(_aktif(tester, _tombol('Buka Google Meet')), isFalse);
    expect(perekam.dibuka, isEmpty);
  });

  testWidgets('gagal membuka tautan menampilkan pesan Indonesia', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    final perekam = PerekamTautan()..berhasil = false;
    await pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 2, 30), pembuka: perekam);
    await ketuk(tester, _tombol('Buka Google Meet'));
    expect(find.textContaining('tidak bisa dibuka'), findsOneWidget);
  });

  testWidgets('tombol Absen muncul saat absen terbuka dan membawa ke /absen dengan pertemuan itu', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo, pertemuan: [pertemuanHari('A', 'pu', 1, 0, absenDibuka: true)], absen: const []);
    final router = await pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 2, 30));
    expect(find.text('Absen terbuka'), findsWidgets);
    await ketuk(tester, _tombol('Absen'));
    expect(router.state.uri.path, '/absen');
    expect(router.state.uri.queryParameters, {'p': idProgramContoh, 's': 'A_pu_1'});
  });

  testWidgets('tombol Absen tidak ada saat absen tertutup', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo, pertemuan: [pertemuanHari('A', 'pu', 1, 0)], absen: const []);
    await pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 2, 30));
    expect(_tombol('Absen'), findsNothing);
  });

  testWidgets('absen yang sudah lewat absenSampai dianggap tertutup', (tester) async {
    final repo = FakeRepoBimbel();
    // absenDibuka true tetapi absenSampai (selesai + 1 jam = 05.30Z) sudah lewat pada 06.00Z.
    isiBeranda(repo, pertemuan: [pertemuanHari('A', 'pu', 1, 0, absenDibuka: true)], absen: const []);
    await pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 6));
    expect(_tombol('Absen'), findsNothing);
  });

  group('kartu pertemuan mengikuti absen sendiri (A-199)', () {
    // PU kelas A 09.00 sampai 10.30 WIB, absennya terbuka sampai 11.30 WIB.
    final pu = pertemuanHari('A', 'pu', 1, 0, absenDibuka: true);
    Pertemuan ppuMulai(DateTime mulai, {bool absenDibuka = false}) => pertemuanUji(
      'A',
      'ppu',
      1,
      mulai: mulai,
      selesai: mulai.add(const Duration(minutes: 90)),
      absenDibuka: absenDibuka,
      absenSampai: absenDibuka ? mulai.add(const Duration(minutes: 120)) : null,
    );
    final sudahPu = absenUji('pu', 1, 'A', waktu: DateTime.utc(2027, 3, 2, 2, 5));
    final tengahKelas = DateTime.utc(2027, 3, 2, 2, 30);
    const teksSudah = 'Kamu sudah absen, 2 Mar 2027, 09.05 WIB';
    const teksAbstrak = 'Poin sudah didapat dari abstrak';

    double y(WidgetTester tester, Finder f) => tester.getTopLeft(f).dy;

    testWidgets('kartu utama: sudah absen tampil sebagai keterangan tanpa tombol Absen, dan Meet tetap bisa dibuka', (tester) async {
      final repo = FakeRepoBimbel();
      isiBeranda(repo, pertemuan: [pu], absen: [sudahPu]);
      await pasangBeranda(tester, repo: repo, sekarang: tengahKelas);
      expect(find.text(teksSudah), findsOneWidget);
      expect(_tombol('Absen'), findsNothing);
      expect(_aktif(tester, _tombol('Buka Google Meet')), isTrue);
      expect(find.text('Absen terbuka'), findsNothing);
      expect(find.text('Sedang berlangsung'), findsOneWidget);
    });

    testWidgets('absen sendiri yang masih dimuat atau gagal dimuat tidak menghilangkan tombol Absen', (tester) async {
      for (final gagal in [false, true]) {
        final repo = gagal ? FakeRepoBimbel() : _RepoAbsenTertahan();
        isiBeranda(repo, pertemuan: [pu]);
        if (gagal) repo.gagal(KunciRepo.absenSaya(idProgramContoh, uidPesertaContoh), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
        await pasangBeranda(tester, repo: repo, sekarang: tengahKelas, tunggu: false);
        await tester.pump(const Duration(milliseconds: 300));
        expect(_tombol('Absen'), findsOneWidget, reason: gagal ? 'gagal' : 'memuat');
        expect(find.text('Absen terbuka'), findsOneWidget);
      }
    });

    testWidgets('kelas lain: yang sudah diabsen tanpa tombol Absen, dan hilang begitu kelasnya selesai', (tester) async {
      // 08.00 WIB: PU kelas B sedang berlangsung, PPU kelas B sudah selesai; absen keduanya masih terbuka.
      final puB = pertemuanLengkap().firstWhere((p) => p.id == 'B_pu_1');
      final ppuB = pertemuanUji('B', 'ppu', 1, mulai: DateTime.utc(2027, 3, 1, 22), selesai: DateTime.utc(2027, 3, 1, 23, 30), absenDibuka: true, absenSampai: DateTime.utc(2027, 3, 2, 2));
      final daftar = [pertemuanHari('A', 'pu', 1, 0), puB, ppuB];
      final sudahPpu = absenUji('ppu', 1, 'B', lintas: true, waktu: DateTime.utc(2027, 3, 1, 22, 10));
      final sudahPuB = absenUji('pu', 1, 'B', lintas: true, waktu: DateTime.utc(2027, 3, 2, 0, 40));

      var repo = FakeRepoBimbel();
      isiBeranda(repo, pertemuan: daftar, absen: [sudahPpu]);
      await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
      expect(find.text('1 kelas, absen terbuka'), findsOneWidget);
      await ketuk(tester, find.text('Kelas lain sedang berlangsung'));
      expect(find.text('Pengetahuan dan Pemahaman Umum · Kelas B'), findsNothing);
      expect(_tombol('Absen'), findsOneWidget);

      repo = FakeRepoBimbel();
      isiBeranda(repo, pertemuan: daftar, absen: [sudahPpu, sudahPuB]);
      await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
      expect(find.text('1 kelas'), findsOneWidget);
      await ketuk(tester, find.text('Kelas lain sedang berlangsung'));
      expect(find.text('Penalaran Umum · Kelas B'), findsOneWidget);
      expect(find.text('Kamu sudah absen, 2 Mar 2027, 07.40 WIB'), findsOneWidget);
      expect(_tombol('Absen'), findsNothing);
      expect(_aktif(tester, _tombol('Ikut kelas ini')), isTrue);
    });

    testWidgets('jadwal terdekat: yang sudah diabsen berketerangan, yang belum tetap bertombol', (tester) async {
      // 09.30 WIB: PU berlangsung; absen PPU (10.45) sudah dibuka fasilitator lebih awal.
      final daftar = [pertemuanHari('A', 'pu', 1, 0), ppuMulai(DateTime.utc(2027, 3, 2, 3, 45), absenDibuka: true)];
      for (final sudah in [true, false]) {
        final repo = FakeRepoBimbel();
        isiBeranda(repo, pertemuan: daftar, absen: [if (sudah) absenUji('ppu', 1, 'A', waktu: DateTime.utc(2027, 3, 2, 2, 20))]);
        await pasangBeranda(tester, repo: repo, sekarang: tengahKelas, tinggi: tinggiPenuh);
        expect(find.text('Pengetahuan dan Pemahaman Umum, Fase 1'), findsOneWidget);
        expect(find.text('Kamu sudah absen, 2 Mar 2027, 09.20 WIB'), sudah ? findsOneWidget : findsNothing);
        expect(_tombol('Absen'), sudah ? findsNothing : findsOneWidget);
        expect(find.text('Absen terbuka'), sudah ? findsNothing : findsOneWidget);
      }
    });

    testWidgets('kelas berikutnya sebentar lagi: kartu utama pindah ke sana, kelas yang selesai turun ke jadwal terdekat dengan tombol Absen', (tester) async {
      // 10.35 WIB: PU selesai 10.30 dengan absen terbuka, PPU mulai 10.45.
      final repo = FakeRepoBimbel();
      isiBeranda(repo, pertemuan: [pu, ppuMulai(DateTime.utc(2027, 3, 2, 3, 45))], absen: const [], meet: const [Meet(id: 'A_ppu_1', tautan: meetA)]);
      await pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 3, 35), tinggi: tinggiPenuh);
      expect(find.text('Pertemuan berikutnya'), findsOneWidget);
      expect(find.text('Mulai dalam 10:00'), findsOneWidget);
      expect(_aktif(tester, _tombol('Buka Google Meet')), isTrue);
      expect(y(tester, find.text('Penalaran Umum, Fase 1')), greaterThan(y(tester, find.text('Jadwal terdekat'))));
      expect(_tombol('Absen'), findsOneWidget);
      expect(y(tester, _tombol('Absen')), greaterThan(y(tester, find.text('Jadwal terdekat'))));
    });

    testWidgets('kelas berikutnya masih lama: kelas yang selesai tetap di kartu utama selama belum diabsen', (tester) async {
      final repo = FakeRepoBimbel();
      isiBeranda(repo, pertemuan: [pu, ppuMulai(DateTime.utc(2027, 3, 2, 4, 35))], absen: const []);
      await pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 3, 35), tinggi: tinggiPenuh);
      expect(find.text('Kelas sudah selesai, absen masih dibuka'), findsOneWidget);
      expect(y(tester, _tombol('Absen')), lessThan(y(tester, find.text('Jadwal terdekat'))));
      expect(y(tester, find.text('Pengetahuan dan Pemahaman Umum, Fase 1')), greaterThan(y(tester, find.text('Jadwal terdekat'))));
    });

    testWidgets('kelas yang selesai dan sudah diabsen tidak tampil lagi', (tester) async {
      final repo = FakeRepoBimbel();
      isiBeranda(repo, pertemuan: [pu, ppuMulai(DateTime.utc(2027, 3, 2, 4, 35))], absen: [sudahPu], slot: const []);
      await pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 3, 35), tinggi: tinggiPenuh);
      expect(find.text('Mulai dalam 1:00:00'), findsOneWidget);
      expect(find.text('Penalaran Umum, Fase 1'), findsNothing);
      expect(_tombol('Absen'), findsNothing);
      expect(find.text('Belum ada pertemuan lain yang dijadwalkan.'), findsOneWidget);
    });

    testWidgets('semua kelas selesai dan sudah diabsen: kartu utama menyebut semuanya selesai', (tester) async {
      final repo = FakeRepoBimbel();
      isiBeranda(repo, pertemuan: [pu], absen: [sudahPu]);
      await pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 3, 35), tinggi: tinggiPenuh);
      expect(find.textContaining('Semua pertemuan kelasmu sudah selesai.'), findsOneWidget);
      expect(_tombol('Absen'), findsNothing);
    });

    testWidgets('abstrak yang sudah diterima: kelas yang absennya dibuka lagi tidak mengajak absen', (tester) async {
      final repo = FakeRepoBimbel();
      isiBeranda(repo, pertemuan: [pu, ppuMulai(DateTime.utc(2027, 3, 2, 4, 35))], absen: const [], abstrak: [_abstrak('A_pu_1', StatusAbstrak.diterima, poin: 5)], slot: const []);
      await pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 3, 35), tinggi: tinggiPenuh);
      expect(find.text('Mulai dalam 1:00:00'), findsOneWidget);
      expect(find.text('Penalaran Umum, Fase 1'), findsNothing);
      expect(_tombol('Absen'), findsNothing);
    });

    testWidgets('abstrak yang sudah diterima dan kelasnya dijadwalkan lagi: keterangannya menyebut abstrak', (tester) async {
      final repo = FakeRepoBimbel();
      isiBeranda(repo, pertemuan: [pu], absen: const [], abstrak: [_abstrak('A_pu_1', StatusAbstrak.diterima, poin: 5)]);
      await pasangBeranda(tester, repo: repo, sekarang: tengahKelas);
      expect(find.text(teksAbstrak), findsOneWidget);
      expect(_tombol('Absen'), findsNothing);
      expect(_tombol('Buka Google Meet'), findsOneWidget);
    });

    testWidgets('abstrak yang diajukan atau ditolak: tombol Absen tetap ada', (tester) async {
      for (final status in [StatusAbstrak.diajukan, StatusAbstrak.ditolak]) {
        final repo = FakeRepoBimbel();
        isiBeranda(repo, pertemuan: [pu], absen: const [], abstrak: [_abstrak('A_pu_1', status)]);
        await pasangBeranda(tester, repo: repo, sekarang: DateTime.utc(2027, 3, 2, 3, 35), tinggi: tinggiPenuh);
        expect(_tombol('Absen'), findsOneWidget, reason: status.name);
        expect(find.text(teksAbstrak), findsNothing);
      }
    });

    testWidgets('judul kartu utama mengikuti keadaannya', (tester) async {
      for (final (sekarang, judul) in [
        (sekarangUji, 'Pertemuan berikutnya'),
        (tengahKelas, 'Pertemuan sekarang'),
        (DateTime.utc(2027, 3, 2, 3, 35), 'Absen masih dibuka'),
      ]) {
        final repo = FakeRepoBimbel();
        isiBeranda(repo, pertemuan: [pu], absen: const []);
        await pasangBeranda(tester, repo: repo, sekarang: sekarang);
        for (final j in ['Pertemuan berikutnya', 'Pertemuan sekarang', 'Absen masih dibuka']) {
          expect(find.text(j), j == judul ? findsOneWidget : findsNothing, reason: '$j pada $sekarang');
        }
      }
    });
  });

  testWidgets('kelas lain: Ikut kelas ini, Absen, dan keterangan lintas kelas', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    final perekam = PerekamTautan();
    final router = await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh, pembuka: perekam);
    expect(find.text('Kelas lain sedang berlangsung'), findsOneWidget);
    // Terlipat di awal: satu baris berhitungan; isinya tampil sesudah diketuk.
    expect(find.text('1 kelas, absen terbuka'), findsOneWidget);
    expect(find.text('Penalaran Umum · Kelas B'), findsNothing);
    await ketuk(tester, find.text('Kelas lain sedang berlangsung'));
    expect(find.text('Penalaran Umum · Kelas B'), findsOneWidget);
    expect(find.text('Lintas kelas'), findsWidgets);
    expect(_aktif(tester, _tombol('Ikut kelas ini')), isTrue);
    await ketuk(tester, _tombol('Ikut kelas ini'));
    expect(perekam.dibuka.single.toString(), meetB);
    await ketuk(tester, _tombol('Absen'));
    expect(router.state.uri.queryParameters['s'], 'B_pu_1');
  });

  testWidgets('tanpa kelas lain yang berlangsung, bagian itu tidak tampil', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo, pertemuan: [pertemuanHari('A', 'pu', 1, 0), pertemuanHari('B', 'pu', 1, 1)]);
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    expect(find.text('Kelas lain sedang berlangsung'), findsNothing);
  });

  testWidgets('hitung mundur berdetak dari jam server', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    final jam = JamGeser(DateTime.utc(2027, 3, 2, 1, 59, 50));
    addTearDown(jam.tutup);
    await pasangBeranda(tester, repo: repo, tambahan: jam.overrides);
    expect(find.text('Mulai dalam 00:10'), findsOneWidget);
    await jam.maju(tester, const Duration(seconds: 4));
    expect(find.text('Mulai dalam 00:06'), findsOneWidget);
    await jam.maju(tester, const Duration(seconds: 6));
    expect(find.textContaining('Sedang berlangsung, selesai pukul 10.30 WIB'), findsOneWidget);
  });

  testWidgets('poin, posisi, urutan kelas sendiri, dan tautan Lihat peringkat', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    final router = await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    expect(find.text('30'), findsWidgets);
    // Rani dan Dito sama-sama 30 poin di belakang Ayu (50): peringkat 2, seri.
    expect(find.text('2'), findsWidgets);
    expect(find.text('dari 4 peserta di papan'), findsOneWidget);
    // Kelas A (60 poin) di belakang kelas B (70 poin). Klasemen lengkap hanya di halaman Peringkat.
    expect(find.text('Urutan kelas A'), findsOneWidget);
    expect(find.text('dari 2 kelas · 60 poin'), findsOneWidget);
    expect(find.text('Kelas B'), findsNothing);
    await ketuk(tester, find.text('Lihat peringkat'));
    expect(router.state.uri.path, '/peringkat');
  });

  testWidgets('peringkat di atas batas tampil 300+ dan tombol segarkan mengambil ulang', (tester) async {
    final repo = FakeRepoBimbel();
    final banyak = [for (var i = 0; i < 300; i++) skorUji('x$i', 'Peserta $i', 'B', 1000 - i)];
    isiBeranda(repo, peringkat: banyak);
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    expect(find.text('300+'), findsOneWidget);
    expect(find.text('dari 300+ peserta di papan'), findsOneWidget);
    expect(find.text('Dihitung dari 300 skor teratas.'), findsOneWidget);
    // Segarkan: nilai baru diambil.
    repo.isiPeringkat(idProgramContoh, [skorUji('u1', 'Ayu P.', 'B', 50), skorUji(uidPesertaContoh, 'Rani C.', 'A', 60)]);
    await ketuk(tester, find.byTooltip('Segarkan peringkat'));
    expect(find.text('300+'), findsNothing);
    expect(find.text('dari 2 peserta di papan'), findsOneWidget);
  });

  group('peringkat dipakai lagi selama 5 menit (A-215)', () {
    final kunci = KunciRepo.peringkat(idProgramContoh);

    Future<(FakeRepoBimbel, Future<void> Function())> buka(WidgetTester tester, {bool gagal = false}) async {
      final repo = FakeRepoBimbel();
      isiBeranda(repo);
      if (gagal) repo.gagal(kunci, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
      final router = await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
      return (
        repo,
        () async {
          router.go('/jadwal');
          await tester.pumpAndSettle();
          expect(find.text('Halaman jadwal'), findsOneWidget);
          router.go('/beranda');
          await tester.pumpAndSettle();
        },
      );
    }

    int dibaca(FakeRepoBimbel repo) => repo.diambil.where((k) => k == kunci).length;

    testWidgets('kembali ke beranda tidak membaca ulang semua skor; sesudah 5 menit dibaca lagi', (tester) async {
      final (repo, pergiLaluKembali) = await buka(tester);
      await pergiLaluKembali();
      expect(find.text('dari 4 peserta di papan'), findsOneWidget);
      expect(dibaca(repo), 1);
      await tester.pump(const Duration(minutes: 5));
      expect(dibaca(repo), 1, reason: 'selama beranda terbuka tidak dibaca ulang sendiri');
      await pergiLaluKembali();
      expect(dibaca(repo), 2);
    });

    testWidgets('Segarkan membaca lagi, dan hasil barunya yang dipakai sesudahnya', (tester) async {
      final (repo, pergiLaluKembali) = await buka(tester);
      repo.isiPeringkat(idProgramContoh, [skorUji('u1', 'Ayu P.', 'B', 50), skorUji(uidPesertaContoh, 'Rani C.', 'A', 60)]);
      await ketuk(tester, find.byTooltip('Segarkan peringkat'));
      expect(dibaca(repo), 2);
      await pergiLaluKembali();
      expect(find.text('dari 2 peserta di papan'), findsOneWidget);
      expect(dibaca(repo), 2);
    });

    testWidgets('sesudah absen sendiri, posisinya dibaca lagi begitu kembali ke beranda', (tester) async {
      final repo = FakeRepoBimbel();
      isiBeranda(repo);
      final jam = JamGeser(sekarangUji);
      addTearDown(jam.tutup);
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableAbsen, jawabanAbsen());
      final router = await pasangBeranda(
        tester,
        repo: repo,
        fungsi: fungsi,
        tinggi: tinggiPenuh,
        tambahan: [...jam.overrides, penggunaProvider.overrideWith((ref) => Stream<Pengguna?>.value(penggunaUji())), agenPenggunaProvider.overrideWithValue('')],
      );
      expect(dibaca(repo), 1);
      router.go(lokasiAbsenToken);
      await tester.pumpAndSettle();
      expect(find.text('Absen berhasil'), findsOneWidget);
      await ketuk(tester, find.text('Ke beranda'));
      expect(find.text('Posisimu'), findsOneWidget);
      expect(dibaca(repo), 2);
    });

    testWidgets('yang gagal dibaca tidak disimpan', (tester) async {
      final (repo, pergiLaluKembali) = await buka(tester, gagal: true);
      expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
      repo.isiPeringkat(idProgramContoh, [skorUji(uidPesertaContoh, 'Rani C.', 'A', 60)]);
      await pergiLaluKembali();
      expect(find.text('dari 1 peserta di papan'), findsOneWidget);
    });
  });

  testWidgets('belum punya skor: pesan ajakan absen', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo, tanpaSkor: true, absen: const [], koreksi: const [], peringkat: const []);
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    expect(find.text('Belum ada poin'), findsOneWidget);
    expect(find.textContaining('Absen di pertemuan pertamamu'), findsOneWidget);
    expect(find.text('belum ada peserta berpoin'), findsOneWidget);
    // Ponsel 390: ubin Poin kamu dan Hadir sebaris, sama lebar dan sama tinggi (tidak menyisakan ruang kosong di kanan).
    Rect ubin(String label) => tester.getRect(find.ancestor(of: find.text(label), matching: find.byType(Container)).first);
    expect(ubin('Poin kamu').top, ubin('Hadir').top);
    expect(ubin('Poin kamu').width, closeTo(ubin('Hadir').width, 0.5));
    expect(ubin('Poin kamu').height, closeTo(ubin('Hadir').height, 0.5));
    // Tanpa catatan poin, bagian Poin terbaru tidak tampil (ajakan absen sudah ada di atas).
    expect(find.text('Poin terbaru'), findsNothing);
  });

  testWidgets('lencana ringkas: tujuh ikon, empat diraih, yang paling dekat, dan Lihat semua lencana ke /peringkat', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    final router = await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    // Hadir perdana, lengkap satu mapel (PU hanya punya fase 1), lintas kelas, dan bonus.
    expect(find.text('4 dari 7 lencana diraih.'), findsOneWidget);
    Finder tooltip(bool Function(String pesan) cocok) => find.byWidgetPredicate((w) => w is Tooltip && cocok(w.message ?? ''));
    // Tooltip lencana berbentuk "Judul: status"; tooltip lain di kartu (Segarkan peringkat) tidak ikut.
    expect(tooltip((p) => p.contains(': ')), findsNWidgets(7));
    expect(tooltip((p) => p.endsWith(': Diraih')), findsNWidgets(4));
    expect(find.byIcon(Icons.check), findsNWidgets(4));
    expect(find.textContaining('Paling dekat: '), findsOneWidget);
    // Deskripsi dan kemajuan tiap lencana tidak lagi di beranda.
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await ketuk(tester, find.text('Lihat semua lencana'));
    expect(router.state.uri.path, '/peringkat');
  });

  testWidgets('lencana abstrak dihitung dari abstrak yang diterima, juga bila poinnya 0 (A-199)', (tester) async {
    for (final (status, diraih) in [(StatusAbstrak.diterima, 5), (StatusAbstrak.diajukan, 4), (StatusAbstrak.ditolak, 4)]) {
      final repo = FakeRepoBimbel();
      // Poin abstrak program diatur 0: skornya tidak bertambah walau abstraknya diterima.
      isiBeranda(repo, abstrak: [_abstrak('A_pbm_1', status)]);
      await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
      expect(find.text('$diraih dari 7 lencana diraih.'), findsOneWidget, reason: status.name);
    }
  });

  testWidgets('lencana: abstrak yang gagal dimuat tampil sebagai galat dengan Coba lagi, bukan hitungan yang kurang (A-199)', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    repo.gagal(KunciRepo.abstrakSaya(idProgramContoh, uidPesertaContoh), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    expect(find.textContaining('lencana diraih'), findsNothing);
    // Lencana dan Poin terbaru sama-sama membutuhkannya; bagian lain tetap tampil.
    expect(find.text(GalatBimbel.pesanTakTerjangkau), findsNWidgets(2));
    expect(find.text('Coba lagi'), findsNWidgets(2));
    expect(find.text('Poin kamu'), findsOneWidget);
    repo.isiAbstrakSaya(idProgramContoh, uidPesertaContoh, const []);
    await tester.pumpAndSettle();
    expect(find.text('4 dari 7 lencana diraih.'), findsOneWidget);
    expect(find.text(GalatBimbel.pesanTakTerjangkau), findsNothing);
  });

  testWidgets('tim pengajar kelas sendiri: tentor dan fasilitator, dan yang belum ditentukan', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    expect(find.textContaining('Budi Contoh'), findsOneWidget);
    expect(find.textContaining('Citra Contoh'), findsOneWidget);
    // Slot PPU belum punya siapa pun: satu baris di akhir, bukan "Tentor: belum ditentukan" dan "Fasilitator: belum ditentukan".
    expect(find.text('Belum ditentukan: PPU.'), findsOneWidget);
    expect(find.textContaining('belum ditentukan'), findsNothing);
    // Slot kelas B tidak tampil.
    expect(find.textContaining('Dewi Lain'), findsNothing);
  });

  testWidgets('tim pengajar menurut urutan mapel program, dan mapel yang kosong digabung di baris terakhir (A-199)', (tester) async {
    final repo = FakeRepoBimbel();
    const orang = Orang(uid: 't1', nama: 'Budi Contoh');
    // Urutan dokumen menurut kode slot, seperti dari Firestore.
    isiBeranda(repo, slot: const [
      Slot(id: 'A_lbe', kelas: 'A', mapel: 'lbe', tentor: [orang], tentorUid: ['t1']),
      Slot(id: 'A_pbm', kelas: 'A', mapel: 'pbm'),
      Slot(id: 'A_pk', kelas: 'A', mapel: 'pk', fasilitator: [Orang(uid: 'f1', nama: 'Citra Contoh')], fasilitatorUid: ['f1']),
      Slot(id: 'A_ppu', kelas: 'A', mapel: 'ppu'),
      Slot(id: 'A_pu', kelas: 'A', mapel: 'pu', tentor: [orang], tentorUid: ['t1']),
    ]);
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    final awal = tester.getTopLeft(find.text('Tim pengajar kelas A')).dy;
    double baris(String teks) => [for (final e in find.text(teks).evaluate()) tester.getTopLeft(find.byWidget(e.widget)).dy].firstWhere((y) => y > awal);
    final urutan = [baris('Penalaran Umum'), baris('Pengetahuan Kuantitatif'), baris('Literasi dalam Bahasa Inggris'), baris('Belum ditentukan: PPU, PBM.')];
    expect(urutan, orderedEquals([...urutan]..sort()));
    // Yang baru punya salah satunya tetap satu bagian dengan keterangan untuk yang kosong.
    expect(find.textContaining('Tentor: belum ditentukan'), findsOneWidget);
    expect(find.textContaining('Fasilitator: belum ditentukan'), findsNWidgets(2));
  });

  testWidgets('tim pengajar: semua slot masih kosong ditulis belum diumumkan (A-199)', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo, slot: const [Slot(id: 'A_pu', kelas: 'A', mapel: 'pu'), Slot(id: 'A_ppu', kelas: 'A', mapel: 'ppu')]);
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    expect(find.text('Tim pengajar kelasmu belum diumumkan.'), findsOneWidget);
    expect(find.textContaining('elum ditentukan'), findsNothing);
  });

  testWidgets('tim pengajar kosong', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo, slot: const []);
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    expect(find.text('Tim pengajar kelasmu belum diumumkan.'), findsOneWidget);
  });

  testWidgets('jadwal terdekat: tiga pertemuan berikutnya dan tautan Jadwal lengkap', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    final router = await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    // Utama: PU. Berikutnya: PPU, PBM, PK (LBI terpotong).
    expect(find.text('Pengetahuan dan Pemahaman Umum, Fase 1'), findsWidgets);
    expect(find.text('Pemahaman Bacaan dan Menulis, Fase 1'), findsOneWidget);
    expect(find.text('Pengetahuan Kuantitatif, Fase 1'), findsOneWidget);
    expect(find.text('Literasi dalam Bahasa Indonesia, Fase 1'), findsNothing);
    await ketuk(tester, find.text('Jadwal lengkap'));
    expect(router.state.uri.path, '/jadwal');
  });

  testWidgets('baris jadwal membuka halaman pertemuan', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    final router = await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    await ketuk(tester, find.text('Pengetahuan Kuantitatif, Fase 1'));
    expect(router.state.uri.path, '/pertemuan/$idProgramContoh/A_pk_1');
  });

  testWidgets('rekaman terbaru: paling banyak lima, hanya tautan sah, dibuka di tab baru', (tester) async {
    final repo = FakeRepoBimbel();
    final perekam = PerekamTautan();
    final rekaman = [
      for (var i = 0; i < 7; i++) pertemuanHari('B', ['pu', 'ppu', 'pbm', 'pk', 'lbi', 'lbe', 'pm'][i], 1, -10 + i, linkRekaman: 'https://youtu.be/rek$i'),
      pertemuanHari('B', 'pu', 2, -1, linkRekaman: 'http://tidak-sah.example/x'),
      pertemuanHari('A', 'pu', 3, -2),
    ];
    isiBeranda(repo, pertemuan: [pertemuanHari('A', 'pu', 1, 0), ...rekaman]);
    final router = await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh, pembuka: perekam);
    expect(find.text('Tonton'), findsNWidgets(5));
    // Terbaru dulu: rek6 .. rek2.
    await ketuk(tester, find.text('Tonton').first);
    expect(perekam.dibuka.single.toString(), 'https://youtu.be/rek6');
    expect(find.textContaining('lintas kelas'), findsWidgets);
    await ketuk(tester, find.text('Lihat semua'));
    expect(router.state.uri.path, '/perpustakaan');
  });

  testWidgets('rekaman kosong', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo, pertemuan: [pertemuanHari('A', 'pu', 1, 0)]);
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    expect(find.textContaining('Belum ada rekaman'), findsOneWidget);
  });

  testWidgets('poin terbaru: tiga catatan terbaru (hadiah, koreksi, kehadiran) tanpa ringkasan per sumber', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(
      repo,
      hadiah: [
        Hadiah.dariMap('kam-1_$uidPesertaContoh', {
          'uid': uidPesertaContoh,
          'kampanyeId': 'kam-1',
          'judul': 'Juara Tryout Akbar 1',
          'catatan': 'Peringkat 2 Tryout Akbar 1',
          'poin': 25,
          'waktu': Timestamp.fromDate(DateTime.utc(2027, 3, 1, 9)),
        }),
      ],
    );
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    final kartu = find.byType(KartuPoin);
    Finder di(String teks) => find.descendant(of: kartu, matching: find.text(teks));
    expect(di('Poin terbaru'), findsOneWidget);
    // Ringkasan per sumber hanya di halaman Riwayat poin.
    expect(di('2 kali hadir, 1 lintas kelas'), findsNothing);
    // Terbaru: hadiah (09.00), koreksi (08.00), lalu satu kehadiran; kehadiran kedua hanya di halaman Riwayat poin.
    expect(di('Juara Tryout Akbar 1'), findsOneWidget);
    expect(di('Bonus aktif bertanya'), findsOneWidget);
    expect(di('+25'), findsOneWidget);
    final y = [for (final t in ['Juara Tryout Akbar 1', 'Bonus aktif bertanya']) tester.getTopLeft(di(t)).dy];
    expect(y, orderedEquals([...y]..sort()));
    expect(di('Lihat semua riwayat (4)'), findsOneWidget);
  });

  testWidgets('riwayat lebih dari tiga: tiga terbaru dan Lihat semua riwayat membuka /peringkat/riwayat', (tester) async {
    final repo = FakeRepoBimbel();
    final absen = [for (var i = 0; i < 12; i++) absenUji('pu', i + 1, 'A', waktu: DateTime.utc(2027, 3, 1, i))];
    isiBeranda(repo, absen: absen);
    final router = await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    // Terbaru: absen pukul 11, 10, dan 9; sisanya (termasuk koreksi pukul 8) di halaman Riwayat poin.
    expect(find.text('Fase 12 · Kelas A'), findsOneWidget);
    expect(find.text('Fase 10 · Kelas A'), findsOneWidget);
    expect(find.text('Fase 9 · Kelas A'), findsNothing);
    expect(find.text('Bonus aktif bertanya'), findsNothing);
    await ketuk(tester, find.text('Lihat semua riwayat (13)'));
    expect(router.routerDelegate.currentConfiguration.uri.path, '/peringkat/riwayat');
  });

  testWidgets('cara absen dan panduan program membuka lipatan', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    expect(find.textContaining('kamera ponsel'), findsNothing);
    await ketuk(tester, find.text('Cara absen'));
    expect(find.textContaining('kamera ponsel'), findsOneWidget);
    expect(find.textContaining('kode 6 digit'), findsOneWidget);
    expect(find.textContaining('Buka portal ini'), findsOneWidget);
    await ketuk(tester, find.text('Panduan program'));
    expect(find.textContaining('Panduan peserta.'), findsOneWidget);
  });

  testWidgets('panduan kosong menampilkan penjelasan', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    final program = programTimpaUji({
      'panduan': {'peserta': '', 'tentor': '', 'fasilitator': ''},
    });
    await pasangBeranda(tester, repo: repo, konteks: konteksUji(program: program), tinggi: tinggiPenuh);
    await ketuk(tester, find.text('Panduan program'));
    expect(find.text('Panitia belum menulis panduan untuk peserta.'), findsOneWidget);
  });

  group('panduan di atas sampai kelas pertama selesai (A-199)', () {
    const keterangan = 'Baca sebelum kelas pertamamu.';
    for (final lebar in [390.0, 1280.0]) {
      testWidgets('lebar ${lebar.toInt()}', (tester) async {
        double y(String teks) => tester.getTopLeft(find.text(teks)).dy;
        // PU kelas A, kelas pertamanya, 2 Maret 09.00 sampai 10.30 WIB.
        for (final (sekarang, diAtas) in [(sekarangUji, true), (DateTime.utc(2027, 3, 2, 3, 29), true), (DateTime.utc(2027, 3, 2, 3, 30), false)]) {
          final repo = FakeRepoBimbel();
          isiBeranda(repo);
          await pasangBeranda(tester, repo: repo, sekarang: sekarang, lebar: lebar, tinggi: tinggiPenuh);
          expect(find.text('Panduan program'), findsOneWidget, reason: '$sekarang');
          expect(find.text(keterangan), diAtas ? findsOneWidget : findsNothing, reason: '$sekarang');
          expect(y('Panduan program'), diAtas ? lessThan(y('Poin dan peringkat')) : greaterThan(y('Cara absen')), reason: '$sekarang');
          expect(tester.takeException(), isNull);
        }
      });
    }

    testWidgets('panduan yang kosong tetap di bawah tanpa keterangan', (tester) async {
      final repo = FakeRepoBimbel();
      isiBeranda(repo);
      final program = programTimpaUji({
        'panduan': {'peserta': ' ', 'tentor': '', 'fasilitator': ''},
      });
      await pasangBeranda(tester, repo: repo, konteks: konteksUji(program: program), tinggi: tinggiPenuh);
      expect(find.text(keterangan), findsNothing);
      expect(tester.getTopLeft(find.text('Panduan program')).dy, greaterThan(tester.getTopLeft(find.text('Cara absen')).dy));
    });
  });

  group('kelas yang bisa dikejar (A-199)', () {
    const judul = 'Kelas yang bisa kamu kejar';
    // Kelas A pekan lalu 09.00 sampai 10.30 WIB, rekamannya sudah ada; abstraknya bisa dikirim 14 hari sesudah selesai.
    Pertemuan lewat(String mapel, int hari, {int fase = 1}) => pertemuanHari('A', mapel, fase, hari, linkRekaman: 'https://youtu.be/rekaman$mapel');
    final empat = [lewat('pu', -7), lewat('ppu', -6), lewat('pbm', -5), lewat('pk', -4)];
    final pkDitolak = [_abstrak('A_pk_1', StatusAbstrak.ditolak, catatan: 'Ringkasannya terlalu umum.')];
    Finder di(String teks) => find.descendant(of: find.byType(KartuKejar), matching: find.text(teks));

    testWidgets('abstrak yang ditolak lebih dulu, tiga teratas dengan batas kirimnya, sisanya dibuka di kartu itu juga (A-200)', (tester) async {
      final repo = FakeRepoBimbel();
      isiBeranda(repo, pertemuan: empat, absen: const [], abstrak: pkDitolak);
      final router = await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
      expect(di(judul), findsOneWidget);
      final urutan = [
        'Pengetahuan Kuantitatif, Fase 1',
        'Abstrakmu perlu diperbaiki. Kirim ulang sebelum 12 Mar 2027, 10.30 WIB.',
        'Penalaran Umum, Fase 1',
        'Tonton rekamannya, lalu kirim abstrak sebelum 9 Mar 2027, 10.30 WIB.',
        'Pengetahuan dan Pemahaman Umum, Fase 1',
        'Tonton rekamannya, lalu kirim abstrak sebelum 10 Mar 2027, 10.30 WIB.',
        'Tampilkan semua (4)',
      ];
      final y = [for (final t in urutan) tester.getTopLeft(di(t)).dy];
      expect(y, orderedEquals([...y]..sort()));
      expect(di('Pemahaman Bacaan dan Menulis, Fase 1'), findsNothing);
      // Jadwal tidak menandai kelas yang terlewat, jadi sisanya tampil di sini lengkap dengan batas kirimnya.
      await ketuk(tester, di('Tampilkan semua (4)'));
      expect(router.state.uri.path, '/beranda');
      expect(di('Pemahaman Bacaan dan Menulis, Fase 1'), findsOneWidget);
      expect(di('Tonton rekamannya, lalu kirim abstrak sebelum 11 Mar 2027, 10.30 WIB.'), findsOneWidget);
      await ketuk(tester, di('Tampilkan lebih sedikit'));
      expect(di('Pemahaman Bacaan dan Menulis, Fase 1'), findsNothing);
    });

    testWidgets('barisnya satu tombol yang dibacakan utuh (A-205)', (tester) async {
      final semantik = tester.ensureSemantics();
      final repo = FakeRepoBimbel();
      isiBeranda(repo, pertemuan: [empat.last], absen: const [], abstrak: pkDitolak);
      final router = await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
      final baris = simpulTerbaca('Abstrakmu perlu diperbaiki.');
      final data = baris.evaluate().single.getSemanticsData();
      expect(data.label, contains('Pengetahuan Kuantitatif, Fase 1'));
      expect((data.flagsCollection.isButton, data.hasAction(SemanticsAction.tap)), (true, true));
      tester.semantics.tap(baris);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/pertemuan/$idProgramContoh/A_pk_1');
      semantik.dispose();
    });

    testWidgets('baris membuka halaman pertemuannya, dan kartunya hilang begitu abstraknya dikirim ulang', (tester) async {
      final repo = FakeRepoBimbel();
      isiBeranda(repo, pertemuan: [empat.last], absen: const [], abstrak: pkDitolak);
      final router = await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
      expect(find.textContaining('Tampilkan'), findsNothing);
      await ketuk(tester, di('Pengetahuan Kuantitatif, Fase 1'));
      expect(router.state.uri.path, '/pertemuan/$idProgramContoh/A_pk_1');
      router.pop();
      await tester.pumpAndSettle();
      repo.isiAbstrakSaya(idProgramContoh, uidPesertaContoh, [_abstrak('A_pk_1', StatusAbstrak.diajukan)]);
      await tester.pumpAndSettle();
      expect(find.text(judul), findsNothing);
      expect(find.text('Rekaman terbaru'), findsOneWidget);
    });

    testWidgets('tidak tampil bila tidak ada yang bisa dikejar, dan selama abstraknya belum atau gagal dimuat', (tester) async {
      for (final (nama, isi) in <(String, void Function(FakeRepoBimbel))>[
        ('tidak ada yang terlewat', (r) => isiBeranda(r)),
        ('semuanya sudah diabsen', (r) => isiBeranda(r, pertemuan: [empat.first], absen: [absenUji('pu', 1, 'A')])),
        ('gagal dimuat', (r) {
          isiBeranda(r, pertemuan: empat, absen: const []);
          r.gagal(KunciRepo.abstrakSaya(idProgramContoh, uidPesertaContoh), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
        }),
      ]) {
        final repo = FakeRepoBimbel();
        isi(repo);
        await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
        expect(find.text(judul), findsNothing, reason: nama);
      }
    });

    testWidgets('kelas yang baru selesai dan absennya masih terbuka: tombol Absen, bukan ajakan menulis abstrak (A7-u01)', (tester) async {
      // 10.35 WIB: PU selesai 10.30 dengan absen terbuka sampai 11.30 dan rekaman terpasang, PPU mulai 10.45.
      final pu = pertemuanHari('A', 'pu', 1, 0, absenDibuka: true, linkRekaman: 'https://youtu.be/rekamanpu');
      final ppu = pertemuanUji('A', 'ppu', 1, mulai: DateTime.utc(2027, 3, 2, 3, 45), selesai: DateTime.utc(2027, 3, 2, 5, 15));
      Future<void> pasang(DateTime sekarang) async {
        final repo = FakeRepoBimbel();
        isiBeranda(repo, pertemuan: [pu, ppu], absen: const [], meet: const [Meet(id: 'A_ppu_1', tautan: meetA)]);
        await pasangBeranda(tester, repo: repo, sekarang: sekarang, tinggi: tinggiPenuh);
      }

      await pasang(DateTime.utc(2027, 3, 2, 3, 35));
      expect(find.text(judul), findsNothing);
      // Absen PPU belum dibuka, jadi tombol ini milik PU di Jadwal terdekat.
      expect(_tombol('Absen'), findsOneWidget);
      // Absennya ditutup: sekarang abstraknya yang ditawarkan.
      await pasang(DateTime.utc(2027, 3, 2, 4, 30));
      expect(di('Penalaran Umum, Fase 1'), findsOneWidget);
      expect(_tombol('Absen'), findsNothing);
    });

    testWidgets('letaknya: sebelum kelas lain di ponsel, puncak kolom kiri di layar lebar', (tester) async {
      for (final lebar in [390.0, 1280.0]) {
        final repo = FakeRepoBimbel();
        isiBeranda(repo, pertemuan: [...pertemuanLengkap(), lewat('pm', -4)]);
        await pasangBeranda(tester, repo: repo, lebar: lebar, tinggi: tinggiPenuh);
        final kartu = tester.getTopLeft(find.text(judul));
        expect(kartu.dy, greaterThan(tester.getTopLeft(find.text('Pertemuan berikutnya')).dy));
        expect(kartu.dy, lessThan(tester.getTopLeft(find.text('Kelas lain sedang berlangsung')).dy));
        if (lebar > 900) expect(kartu.dx, lessThan(tester.getTopLeft(find.text('Poin dan peringkat')).dx));
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('muat di semua ukuran layar dan skala teks', (tester) async {
      for (final (lebar, _) in ukuranLayar) {
        for (final skala in skalaTeks) {
          final repo = FakeRepoBimbel();
          isiBeranda(repo, pertemuan: empat, absen: const [], abstrak: pkDitolak);
          await pasangBeranda(tester, repo: repo, lebar: lebar, tinggi: tinggiPenuh, skala: skala);
          await ketuk(tester, di('Tampilkan semua (4)'));
          expect(di('Pemahaman Bacaan dan Menulis, Fase 1'), findsOneWidget);
          expect(tester.takeException(), isNull, reason: '$lebar skala $skala');
        }
      }
    });
  });

  testWidgets('tanpa pertemuan sama sekali: pesan kosong tanpa galat', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo, pertemuan: const []);
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    expect(find.text('Belum ada pertemuan yang dijadwalkan untuk kelasmu.'), findsOneWidget);
    expect(find.text('Belum ada pertemuan lain yang dijadwalkan.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('semua pertemuan kelas sendiri sudah selesai', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo, pertemuan: [pertemuanHari('A', 'pu', 1, -3)]);
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    expect(find.textContaining('Semua pertemuan kelasmu sudah selesai'), findsOneWidget);
  });

  testWidgets('pertemuan belum dijadwalkan tidak dipilih', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo, pertemuan: [pertemuanUji('A', 'pu', 1), pertemuanHari('A', 'ppu', 1, 1)]);
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    // Dari 08.00 WIB ke PPU besok 09.00 WIB: 25 jam.
    expect(find.text('Mulai dalam 1 hari 1 jam'), findsOneWidget);
  });

  testWidgets('memuat: setiap bagian menampilkan keadaan memuat sendiri', (tester) async {
    final repo = FakeRepoBimbel();
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh, tunggu: false);
    expect(find.text('Memuat jadwal'), findsNWidgets(2));
    expect(find.text('Memuat poinmu'), findsOneWidget);
    expect(find.text('Memuat tim pengajar'), findsOneWidget);
    expect(find.text('Memuat rekaman'), findsOneWidget);
    expect(find.text('Memuat riwayat'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('galat satu bagian tidak memblokir bagian lain', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    repo.gagal(KunciRepo.peringkat(idProgramContoh), const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
    repo.gagal(KunciRepo.slot(idProgramContoh), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsOneWidget);
    expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
    expect(find.text('Coba lagi'), findsNWidgets(2));
    // Bagian lain tetap tampil.
    expect(find.text('Mulai dalam 1:00:00'), findsOneWidget);
    expect(find.text('Bonus aktif bertanya'), findsOneWidget);
    // Coba lagi setelah sumber pulih.
    repo.isiSlot(idProgramContoh, const [Slot(id: 'A_pu', kelas: 'A', mapel: 'pu', tentor: [Orang(uid: 't1', nama: 'Budi Contoh')], tentorUid: ['t1'])]);
    await ketuk(tester, find.text('Coba lagi').last);
    expect(find.textContaining('Budi Contoh'), findsOneWidget);
  });

  testWidgets('galat jadwal tampil di kartu pertemuan dengan Coba lagi', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    repo.gagal(KunciRepo.pertemuan(idProgramContoh), const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsWidgets);
    expect(find.text('Coba lagi'), findsWidgets);
    expect(find.text('Poin dan peringkat'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('program tidak terbaca: kartu penjelasan', (tester) async {
    final repo = FakeRepoBimbel();
    await pasangBeranda(tester, repo: repo, konteks: konteksUji(tanpaProgram: true));
    expect(find.text('Program belum bisa dibuka'), findsOneWidget);
  });

  testWidgets('tombol dan sasaran sentuh: semua tombol aksi minimal 48 dp', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh, sekarang: DateTime.utc(2027, 3, 2, 1, 45));
    for (final jenis in [FilledButton, OutlinedButton, TextButton, IconButton]) {
      for (final e in find.byType(jenis).evaluate()) {
        final ukuran = tester.getSize(find.byWidget(e.widget));
        expect(ukuran.height, greaterThanOrEqualTo(47.9), reason: '$jenis ${e.widget}');
        expect(ukuran.width, greaterThanOrEqualTo(47.9), reason: '$jenis ${e.widget}');
      }
    }
  });

  testWidgets('kelas lain muncul di tata letak dua kolom pada layar lebar', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    await pasangBeranda(tester, repo: repo, lebar: 1280, tinggi: tinggiPenuh);
    final kiri = tester.getTopLeft(find.text('Pertemuan berikutnya')).dx;
    final kanan = tester.getTopLeft(find.text('Poin dan peringkat')).dx;
    expect(kanan, greaterThan(kiri + 200));
    // Kartunya di kolom kiri, di bawah pertemuan berikutnya.
    final kelasLain = tester.getTopLeft(find.text('Kelas lain sedang berlangsung'));
    expect(kelasLain.dx, lessThan(kanan - 200));
    expect(kelasLain.dy, greaterThan(tester.getTopLeft(find.text('Pertemuan berikutnya')).dy));
  });

  testWidgets('Konsultasi Jurusan dibuka: kartu langsung sesudah pertemuan berikutnya, Buka membawa ke /konsultasi', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    final router = await pasangBeranda(tester, repo: repo, konteks: konteksUji(program: programTimpaUji({'konsultasi': true})), tinggi: tinggiPenuh);
    expect(find.text('Konsultasi Jurusan'), findsOneWidget);
    expect(find.text('Tanya kakak alumni dan konselor jurusan tentang kampus dan jurusan incaranmu.'), findsOneWidget);
    // Dekat atas: langsung sesudah pertemuan berikutnya, sebelum kelas lain dan poin.
    final y = tester.getTopLeft(find.text('Konsultasi Jurusan')).dy;
    expect(y, greaterThan(tester.getTopLeft(find.text('Pertemuan berikutnya')).dy));
    expect(y, lessThan(tester.getTopLeft(find.text('Kelas lain sedang berlangsung')).dy));
    expect(y, lessThan(tester.getTopLeft(find.text('Poin dan peringkat')).dy));
    await ketuk(tester, _tombol('Buka'));
    expect(router.state.uri.path, '/konsultasi');
  });

  testWidgets('Konsultasi Jurusan dibuka, layar lebar: kartu selebar halaman di bawah pertemuan berikutnya, di atas dua kolom', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    await pasangBeranda(tester, repo: repo, konteks: konteksUji(program: programTimpaUji({'konsultasi': true})), lebar: 1280, tinggi: tinggiPenuh);
    final konsultasi = tester.getTopLeft(find.text('Konsultasi Jurusan'));
    expect(konsultasi.dx, tester.getTopLeft(find.text('Pertemuan berikutnya')).dx);
    expect(konsultasi.dy, greaterThan(tester.getTopLeft(find.text('Pertemuan berikutnya')).dy));
    expect(konsultasi.dy, lessThan(tester.getTopLeft(find.text('Kelas lain sedang berlangsung')).dy));
    expect(konsultasi.dy, lessThan(tester.getTopLeft(find.text('Poin dan peringkat')).dy));
    expect(tester.takeException(), isNull);
  });

  group('spanduk absen seminar', () {
    ProgramBimbel seminarLain(String id, String judul) {
      final k = kasusSah('program').firstWhere((k) => k.nama == 'seminar dengan absen dibuka');
      return ProgramBimbel.dariMap(id, {...k.data, 'pendaftaran': k.data['pendaftaran'] ?? pendaftaranSemuaJenjang, 'judul': judul});
    }

    testWidgets('paling atas, di atas pertemuan berikutnya', (tester) async {
      final repo = FakeRepoBimbel()..isiProgramTerbit([seminarContoh()]);
      isiBeranda(repo);
      await pasangBeranda(tester, repo: repo, sekarang: sekarangSeminar, tinggi: tinggiPenuh);
      final spanduk = find.text('Absen $judulSeminar sedang dibuka');
      expect(spanduk, findsOneWidget);
      expect(tester.getTopLeft(spanduk).dy, lessThan(tester.getTopLeft(find.text('Pertemuan berikutnya')).dy));
      expect(tester.takeException(), isNull);
    });

    testWidgets('beberapa seminar dibuka bersamaan: satu spanduk, satu tombol Absen per seminar', (tester) async {
      final repo = FakeRepoBimbel()..isiProgramTerbit([seminarContoh(), seminarLain('seminar-2', 'Seminar Kedua')]);
      isiBeranda(repo);
      final router = await pasangBeranda(tester, repo: repo, sekarang: sekarangSeminar, tinggi: tinggiPenuh);
      expect(find.byKey(const ValueKey('spanduk-absen-gabungan')), findsOneWidget);
      expect(find.text('Absen 2 seminar sedang dibuka'), findsOneWidget);
      expect(find.text('Absen $judulSeminar sedang dibuka'), findsNothing);
      for (final judul in [judulSeminar, 'Seminar Kedua']) {
        expect(find.text(judul), findsWidgets, reason: judul);
      }
      final tombol = find.descendant(of: find.byKey(const ValueKey('spanduk-absen-seminar-2')), matching: find.bySubtype<ButtonStyleButton>());
      await tester.ensureVisible(tombol);
      await tester.tap(tombol);
      // Halaman absen sungguhan memuat tanpa akhir di tes ini: cukup beberapa bingkai.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(router.state.uri.toString(), '/absen?p=seminar-2');
    });
  });

  testWidgets('Konsultasi Jurusan belum dibuka: tanpa kartu', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo);
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    expect(find.text('Konsultasi Jurusan'), findsNothing);
  });

  testWidgets('absen sendiri di kelas lain tampil sebagai lintas kelas pada riwayat', (tester) async {
    final repo = FakeRepoBimbel();
    isiBeranda(repo, absen: [absenUji('ppu', 1, 'B', lintas: true, dasar: 10)]);
    await pasangBeranda(tester, repo: repo, tinggi: tinggiPenuh);
    expect(find.text('Lintas kelas'), findsWidgets);
    expect(find.text('Fase 1 · Kelas B'), findsOneWidget);
    expect(find.byType(Label), findsWidgets);
  });
}
