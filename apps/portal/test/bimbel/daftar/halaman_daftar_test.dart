import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_kabar.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/data/bimbel/providers_kabar.dart' show keadaanKabarProvider;
import 'package:portal/data/model.dart' show Pendaftar, Pengguna, Peran, StatusPendaftar;
import 'package:portal/data/providers.dart' show layananAuthProvider;
import 'package:portal/konfigurasi.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';
import 'package:portal/util/bimbel/kabar.dart' show ButirKabar, KeadaanKabar;
import 'package:portal/widget/bimbel/bersama/provider_bersama.dart' show pembukaTautanProvider;

import '../bantu/bantu_telusur.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import '../privasi/bantu_privasi.dart' show AuthLayananPalsu;
import 'bantu_daftar.dart';

const String _pid = idProgramContoh;

FakeRepoBimbel _repoDengan(List<ProgramBimbel> program) => FakeRepoBimbel()..isiProgramTerbit(program);

double _atas(WidgetTester tester, String teks) => tester.getTopLeft(find.text(teks)).dy;

void main() {
  setUpAll(siapkanLokal);

  testWidgets('memuat: indikator dan pesan tampil selama data belum datang', (tester) async {
    await pasangDaftar(tester, repo: FakeRepoBimbel(), tunggu: false);
    expect(find.text('Memuat program'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('kosong: pesan ramah', (tester) async {
    await pasangDaftar(tester, repo: _repoDengan([]));
    expect(find.text('Belum ada pendaftaran yang dibuka.'), findsOneWidget);
    expect(find.text('Pantau Instagram kami'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('galat: pesan Indonesia dan Coba lagi memuat ulang', (tester) async {
    final repo = FakeRepoBimbel()..gagal(KunciRepo.programTerbit, const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
    await pasangDaftar(tester, repo: repo);
    expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
    // Coba lagi berlangganan ulang; selama sumber masih gagal, galat yang sama tampil lagi.
    await ketuk(tester, find.text('Coba lagi'));
    expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
    repo.isiProgramTerbit([programDaftar()]);
    await tester.pumpAndSettle();
    expect(find.text('Bimbel UTBK Angkatan Contoh'), findsOneWidget);
    expect(find.text('Coba lagi'), findsNothing);
  });

  testWidgets('berisi: kartu program bimbel terbit dengan struktur, fase, dan tiga baris peran; draf dan selesai tidak tampil', (tester) async {
    final repo = _repoDengan([
      programSemuaJenjang(),
      seminarDaftar(),
      programDaftar(id: 'prog-draf', timpa: {'judul': 'Program Draf', 'status': 'draf'}),
      programDaftar(id: 'prog-selesai', timpa: {'judul': 'Program Selesai', 'status': 'selesai'}),
    ]);
    await pasangDaftar(tester, repo: repo);
    expect(find.text('Bimbel UTBK Angkatan Contoh'), findsOneWidget);
    expect(find.text('Seminar Contoh'), findsOneWidget);
    expect(find.text('Program Draf'), findsNothing);
    expect(find.text('Program Selesai'), findsNothing);
    expect(find.text('2 kelas, 7 mapel, 3 fase'), findsOneWidget);
    expect(find.text('Fase 1'), findsOneWidget);
    expect(find.textContaining('Kelas berlangsung 1 Maret 2027 sampai 11 April 2027'), findsOneWidget);
    for (final peran in ['Peserta', 'Tentor', 'Fasilitator']) {
      expect(find.text(peran), findsOneWidget);
      expect(find.text('Daftar sebagai $peran'), findsOneWidget);
    }
    // Tiga baris peran bimbel dan satu baris seminar.
    expect(find.textContaining('Dibuka sampai'), findsNWidgets(4));
    expect(find.text('Kuota 200 orang, tersisa 200.'), findsOneWidget);
    expect(find.text('Kuota 14 orang, tersisa 14.'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('program uji disembunyikan dari akun biasa dan tampil bagi admin', (tester) async {
    final uji = programDaftar(id: 'prog-uji', timpa: {'judul': '[UJI] Percobaan', 'uji': true});
    await pasangDaftar(tester, repo: _repoDengan([programDaftar(), uji]));
    expect(find.text('Bimbel UTBK Angkatan Contoh'), findsOneWidget);
    expect(find.text('[UJI] Percobaan'), findsNothing);

    final admin = Pengguna(uid: 'admin-1', nama: 'Admin Contoh', email: 'admin@contoh.id', peran: Peran.admin);
    await pasangDaftar(tester, repo: _repoDengan([programDaftar(), uji]), pengguna: admin);
    expect(find.text('[UJI] Percobaan'), findsOneWidget);
    expect(find.text('Bimbel UTBK Angkatan Contoh'), findsOneWidget);
  });

  testWidgets('keadaan jendela per peran: belum dibuka dengan tanggal, ditutup, dan penuh tanpa tombol daftar', (tester) async {
    final program = programJendela(
      bukaTentor: DateTime.utc(2027, 3, 10, 1),
      tutupTentor: DateTime.utc(2027, 3, 20, 1),
      tutupFasilitator: DateTime.utc(2027, 1, 20, 1),
      pesertaTerisi: 200,
    );
    await pasangDaftar(tester, repo: _repoDengan([program]));
    expect(find.textContaining('Belum dibuka. Pendaftaran dibuka'), findsOneWidget);
    expect(find.textContaining('10 Mar 2027'), findsOneWidget);
    expect(find.text('Pendaftaran sudah ditutup.'), findsOneWidget);
    expect(find.text('Kuota sudah penuh.'), findsOneWidget);
    expect(find.text('Daftar sebagai Peserta'), findsNothing);
    expect(find.text('Daftar sebagai Tentor'), findsNothing);
    expect(find.text('Daftar sebagai Fasilitator'), findsNothing);
  });

  testWidgets('sebelum semua jendela dibuka: tidak ada tombol daftar', (tester) async {
    await pasangDaftar(tester, repo: _repoDengan([programDaftar()]), sekarang: waktuSebelumBuka);
    expect(find.textContaining('Belum dibuka. Pendaftaran dibuka'), findsNWidgets(3));
    expect(find.textContaining('Daftar sebagai'), findsNothing);
  });

  testWidgets('peran yang tidak menerima statusku: "Untuk:", keterangan, dan Buka profil', (tester) async {
    final p = await pasangDaftar(tester, repo: _repoDengan([programDaftar()]));
    expect(find.text('Untuk: Siswa SMA, Gap Year.'), findsOneWidget);
    expect(find.text('Untuk: Mahasiswa/Lulusan S1, Mahasiswa/Lulusan S2.'), findsNWidgets(2));
    expect(find.text('Status di profilmu belum termasuk.'), findsNWidgets(2));
    expect(find.text('Daftar sebagai Peserta'), findsOneWidget);
    expect(find.text('Daftar sebagai Tentor'), findsNothing);
    await ketuk(tester, find.text('Buka profil').first);
    expect(p.lokasi, '/profil');
    expect(find.text('Profil palsu ke=/daftar'), findsOneWidget);
  });

  testWidgets('tombol Daftar sebagai membuka formulir peran itu', (tester) async {
    final repo = _repoDengan([programSemuaJenjang()])
      ..isiProgram(_pid, programSemuaJenjang())
      ..isiPendaftarSaya(_pid, uidPesertaContoh, null);
    final p = await pasangDaftar(tester, repo: repo);
    await ketuk(tester, find.text('Daftar sebagai Tentor'));
    expect(p.lokasi, '/program/$_pid/daftar/tentor');
    expect(find.text('Daftar sebagai Tentor'), findsOneWidget);
  });

  testWidgets('tautan detail membuka halaman program', (tester) async {
    final repo = _repoDengan([programDaftar()])..isiProgram(_pid, programDaftar());
    final p = await pasangDaftar(tester, repo: repo);
    await ketuk(tester, find.text('Lihat detail program'));
    expect(p.lokasi, '/program/$_pid');
  });

  group('status pendaftaran sendiri', () {
    Future<Pasangan> pasangDengan(WidgetTester tester, String status, {String peran = 'peserta', String catatan = '', String? kelas}) {
      final repo = _repoDengan([programDaftar()])
        ..isiPendaftarSaya(_pid, uidPesertaContoh, pendaftarStatus(status, peran: peran, catatan: catatan, kelas: kelas))
        ..isiProgram(_pid, programDaftar());
      return pasangDaftar(tester, repo: repo);
    }

    testWidgets('menunggu: status, tautan ke beranda dan ubah data, tanpa tombol daftar', (tester) async {
      final p = await pasangDengan(tester, 'menunggu');
      expect(find.text('Menunggu verifikasi'), findsOneWidget);
      expect(find.textContaining('sedang ditinjau panitia'), findsOneWidget);
      expect(find.textContaining('Daftar sebagai'), findsNothing);
      expect(find.text('Ubah data'), findsOneWidget);
      await ketuk(tester, find.text('Buka beranda'));
      expect(p.lokasi, '/beranda');
    });

    testWidgets('menunggu: Ubah data membuka formulir peran yang didaftar', (tester) async {
      final repo = _repoDengan([programDaftar()])
        ..isiPendaftarSaya(_pid, uidPesertaContoh, pendaftarStatus('menunggu', peran: 'tentor'))
        ..isiProgram(_pid, programDaftar());
      final p = await pasangDaftar(tester, repo: repo);
      await ketuk(tester, find.text('Ubah data'));
      expect(p.lokasi, '/program/$_pid/daftar/tentor');
    });

    testWidgets('diterima peserta berkelas', (tester) async {
      await pasangDengan(tester, 'diterima', kelas: 'A');
      expect(find.text('Diterima'), findsOneWidget);
      expect(find.text('Kamu diterima di Kelas A.'), findsOneWidget);
    });

    testWidgets('diterima tentor: kalimat staf', (tester) async {
      await pasangDengan(tester, 'diterima', peran: 'tentor');
      expect(find.textContaining('Kamu diterima sebagai tentor'), findsOneWidget);
    });

    testWidgets('ditolak: alasan panitia tampil, tanpa tautan beranda dan tombol daftar', (tester) async {
      await pasangDengan(tester, 'ditolak', catatan: 'Berkas belum lengkap.');
      expect(find.text('Tidak diterima'), findsOneWidget);
      expect(find.text('Catatan panitia: Berkas belum lengkap.'), findsOneWidget);
      expect(find.text('Buka beranda'), findsNothing);
      expect(find.textContaining('Daftar sebagai'), findsNothing);
    });

    testWidgets('kuota penuh: Ubah data tetap ada', (tester) async {
      final repo = _repoDengan([programDaftar(timpa: {'jumlahPendaftar': 200})])..isiPendaftarSaya(_pid, uidPesertaContoh, pendaftarStatus('menunggu'));
      await pasangDaftar(tester, repo: repo);
      expect(find.text('Menunggu verifikasi'), findsOneWidget);
      expect(find.text('Ubah data'), findsOneWidget);
    });

    testWidgets('jendela sudah ditutup: tidak ada Ubah data', (tester) async {
      final repo = _repoDengan([programDaftar()])..isiPendaftarSaya(_pid, uidPesertaContoh, pendaftarStatus('menunggu'));
      await pasangDaftar(tester, repo: repo, sekarang: waktuSesudahTutup);
      expect(find.text('Menunggu verifikasi'), findsOneWidget);
      expect(find.text('Ubah data'), findsNothing);
      expect(find.text('Buka beranda'), findsOneWidget);
    });
  });

  group('seminar di beranda', () {
    const sid = 'seminar-1';
    Pendaftar milik(StatusPendaftar status, {bool hadir = false}) => Pendaftar(
      uid: uidPesertaContoh,
      programId: sid,
      email: 'rani@contoh.id',
      status: status,
      data: penggunaLengkap(),
      sudahHadir: hadir,
    );

    testWidgets('pendaftaran dibuka: tampil tanpa keadaan kosong, mengetuk membuka halaman seminar', (tester) async {
      final repo = _repoDengan([seminarDaftar()])..isiProgram(sid, seminarDaftar());
      final p = await pasangDaftar(tester, repo: repo);
      expect(find.text('Beranda'), findsOneWidget);
      expect(find.text('Seminar'), findsOneWidget);
      expect(find.textContaining('Sabtu, 6 Maret 2027'), findsOneWidget);
      expect(find.textContaining('Dibuka sampai'), findsOneWidget);
      expect(find.text('Belum ada pendaftaran yang dibuka.'), findsNothing);
      expect(find.text('Pilih programmu'), findsNothing);
      await ketuk(tester, find.text('Seminar Contoh'));
      expect(p.lokasi, '/program/$sid');
    });

    testWidgets('akan dibuka: tampil dengan tanggal buka', (tester) async {
      await pasangDaftar(tester, repo: _repoDengan([seminarDaftar()]), sekarang: waktuSebelumBuka);
      expect(find.text('Seminar Contoh'), findsOneWidget);
      expect(find.textContaining('Belum dibuka. Pendaftaran dibuka'), findsOneWidget);
    });

    testWidgets('sudah ditutup dan belum mendaftar: tidak tampil', (tester) async {
      await pasangDaftar(tester, repo: _repoDengan([seminarDaftar()]), sekarang: waktuSesudahTutup);
      expect(find.text('Seminar Contoh'), findsNothing);
      expect(find.text('Belum ada pendaftaran yang dibuka.'), findsOneWidget);
    });

    for (final status in StatusPendaftar.values) {
      testWidgets('sudah mendaftar (${status.name}): tampil dengan statusnya walau pendaftaran sudah ditutup', (tester) async {
        await pasangDaftar(tester, repo: _repoDengan([seminarDaftar()]), sekarang: waktuSesudahTutup, pendaftaranKabar: [milik(status)]);
        expect(find.text('Seminar Contoh'), findsOneWidget);
        expect(find.text(status.label), findsOneWidget);
        expect(find.text('Belum ada pendaftaran yang dibuka.'), findsNothing);
      });
    }

    testWidgets('seminar uji coba: hanya terlihat oleh yang sudah mendaftar', (tester) async {
      final uji = seminarDaftar(timpa: {'uji': true});
      await pasangDaftar(tester, repo: _repoDengan([uji]));
      expect(find.text('Seminar Contoh'), findsNothing);

      await pasangDaftar(tester, repo: _repoDengan([uji]), pendaftaranKabar: [milik(StatusPendaftar.diterima)]);
      expect(find.text('Seminar Contoh'), findsOneWidget);
      expect(find.text('Diterima'), findsOneWidget);
    });

    testWidgets('seminar yang dihadiri tetap ada sesudah ditandai selesai, sebagai jalan ke sertifikat (A-199)', (tester) async {
      final selesai = seminarDaftar(
        timpa: {
          'status': 'selesai',
          'konsultasi': true,
          'sertifikat': {'templatNomor': '{n}/KK/AK/2027', 'terbuka': true},
        },
      );
      final pesan = Kabar(
        id: 'penerimaan-peserta',
        programId: sid,
        judul: 'Selamat, kamu diterima',
        jenis: JenisKabar.formulir,
        popup: true,
        mulai: DateTime.utc(2027),
        status: StatusKabar.terbit,
        formulir: const FormulirKabar(labelKonfirmasi: 'Sudah bergabung grup'),
        sumber: Kontrak.sumberKabarPenerimaan,
      );
      final p = await pasangDaftar(
        tester,
        repo: _repoDengan([selesai])..isiProgram(sid, selesai),
        pendaftaranKabar: [milik(StatusPendaftar.diterima, hadir: true)],
        tambahan: [keadaanKabarProvider.overrideWithValue(AsyncData(KeadaanKabar(butir: [ButirKabar(kabar: pesan)], sekarang: waktuBuka)))],
      );
      expect(find.text('Selesai'), findsOneWidget);
      expect(find.text('Diterima'), findsNothing);
      expect(find.text('Acaranya sudah selesai. Buka untuk mengambil sertifikatmu.'), findsOneWidget);
      expect(find.byKey(const ValueKey('pesan-penerimaan-$sid')), findsNothing, reason: 'acaranya sudah lewat');
      expect(find.byKey(const ValueKey('konsultasi-$sid')), findsOneWidget, reason: 'aksesnya tetap menurut centang admin');
      expect(find.text('Belum ada pendaftaran yang dibuka.'), findsOneWidget, reason: 'seminar selesai bukan pendaftaran yang dibuka');
      await ketuk(tester, find.text('Seminar Contoh'));
      expect(p.lokasi, '/program/$sid');
    });

    testWidgets('seminar selesai yang sertifikatnya belum dibuka: tidak menjanjikan sertifikat (A-199)', (tester) async {
      await pasangDaftar(
        tester,
        repo: _repoDengan([seminarDaftar(timpa: {'status': 'selesai'})]),
        pendaftaranKabar: [milik(StatusPendaftar.diterima, hadir: true)],
      );
      expect(find.text('Acaranya sudah selesai.'), findsOneWidget);
      expect(find.textContaining('sertifikat'), findsNothing);
    });

    testWidgets('seminar yang ditandai selesai tidak tampil bagi yang tidak hadir', (tester) async {
      await pasangDaftar(
        tester,
        repo: _repoDengan([seminarDaftar(timpa: {'status': 'selesai'})]),
        pendaftaranKabar: [milik(StatusPendaftar.diterima)],
      );
      expect(find.text('Seminar Contoh'), findsNothing);
      expect(find.text('Belum ada pendaftaran yang dibuka.'), findsOneWidget);
    });

    testWidgets('pendaftaran sendiri belum datang: memuat, bukan keadaan kosong atau "dibuka"', (tester) async {
      final aliran = StreamController<List<Pendaftar>>();
      addTearDown(aliran.close);
      await pasangDaftar(tester, repo: _repoDengan([seminarDaftar()]), aliranPendaftaranKabar: aliran.stream, tunggu: false);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Memuat program'), findsOneWidget);
      expect(find.textContaining('Dibuka sampai'), findsNothing);
      expect(find.text('Belum ada pendaftaran yang dibuka.'), findsNothing);
      aliran.add([milik(StatusPendaftar.diterima)]);
      await tester.pumpAndSettle();
      expect(find.text('Diterima'), findsOneWidget);
    });

    testWidgets('pendaftaran sendiri gagal dimuat: diberi tahu dengan Coba lagi', (tester) async {
      await pasangDaftar(
        tester,
        repo: _repoDengan([seminarDaftar()]),
        aliranPendaftaranKabar: Stream<List<Pendaftar>>.error(const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau)),
      );
      expect(find.text('Status pendaftaran seminarmu belum bisa dimuat.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
      expect(find.text('Seminar Contoh'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('anggota program: judul halaman tetap "Daftar program"', (tester) async {
      final repo = _repoDengan([programDaftar()])
        ..isiKeanggotaan(uidPesertaContoh, keanggotaanContoh())
        ..isiProgram(_pid, programDaftar());
      await pasangDaftar(tester, repo: repo);
      expect(find.text('Daftar program'), findsOneWidget);
      expect(find.text('Beranda'), findsNothing);
    });

    testWidgets('anggota program tanpa halaman sebelumnya: ikon Ke beranda membuka /beranda', (tester) async {
      final repo = _repoDengan([programDaftar()])
        ..isiKeanggotaan(uidPesertaContoh, keanggotaanContoh())
        ..isiProgram(_pid, programDaftar());
      final p = await pasangDaftar(tester, repo: repo);
      await ketuk(tester, find.byTooltip('Ke beranda'));
      expect(p.lokasi, '/beranda');
    });

    testWidgets('bukan anggota: /daftar adalah berandanya, tanpa ikon Ke beranda', (tester) async {
      await pasangDaftar(tester, repo: _repoDengan([programDaftar()]));
      expect(find.text('Beranda'), findsOneWidget);
      expect(find.byTooltip('Ke beranda'), findsNothing);
    });
  });

  group('program yang didaftar sendiri paling atas (A-199)', () {
    const lamaId = 'prog-lama';
    final lama = programDaftar(id: lamaId, timpa: {'judul': 'Bimbel Lama', 'dibuat': DateTime.utc(2026, 11, 1)});
    Pendaftar ditolakDi(String programId) =>
        Pendaftar(uid: uidPesertaContoh, programId: programId, email: 'rani@contoh.id', status: StatusPendaftar.ditolak, data: penggunaLengkap());
    FakeRepoBimbel repoDitolak(List<ProgramBimbel> program, String programId) =>
        _repoDengan(program)..isiPendaftarSaya(programId, uidPesertaContoh, pendaftarStatus('ditolak', catatan: 'Berkas belum lengkap.'));

    testWidgets('ditolak: hasilnya di atas Seminar dan program lain, tepat di bawah judul programnya', (tester) async {
      await pasangDaftar(tester, repo: repoDitolak([programDaftar(), seminarDaftar(), lama], lamaId), pendaftaranKabar: [ditolakDi(lamaId)], tinggi: 4000);
      final hasil = _atas(tester, 'Tidak diterima');
      expect(_atas(tester, 'Bimbel Lama'), lessThan(hasil));
      expect(hasil, lessThan(tester.getTopLeft(find.text('2 kelas, 7 mapel, 3 fase').first).dy));
      expect(hasil, lessThan(_atas(tester, 'Seminar')));
      expect(_atas(tester, 'Seminar'), lessThan(_atas(tester, 'Pilih programmu')));
      expect(_atas(tester, 'Pilih programmu'), lessThan(_atas(tester, 'Bimbel UTBK Angkatan Contoh')));
    });

    testWidgets('spanduk absen seminar yang sedang dibuka tetap paling atas', (tester) async {
      final seminar = seminarDaftar(timpa: {'absenDibuka': true, 'absenSampai': waktuBuka.add(const Duration(hours: 1))});
      await pasangDaftar(tester, repo: repoDitolak([seminar, lama], lamaId), pendaftaranKabar: [ditolakDi(lamaId)], tinggi: 4000);
      expect(_atas(tester, 'Absen Seminar Contoh sedang dibuka'), lessThan(_atas(tester, 'Tidak diterima')));
      expect(find.text('Absen Seminar Contoh sedang dibuka'), findsOneWidget);
    });

    testWidgets('hanya program sendiri: tanpa judul "Pilih programmu" dan tanpa keadaan kosong', (tester) async {
      await pasangDaftar(tester, repo: repoDitolak([lama], lamaId), pendaftaranKabar: [ditolakDi(lamaId)]);
      expect(find.text('Tidak diterima'), findsOneWidget);
      expect(find.text('Pilih programmu'), findsNothing);
      expect(find.text('Belum ada pendaftaran yang dibuka.'), findsNothing);
    });

    testWidgets('pendaftaran sendiri gagal dimuat: urutan biasa, dan kartunya tetap memuat hasilnya', (tester) async {
      await pasangDaftar(
        tester,
        repo: repoDitolak([programDaftar(), lama], lamaId),
        aliranPendaftaranKabar: Stream<List<Pendaftar>>.error(const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau)),
        tinggi: 4000,
      );
      expect(_atas(tester, 'Pilih programmu'), lessThan(_atas(tester, 'Bimbel UTBK Angkatan Contoh')));
      expect(_atas(tester, 'Bimbel UTBK Angkatan Contoh'), lessThan(_atas(tester, 'Bimbel Lama')));
      expect(find.text('Tidak diterima'), findsOneWidget);
    });

    testWidgets('program uji coba: yang mendaftar di sana melihat hasilnya, akun lain tidak', (tester) async {
      final uji = programDaftar(id: 'prog-uji', timpa: {'judul': '[UJI] Percobaan', 'uji': true});
      await pasangDaftar(tester, repo: repoDitolak([uji], 'prog-uji'), pendaftaranKabar: [ditolakDi('prog-uji')]);
      expect(find.text('[UJI] Percobaan'), findsOneWidget);
      expect(find.text('Tidak diterima'), findsOneWidget);
      await pasangDaftar(tester, repo: _repoDengan([uji]));
      expect(find.text('[UJI] Percobaan'), findsNothing);
      expect(find.text('Belum ada pendaftaran yang dibuka.'), findsOneWidget);
    });
  });

  group('Program yang pernah kamu ikuti (A-199)', () {
    const judul = 'Program yang pernah kamu ikuti';
    const lamaId = 'prog-lama';
    final lama = programDaftar(id: lamaId, timpa: {'judul': 'Bimbel Lama', 'status': 'selesai'});
    Pendaftar pendaftaranDi(String programId, StatusPendaftar status) =>
        Pendaftar(uid: uidPesertaContoh, programId: programId, email: 'rani@contoh.id', status: status, data: penggunaLengkap());

    testWidgets('di bawah program yang dibuka; mengetuknya membuka halaman programnya', (tester) async {
      final repo = _repoDengan([programDaftar(), lama])
        ..isiProgram(lamaId, lama)
        ..isiPendaftarSaya(lamaId, uidPesertaContoh, pendaftarStatus('diterima', kelas: 'A'));
      final p = await pasangDaftar(tester, repo: repo, pendaftaranKabar: [pendaftaranDi(lamaId, StatusPendaftar.diterima)], tinggi: 4000);
      expect(_atas(tester, 'Bimbel UTBK Angkatan Contoh'), lessThan(_atas(tester, judul)));
      expect(_atas(tester, judul), lessThan(_atas(tester, 'Bimbel Lama')));
      await ketuk(tester, find.text('Bimbel Lama'));
      expect(p.lokasi, '/program/$lamaId');
    });

    testWidgets('tanpa pendaftaran yang dibuka, keadaan kosongnya tetap disebut', (tester) async {
      await pasangDaftar(tester, repo: _repoDengan([lama]), pendaftaranKabar: [pendaftaranDi(lamaId, StatusPendaftar.diterima)]);
      expect(find.text('Belum ada pendaftaran yang dibuka.'), findsOneWidget);
      expect(find.text(judul), findsOneWidget);
    });

    testWidgets('tidak tampil bagi yang ditolak di sana atau tidak pernah ikut', (tester) async {
      for (final milik in [<Pendaftar>[], [pendaftaranDi(lamaId, StatusPendaftar.ditolak)]]) {
        await pasangDaftar(tester, repo: _repoDengan([programDaftar(), lama]), pendaftaranKabar: milik, tinggi: 4000);
        expect(find.text(judul), findsNothing);
        expect(find.text('Bimbel Lama'), findsNothing);
      }
    });

    testWidgets('ponsel 320 px dengan teks 200%: tanpa luapan', (tester) async {
      await pasangDaftar(tester, repo: _repoDengan([lama]), pendaftaranKabar: [pendaftaranDi(lamaId, StatusPendaftar.diterima)], lebar: 320, tinggi: 640, skala: 2);
      expect(tester.takeException(), isNull);
    });
  });

  group('dibawa ke sini dari halaman khusus anggota (A-199)', () {
    const judul = 'Halaman tadi hanya untuk peserta, tentor, dan fasilitator program';
    final dariPertemuan = '/daftar?ke=${Uri.encodeComponent('/pertemuan/$_pid/A_pu_1')}';
    FakeRepoBimbel tanpaProgram() => _repoDengan([programDaftar()])..isiKeanggotaan(uidPesertaContoh, null);

    testWidgets('dijelaskan akun mana yang sedang dipakai, dan Ganti akun tetap mengingat halamannya', (tester) async {
      final auth = AuthLayananPalsu();
      await pasangDaftar(tester, lokasi: dariPertemuan, repo: tanpaProgram(), tambahan: [layananAuthProvider.overrideWithValue(auth)]);
      expect(find.text(judul), findsOneWidget);
      expect(find.text('Kamu masuk sebagai rani@contoh.id. Bila kamu mendaftar dengan akun lain, ganti akun dulu.'), findsOneWidget);
      expect(_atas(tester, judul), lessThan(_atas(tester, 'Pilih programmu')));
      await ketuk(tester, find.text('Ganti akun'));
      expect(auth.keluarTetapDipanggil, 1);
      expect(auth.keluarDipanggil, 0);
    });

    testWidgets('tidak tampil tanpa alamat asal, dengan alamat yang tidak layak, untuk anggota, dan untuk admin', (tester) async {
      await pasangDaftar(tester, repo: tanpaProgram());
      expect(find.text(judul), findsNothing);
      await pasangDaftar(tester, lokasi: '/daftar?ke=${Uri.encodeComponent('//contoh.id')}', repo: tanpaProgram());
      expect(find.text(judul), findsNothing);
      final anggota = _repoDengan([programDaftar()])
        ..isiKeanggotaan(uidPesertaContoh, keanggotaanContoh())
        ..isiProgram(_pid, programDaftar());
      await pasangDaftar(tester, lokasi: dariPertemuan, repo: anggota);
      expect(find.text(judul), findsNothing);
      final admin = Pengguna(uid: 'admin-1', nama: 'Admin Contoh', email: 'admin@contoh.id', peran: Peran.admin);
      await pasangDaftar(tester, lokasi: dariPertemuan, repo: tanpaProgram(), pengguna: admin);
      expect(find.text(judul), findsNothing);
    });

    testWidgets('ponsel 320 px dengan teks 200%: tanpa luapan', (tester) async {
      await pasangDaftar(tester, lokasi: dariPertemuan, repo: tanpaProgram(), lebar: 320, tinggi: 640, skala: 2);
      expect(find.text(judul), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('keadaan kosong: mengetuk Instagram membuka akun komunitas', (tester) async {
    final dibuka = <String>[];
    await pasangDaftar(
      tester,
      repo: _repoDengan([]),
      tambahan: [
        pembukaTautanProvider.overrideWithValue((url) async {
          dibuka.add(url);
          return true;
        }),
      ],
    );
    await ketuk(tester, find.text('Pantau Instagram kami'));
    expect(dibuka, [Konfigurasi.urlInstagram]);
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          final repo = _repoDengan([programSemuaJenjang(), programJendela(id: 'prog-dua', pesertaTerisi: 200, bukaTentor: DateTime.utc(2027, 3, 10, 1), tutupTentor: DateTime.utc(2027, 3, 20, 1))])
            ..isiPendaftarSaya(_pid, uidPesertaContoh, pendaftarStatus('ditolak', catatan: 'Berkas belum lengkap, mohon lengkapi data sekolah dan foto.'));
          await pasangDaftar(tester, repo: repo, lebar: lebar, tinggi: tinggi, skala: skala);
          expect(find.text('Bimbel UTBK Angkatan Contoh'), findsWidgets);
          // Telusuri bertahap: kartu program pertama (dengan status ditolak) sampai peran terakhir kartu kedua.
          final h = await telusuriSemua(tester);
          expect(h.teks, containsAll([
            'Pilih programmu',
            'Bimbel UTBK Angkatan Contoh',
            'Tidak diterima',
            'Catatan panitia: Berkas belum lengkap, mohon lengkapi data sekolah dan foto.',
            'Lihat detail program',
            'Kuota sudah penuh.',
            'Daftar sebagai Fasilitator',
          ]));
        });
      }
    }
  });
}
