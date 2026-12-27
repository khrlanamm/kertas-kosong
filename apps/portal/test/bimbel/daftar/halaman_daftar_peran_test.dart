import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_daftar.dart';
import '../bantu/bantu_telusur.dart';
import '../rute/bantu_rute.dart' show RiwayatPeramban;

const String _pid = idProgramContoh;

/// Repo dengan program terbit [program]; halaman form dan program juga terisi supaya navigasi bisa selesai.
FakeRepoBimbel _repo(List<ProgramBimbel> program) {
  final repo = FakeRepoBimbel()..isiProgramTerbit(program);
  for (final p in program) {
    repo
      ..isiProgram(p.id, p)
      ..isiPendaftarSaya(p.id, uidPesertaContoh, null);
  }
  return repo;
}

void main() {
  setUpAll(siapkanLokal);

  testWidgets('peran tidak dikenal: kartu ramah dan tombol ke daftar program', (tester) async {
    final repo = _repo([])..isiProgramTerbit([]);
    final p = await pasangDaftar(tester, lokasi: '/daftar/dukun', repo: repo);
    expect(find.text('Peran tidak dikenal'), findsOneWidget);
    await ketuk(tester, find.text('Lihat semua program'));
    expect(p.lokasi, '/daftar');
  });

  // /daftar/:peran adalah anak /daftar, jadi selalu ada halaman sebelumnya: tombol kembali, bukan ikon beranda.
  testWidgets('dibuka langsung: tombol kembali ke /daftar, tanpa ikon Ke beranda', (tester) async {
    final p = await pasangDaftar(tester, lokasi: '/daftar/dukun', repo: _repo([])..isiProgramTerbit([]));
    expect(find.byTooltip('Ke beranda'), findsNothing);
    await ketuk(tester, find.byType(BackButton));
    expect(p.lokasi, '/daftar');
  });

  testWidgets('peran dengan huruf besar atau kosong tidak dianggap peran', (tester) async {
    await pasangDaftar(tester, lokasi: '/daftar/Tentor', repo: _repo([]));
    expect(find.text('Peran tidak dikenal'), findsOneWidget);
  });

  testWidgets('tepat satu program dibuka: langsung diganti ke formulir peran itu', (tester) async {
    final p = await pasangDaftar(tester, lokasi: '/daftar/tentor', repo: _repo([programSemuaJenjang()]));
    expect(p.lokasi, '/program/$_pid/daftar/tentor');
    expect(find.text('Daftar sebagai Tentor'), findsOneWidget);
    expect(find.byKey(const ValueKey('isian-pengalaman')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('halaman perantaranya tidak tertinggal di riwayat browser, jadi Kembali tidak membawa ke formulir yang sama', (tester) async {
    final riwayat = RiwayatPeramban(tester);
    await pasangDaftar(tester, lokasi: '/daftar/tentor', repo: _repo([programSemuaJenjang()]));
    expect(riwayat.alamat, ['/program/$_pid/daftar/tentor']);
  });

  testWidgets('semua tiga peran punya cabang: peserta dan fasilitator juga membuka formulirnya', (tester) async {
    for (final peran in ['peserta', 'fasilitator']) {
      final p = await pasangDaftar(tester, lokasi: '/daftar/$peran', repo: _repo([programDaftar()]));
      expect(p.lokasi, '/program/$_pid/daftar/$peran');
    }
  });

  testWidgets('program seminar dan draf tidak dihitung sebagai pilihan', (tester) async {
    final repo = _repo([programDaftar(), seminarDaftar(), programDaftar(id: 'prog-draf', timpa: {'judul': 'Draf', 'status': 'draf'})]);
    final p = await pasangDaftar(tester, lokasi: '/daftar/peserta', repo: repo);
    expect(p.lokasi, '/program/$_pid/daftar/peserta');
  });

  testWidgets('beberapa program dibuka: daftar pilihan, lalu formulir program yang dipilih', (tester) async {
    final repo = _repo([
      programDaftar(timpa: {'judul': 'Bimbel Gelombang 1'}),
      programDaftar(id: 'prog-dua', timpa: {'judul': 'Bimbel Gelombang 2'}),
    ]);
    final p = await pasangDaftar(tester, lokasi: '/daftar/fasilitator', repo: repo);
    expect(find.text('Pilih program'), findsOneWidget);
    expect(find.text('Bimbel Gelombang 1'), findsOneWidget);
    expect(find.text('Bimbel Gelombang 2'), findsOneWidget);
    await ketuk(tester, find.text('Daftar di Bimbel Gelombang 2'));
    expect(p.lokasi, '/program/prog-dua/daftar/fasilitator');
  });

  testWidgets('hanya program yang membuka peran itu yang dipilih', (tester) async {
    final repo = _repo([
      programJendela(tutupTentor: DateTime.utc(2027, 1, 20, 1)),
      programJendela(id: 'prog-dua'),
    ]);
    final p = await pasangDaftar(tester, lokasi: '/daftar/tentor', repo: repo);
    expect(p.lokasi, '/program/prog-dua/daftar/tentor');
  });

  testWidgets('program yang belum memilih jenjang untuk peran itu dilewati', (tester) async {
    final tanpa = programDaftar(id: 'prog-dua', timpa: {
      'pendaftaran': {
        'peserta': {'info': ''},
      },
    });
    final p = await pasangDaftar(tester, lokasi: '/daftar/peserta', repo: _repo([programDaftar(), tanpa]));
    expect(p.lokasi, '/program/$_pid/daftar/peserta');
  });

  testWidgets('daftar pilihan menyebut jenjang yang diterima tiap program', (tester) async {
    final repo = _repo([programDaftar(), programSemuaJenjang(id: 'prog-dua', timpa: {'judul': 'Bimbel Terbuka'})]);
    await pasangDaftar(tester, lokasi: '/daftar/peserta', repo: repo);
    expect(find.textContaining('Untuk: Siswa SMA, Gap Year.'), findsOneWidget);
    expect(find.textContaining('Untuk: Siswa SMA, Gap Year, Mahasiswa/Lulusan S1, Mahasiswa/Lulusan S2.'), findsOneWidget);
  });

  testWidgets('tidak ada program: pesan ramah dan tombol ke daftar', (tester) async {
    final repo = _repo([]);
    final p = await pasangDaftar(tester, lokasi: '/daftar/tentor', repo: repo);
    expect(find.text('Pendaftaran tentor belum dibuka'), findsOneWidget);
    expect(find.text('Pantau Instagram kami untuk kabar terbaru'), findsOneWidget);
    await ketuk(tester, find.text('Lihat semua program'));
    expect(p.lokasi, '/daftar');
  });

  testWidgets('belum dibuka: menyebut tanggal buka', (tester) async {
    final repo = _repo([programJendela(bukaTentor: DateTime.utc(2027, 3, 10, 1), tutupTentor: DateTime.utc(2027, 3, 20, 1))]);
    await pasangDaftar(tester, lokasi: '/daftar/tentor', repo: repo);
    expect(find.text('Pendaftaran tentor belum dibuka'), findsOneWidget);
    expect(find.textContaining('dibuka 10 Mar 2027'), findsOneWidget);
  });

  testWidgets('sudah ditutup: ditulis sudah ditutup, dengan Instagram untuk angkatan berikutnya', (tester) async {
    final repo = _repo([programDaftar()]);
    await pasangDaftar(tester, lokasi: '/daftar/peserta', repo: repo, sekarang: waktuSesudahTutup);
    expect(find.text('Pendaftaran peserta sudah ditutup'), findsOneWidget);
    expect(find.text('Ikuti Instagram kami untuk kabar angkatan berikutnya.'), findsOneWidget);
    expect(find.text('Pantau Instagram kami'), findsOneWidget);
    expect(find.textContaining('belum dibuka'), findsNothing);
  });

  testWidgets('satu program sudah ditutup, program lain akan dibuka: tanggal bukanya yang ditulis', (tester) async {
    final repo = _repo([
      programJendela(tutupTentor: DateTime.utc(2027, 1, 20, 1)),
      programJendela(id: 'prog-dua', bukaTentor: DateTime.utc(2027, 3, 10, 1), tutupTentor: DateTime.utc(2027, 3, 20, 1)),
    ]);
    await pasangDaftar(tester, lokasi: '/daftar/tentor', repo: repo);
    expect(find.text('Pendaftaran tentor belum dibuka'), findsOneWidget);
    expect(find.textContaining('dibuka 10 Mar 2027'), findsOneWidget);
    expect(find.textContaining('sudah ditutup'), findsNothing);
  });

  testWidgets('memuat: indikator dan pesan', (tester) async {
    await pasangDaftar(tester, lokasi: '/daftar/tentor', repo: FakeRepoBimbel(), tunggu: false);
    expect(find.text('Mencari pendaftaran yang dibuka'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('galat: pesan dan Coba lagi', (tester) async {
    final repo = FakeRepoBimbel()..gagal(KunciRepo.programTerbit, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
    await pasangDaftar(tester, lokasi: '/daftar/tentor', repo: repo);
    expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          // Pilihan: dua program membuka peran peserta.
          final dua = _repo([programDaftar(), programDaftar(id: 'prog-dua', timpa: {'judul': 'Bimbel Gelombang Dua dengan Judul yang Cukup Panjang'})]);
          await pasangDaftar(tester, lokasi: '/daftar/peserta', repo: dua, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(find.text('Pilih program'), findsOneWidget);
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Pilih program',
            'Daftar di Bimbel UTBK Angkatan Contoh',
            'Daftar di Bimbel Gelombang Dua dengan Judul yang Cukup Panjang',
          ]));
          // Kosong dan peran tidak dikenal.
          await pasangDaftar(tester, lokasi: '/daftar/tentor', repo: _repo([]), lebar: lebar, tinggi: tinggi, skala: skala);
          expect(find.text('Pendaftaran tentor belum dibuka'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await pasangDaftar(tester, lokasi: '/daftar/dukun', repo: _repo([]), lebar: lebar, tinggi: tinggi, skala: skala);
          expect(find.text('Peran tidak dikenal'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
