import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/layanan/bimbel/galat_bimbel.dart';

import '../bantu/fake_fungsi_bimbel.dart';
import '../bantu/fake_repo_bimbel.dart';
import '../bantu/fixture_bimbel.dart';
import 'bantu_daftar.dart';
import '../bantu/bantu_telusur.dart';

const String _pid = idProgramContoh;

FakeRepoBimbel _repo(ProgramBimbel? program, {PendaftarProgram? saya}) {
  final repo = FakeRepoBimbel()..isiProgram(program?.id ?? _pid, program);
  if (program != null) {
    repo.isiPendaftarSaya(program.id, uidPesertaContoh, saya);
  }
  return repo;
}

void main() {
  setUpAll(siapkanLokal);

  testWidgets('memuat: indikator dan pesan', (tester) async {
    await pasangDaftar(tester, lokasi: '/program/$_pid', repo: FakeRepoBimbel(), tunggu: false);
    expect(find.text('Memuat program'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('program tidak ada: kartu ramah dan tombol ke program lain', (tester) async {
    final repo = _repo(null)..isiProgramTerbit([]);
    final p = await pasangDaftar(tester, lokasi: '/program/$_pid', repo: repo);
    expect(find.text('Program tidak ditemukan'), findsOneWidget);
    await ketuk(tester, find.text('Lihat program lain'));
    expect(p.lokasi, '/daftar');
  });

  testWidgets('program yang ditolak rules (draf) dianggap tidak ada, bukan galat izin', (tester) async {
    final repo = FakeRepoBimbel()..gagal(KunciRepo.program(_pid), const GalatBimbel(kode: 'permission-denied', pesan: 'Kamu tidak punya izin untuk melakukan ini.'));
    await pasangDaftar(tester, lokasi: '/program/$_pid', repo: repo);
    expect(find.text('Program tidak ditemukan'), findsOneWidget);
    expect(find.text('Kamu tidak punya izin untuk melakukan ini.'), findsNothing);
  });

  testWidgets('galat lain: pesan dan Coba lagi', (tester) async {
    final repo = FakeRepoBimbel()..gagal(KunciRepo.program(_pid), const GalatBimbel(kode: 'unavailable', pesan: GalatBimbel.pesanTakTerjangkau));
    await pasangDaftar(tester, lokasi: '/program/$_pid', repo: repo);
    expect(find.text(GalatBimbel.pesanTakTerjangkau), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
  });

  group('bimbel', () {
    testWidgets('berisi: judul, deskripsi, struktur, kartu peran dengan info, jendela, dan kuota', (tester) async {
      await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programSemuaJenjang()));
      expect(find.text('Bimbel UTBK Angkatan Contoh'), findsOneWidget);
      expect(find.textContaining('Program contoh', findRichText: true), findsOneWidget);
      expect(find.text('Struktur program'), findsOneWidget);
      expect(find.text('2 kelas, 7 mapel, 3 fase'), findsOneWidget);
      expect(find.text('Kelas A'), findsOneWidget);
      expect(find.text('Kelas B'), findsOneWidget);
      expect(find.text('Penalaran Umum'), findsOneWidget);
      expect(find.text('Fase 1: 1 Maret 2027 sampai 14 Maret 2027'), findsOneWidget);
      expect(find.text('Fase 3: 29 Maret 2027 sampai 11 April 2027'), findsOneWidget);
      expect(find.textContaining('Terbuka untuk siswa kelas 12 dan alumni.', findRichText: true), findsOneWidget);
      expect(find.textContaining('Pendaftaran terbuka untuk mahasiswa dan alumni.', findRichText: true), findsNWidgets(2));
      expect(find.textContaining('Dibuka sampai'), findsNWidgets(3));
      expect(find.text('Kuota 200 orang, tersisa 200.'), findsOneWidget);
      for (final peran in ['Peserta', 'Tentor', 'Fasilitator']) {
        expect(find.text('Daftar sebagai $peran'), findsOneWidget);
      }
      // Yang dibatasi hanya program bimbel: pendaftar seminar tidak boleh mengira ia tidak bisa ikut.
      expect(find.textContaining('satu program bimbel yang sedang berjalan. Peserta seminar tetap boleh ikut bimbel.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('panduan peran dibuka dengan ketukan', (tester) async {
      await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programDaftar()));
      expect(find.text('Panduan peserta'), findsOneWidget);
      expect(find.text('Panduan tentor'), findsOneWidget);
      expect(find.text('Panduan fasilitator'), findsOneWidget);
      await ketuk(tester, find.text('Panduan tentor'));
      expect(find.textContaining('Panduan tentor.', findRichText: true), findsOneWidget);
    });

    testWidgets('tombol Daftar sebagai membuka formulir', (tester) async {
      final repo = _repo(programSemuaJenjang());
      final p = await pasangDaftar(tester, lokasi: '/program/$_pid', repo: repo);
      await ketuk(tester, find.text('Daftar sebagai Fasilitator'));
      expect(p.lokasi, '/program/$_pid/daftar/fasilitator');
      expect(find.byKey(const ValueKey('isian-pengalaman')), findsOneWidget);
    });

    testWidgets('status tidak diterima: "Untuk:", alasan, dan Buka profil yang kembali ke halaman ini', (tester) async {
      final p = await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programDaftar()));
      expect(find.text('Untuk: Siswa SMA, Gap Year.'), findsOneWidget);
      expect(find.textContaining('Pendaftaran tentor hanya untuk Mahasiswa/Lulusan S1, Mahasiswa/Lulusan S2. Status di profilmu: Siswa SMA.'), findsOneWidget);
      expect(find.text('Daftar sebagai Peserta'), findsOneWidget);
      expect(find.text('Daftar sebagai Tentor'), findsNothing);
      await ketuk(tester, find.text('Buka profil').first);
      expect(p.lokasi, '/profil');
      expect(find.text('Profil palsu ke=/program/$_pid'), findsOneWidget);
    });

    testWidgets('jendela tutup dan penuh: tidak ada tombol daftar', (tester) async {
      final program = programJendela(bukaTentor: DateTime.utc(2027, 3, 10, 1), tutupTentor: DateTime.utc(2027, 3, 20, 1), tutupFasilitator: DateTime.utc(2027, 1, 20, 1), pesertaTerisi: 200);
      await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(program));
      expect(find.textContaining('Belum dibuka. Pendaftaran dibuka'), findsOneWidget);
      expect(find.text('Pendaftaran sudah ditutup.'), findsOneWidget);
      expect(find.text('Kuota sudah penuh.'), findsOneWidget);
      expect(find.textContaining('Daftar sebagai'), findsNothing);
    });

    testWidgets('kuota penuh: yang sudah terdaftar tetap bisa mengubah dan membatalkan, orang baru tidak bisa mendaftar', (tester) async {
      final penuh = programDaftar(timpa: {'jumlahPendaftar': 200, 'seleksi': 'otomatis'});
      for (final status in ['menunggu', 'diterima']) {
        await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(penuh, saya: pendaftarStatus(status)));
        expect(find.text('Ubah data'), findsNWidgets(2), reason: '$status: kartu status dan kartu peserta');
        expect(find.text('Batalkan pendaftaran'), findsOneWidget, reason: status);
        expect(find.text('Kuota sudah penuh.'), findsNothing, reason: status);
      }
      await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(penuh));
      expect(find.text('Kuota sudah penuh.'), findsOneWidget);
      expect(find.text('Daftar sebagai Peserta'), findsNothing);
    });

    testWidgets('program selesai: tidak membuka pendaftaran', (tester) async {
      await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programDaftar(timpa: {'status': 'selesai'})));
      expect(find.text('Program ini sudah tidak membuka pendaftaran.'), findsOneWidget);
      expect(find.text('Pendaftaran sudah ditutup.'), findsNWidgets(3));
      expect(find.textContaining('Daftar sebagai'), findsNothing);
      expect(find.text('Selesai'), findsOneWidget);
      expect(find.byKey(const ValueKey('spanduk-draf')), findsNothing);
    });

    testWidgets('draf (dibuka admin): ditandai draf, keadaan peran menurut tanggalnya, dan tombol daftarnya mati (A-199)', (tester) async {
      // Status admin tidak ada hubungannya dengan pratinjau: tanpa ajakan memperbarui profil di kartu mana pun.
      final p = await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programDaftar(timpa: {'status': 'draf'})), pengguna: penggunaLengkap(jenjang: Kontrak.jenjangSma));
      expect(find.text('Draf. Siswa belum bisa melihat halaman ini.'), findsOneWidget);
      expect(find.textContaining('Dibuka sampai'), findsNWidgets(3));
      expect(find.textContaining('sudah ditutup'), findsNothing);
      expect(find.textContaining('tidak membuka pendaftaran'), findsNothing);
      expect(find.text('Buka profil'), findsNothing);
      for (final peran in ['Peserta', 'Tentor', 'Fasilitator']) {
        expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Daftar sebagai $peran')).onPressed, isNull, reason: peran);
      }
      expect(find.byKey(const ValueKey('aksi-bawah-pilih-peran')), findsNothing);
      await ketuk(tester, find.textContaining('Terbuka untuk siswa kelas 12 dan alumni.', findRichText: true));
      expect(p.lokasi, '/program/$_pid', reason: 'kartunya tidak bisa ditekan');
    });

    testWidgets('terbit: tanpa tanda draf atau selesai, dan tombol daftarnya hidup', (tester) async {
      await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programSemuaJenjang()));
      expect(find.byKey(const ValueKey('spanduk-draf')), findsNothing);
      expect(find.text('Selesai'), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Daftar sebagai Peserta')).onPressed, isNotNull);
    });

    testWidgets('menunggu: status, Buka beranda, Ubah data hanya di kartu perannya, dan Batalkan pendaftaran', (tester) async {
      final repo = _repo(programDaftar(), saya: pendaftarStatus('menunggu', peran: 'tentor'));
      final p = await pasangDaftar(tester, lokasi: '/program/$_pid', repo: repo);
      expect(find.text('Menunggu verifikasi'), findsOneWidget);
      expect(find.text('Ubah data'), findsNWidgets(2)); // kartu status dan kartu tentor
      expect(find.text('Daftar sebagai Peserta'), findsNothing);
      expect(find.text('Batalkan pendaftaran'), findsOneWidget);
      await ketuk(tester, find.text('Buka beranda'));
      expect(p.lokasi, '/beranda');
    });

    testWidgets('Batalkan pendaftaran: konfirmasi lalu memanggil fungsi dengan id program', (tester) async {
      final fungsi = FakeFungsiBimbel()..atur(Kontrak.callableBatalDaftarProgram, {'dibatalkan': true});
      await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programDaftar(), saya: pendaftarStatus('menunggu')), fungsi: fungsi);
      await ketuk(tester, find.text('Batalkan pendaftaran'));
      expect(find.text('Batalkan pendaftaran?'), findsOneWidget);
      // Batal pada dialog: tidak memanggil fungsi.
      await ketuk(tester, find.text('Tidak'));
      expect(fungsi.panggilanUntuk(Kontrak.callableBatalDaftarProgram), isEmpty);
      await ketuk(tester, find.text('Batalkan pendaftaran'));
      await ketuk(tester, find.text('Ya, batalkan'));
      final panggilan = fungsi.panggilanUntuk(Kontrak.callableBatalDaftarProgram);
      expect(panggilan, hasLength(1));
      expect(panggilan.single.data, {'programId': _pid});
      expect(fungsi.kunciPanggilan, [Kontrak.callableBatalDaftarProgram], reason: 'hanya batal daftar; keluarProgram tidak ikut terpanggil');
      expect(find.text('Pendaftaran dibatalkan.'), findsOneWidget);
    });

    for (final (nama, waktu, akhir) in [
      ('selama dibuka', waktuBuka, 'Kamu bisa mendaftar lagi sampai 20 Feb 2027, 23.59 WIB.'),
      ('sesudah ditutup', waktuSesudahTutup, 'Pendaftaran sudah ditutup, jadi kamu tidak bisa mendaftar lagi di program ini.'),
    ]) {
      testWidgets('dialog batal $nama: menyebut yang ikut terhapus dan apakah bisa mendaftar lagi', (tester) async {
        await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programDaftar(), saya: pendaftarStatus('menunggu')), sekarang: waktu);
        await ketuk(tester, find.text('Batalkan pendaftaran'));
        expect(find.text('Pendaftaranmu beserta jawaban dan berkas yang sudah kamu kirim akan dihapus. $akhir'), findsOneWidget);
      });
    }

    testWidgets('Batalkan pendaftaran yang sudah diputuskan: pesan server tampil', (tester) async {
      final fungsi = FakeFungsiBimbel()
        ..aturGalat(Kontrak.callableBatalDaftarProgram, const GalatBimbel(kode: 'failed-precondition', pesan: 'Pendaftaran ini sudah diputuskan panitia. Untuk mundur, buka halaman Data saya.'));
      await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programDaftar(), saya: pendaftarStatus('menunggu')), fungsi: fungsi);
      await ketuk(tester, find.text('Batalkan pendaftaran'));
      await ketuk(tester, find.text('Ya, batalkan'));
      expect(find.text('Pendaftaran ini sudah diputuskan panitia. Untuk mundur, buka halaman Data saya.'), findsOneWidget);
    });

    testWidgets('diterima (seleksi manual): kelas tampil, tanpa Batalkan pendaftaran', (tester) async {
      await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programDaftar(), saya: pendaftarStatus('diterima', kelas: 'A')));
      expect(find.text('Kamu diterima di Kelas A.'), findsOneWidget);
      expect(find.text('Batalkan pendaftaran'), findsNothing);
      expect(find.text('Buka beranda'), findsOneWidget);
    });

    group('program selesai dan keanggotaannya (A-199)', () {
      Future<void> pasang(WidgetTester tester, {required Keanggotaan? anggota, String status = 'diterima'}) => pasangDaftar(
        tester,
        lokasi: '/program/$_pid',
        repo: _repo(programDaftar(timpa: {'status': 'selesai'}), saya: pendaftarStatus(status, kelas: status == 'diterima' ? 'A' : null))
          ..isiKeanggotaan(uidPesertaContoh, anggota),
      );

      testWidgets('masih menunjuk program ini: Buka beranda', (tester) async {
        await pasang(tester, anggota: keanggotaanPesertaContoh());
        expect(find.text('Buka beranda'), findsOneWidget);
        expect(find.text('Peringkat akhir'), findsNothing);
      });

      testWidgets('sudah pindah atau hilang: peringkat akhir dan perpustakaan program ini, bukan beranda program lain', (tester) async {
        for (final anggota in [null, const Keanggotaan(uid: uidPesertaContoh, programId: 'prog-baru')]) {
          await pasang(tester, anggota: anggota);
          expect(find.text('Buka beranda'), findsNothing);
          expect(find.widgetWithText(FilledButton, 'Peringkat akhir'), findsOneWidget);
          expect(find.widgetWithText(OutlinedButton, 'Perpustakaan'), findsOneWidget);
        }
      });

      testWidgets('yang tidak sempat diputuskan: tanpa keduanya', (tester) async {
        await pasang(tester, anggota: null, status: 'menunggu');
        expect(find.text('Buka beranda'), findsNothing);
        expect(find.text('Peringkat akhir'), findsNothing);
        expect(find.text('Perpustakaan'), findsNothing);
      });
    });

    testWidgets('ditolak: alasan tampil, tanpa tombol beranda, ubah, atau daftar', (tester) async {
      await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programDaftar(), saya: pendaftarStatus('ditolak', catatan: 'Berkas belum lengkap.')));
      expect(find.text('Tidak diterima'), findsOneWidget);
      expect(find.text('Catatan panitia: Berkas belum lengkap.'), findsOneWidget);
      expect(find.text('Buka beranda'), findsNothing);
      expect(find.text('Ubah data'), findsNothing);
      expect(find.textContaining('Daftar sebagai'), findsNothing);
    });
  });

  group('seminar', () {
    ProgramBimbel seminar([Map<String, Object?> timpa = const {}]) => seminarDaftar(timpa: timpa);

    testWidgets('waktu acara, tempat, kuota, dan satu kartu peserta; tanpa struktur bimbel', (tester) async {
      final s = seminar();
      await pasangDaftar(tester, lokasi: '/program/${s.id}', repo: _repo(s));
      expect(find.text('Seminar Contoh'), findsOneWidget);
      expect(find.text('Sabtu, 6 Maret 2027'), findsOneWidget);
      expect(find.text('Aula Contoh'), findsOneWidget);
      expect(find.text('Kuota 1000 orang, tersisa 997.'), findsOneWidget);
      expect(find.text('Peserta'), findsOneWidget);
      expect(find.text('Tentor'), findsNothing);
      expect(find.text('Struktur program'), findsNothing);
      expect(find.text('Daftar seminar'), findsOneWidget);
    });

    testWidgets('seminar selesai: berlabel Selesai, tanpa sisa kuota, dan tidak lagi berkata sampai jumpa (A-199)', (tester) async {
      final s = seminar({'status': 'selesai'});
      await pasangDaftar(tester, lokasi: '/program/${s.id}', repo: _repo(s, saya: pendaftarStatus('diterima')));
      expect(find.text('Selesai'), findsOneWidget);
      expect(find.text('Seminar ini sudah selesai.'), findsOneWidget);
      expect(find.textContaining('Sampai jumpa'), findsNothing);
      expect(find.textContaining('Kuota'), findsNothing);
      expect(find.text('Daftar seminar'), findsNothing);
    });

    testWidgets('seminar draf: ditandai draf, sedang dibuka menurut tanggalnya, dan tombolnya mati (A-199)', (tester) async {
      final s = seminar({'status': 'draf'});
      await pasangDaftar(tester, lokasi: '/program/${s.id}', repo: _repo(s));
      expect(find.byKey(const ValueKey('spanduk-draf')), findsOneWidget);
      expect(find.textContaining('Dibuka sampai'), findsOneWidget);
      expect(find.text('Kuota 1000 orang, tersisa 997.'), findsOneWidget);
      expect(find.textContaining('sudah ditutup'), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Daftar seminar')).onPressed, isNull);
      expect(find.byKey(const ValueKey('aksi-bawah-daftar')), findsNothing);
    });

    testWidgets('Daftar seminar membuka formulir seminar', (tester) async {
      final s = seminar();
      final p = await pasangDaftar(tester, lokasi: '/program/${s.id}', repo: _repo(s));
      await ketuk(tester, find.text('Daftar seminar'));
      expect(p.lokasi, '/program/${s.id}/daftar/peserta');
    });

    testWidgets('menunggu: status, ubah, dan batal (tanpa tombol beranda)', (tester) async {
      final s = seminar();
      await pasangDaftar(tester, lokasi: '/program/${s.id}', repo: _repo(s, saya: pendaftarStatus('menunggu')));
      expect(find.text('Menunggu verifikasi'), findsOneWidget);
      expect(find.text('Ubah data'), findsOneWidget);
      expect(find.text('Batalkan pendaftaran'), findsOneWidget);
      expect(find.text('Buka beranda'), findsNothing);
      expect(find.text('Daftar seminar'), findsNothing);
    });

    testWidgets('diterima otomatis selama pendaftaran dibuka: masih bisa dibatalkan (semantik lama)', (tester) async {
      final s = seminar();
      await pasangDaftar(tester, lokasi: '/program/${s.id}', repo: _repo(s, saya: pendaftarStatus('diterima')));
      expect(find.textContaining('Sampai jumpa di acara'), findsOneWidget);
      expect(find.text('Batalkan pendaftaran'), findsOneWidget);
    });

    testWidgets('kuota penuh: yang sudah terdaftar tetap bisa mengubah dan melepas kursinya, orang baru tidak bisa mendaftar', (tester) async {
      final s = seminar({'kuota': 3});
      await pasangDaftar(tester, lokasi: '/program/${s.id}', repo: _repo(s, saya: pendaftarStatus('diterima')));
      expect(find.text('Ubah data'), findsOneWidget);
      expect(find.text('Batalkan pendaftaran'), findsOneWidget);
      expect(find.text('Kuota sudah penuh.'), findsNothing);
      await pasangDaftar(tester, lokasi: '/program/${s.id}', repo: _repo(s));
      expect(find.text('Kuota sudah penuh.'), findsOneWidget);
      expect(find.text('Daftar seminar'), findsNothing);
    });

    testWidgets('status tidak diterima seminar: alasan dan Buka profil, tanpa tombol daftar', (tester) async {
      final s = seminar({
        'pendaftaran': {
          'peserta': {'jenjang': ['s1', 's2']},
        },
      });
      await pasangDaftar(tester, lokasi: '/program/${s.id}', repo: _repo(s));
      expect(find.textContaining('Seminar ini hanya untuk Mahasiswa/Lulusan S1, Mahasiswa/Lulusan S2.'), findsOneWidget);
      expect(find.text('Buka profil'), findsOneWidget);
      expect(find.text('Daftar seminar'), findsNothing);
    });

    testWidgets('pendaftaran ditutup: tidak ada tombol daftar', (tester) async {
      final s = seminar();
      await pasangDaftar(tester, lokasi: '/program/${s.id}', repo: _repo(s), sekarang: waktuSesudahTutup);
      expect(find.text('Pendaftaran sudah ditutup.'), findsOneWidget);
      expect(find.text('Daftar seminar'), findsNothing);
    });
  });

  group('deskripsi panjang dan aksi di bilah bawah ponsel', () {
    final panjang = [for (var i = 1; i <= 30; i++) 'Paragraf deskripsi nomor $i.'].join('\n\n');

    testWidgets('deskripsi panjang dipendekkan; Selengkapnya membuka, Sembunyikan menutup', (tester) async {
      await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programSemuaJenjang(timpa: {'deskripsi': panjang})));
      expect(find.text('Selengkapnya'), findsOneWidget);
      final tinggiPendek = tester.getSize(find.byKey(const ValueKey('deskripsi-lipat'))).height;
      expect(tinggiPendek, greaterThanOrEqualTo(48));
      final atasStruktur = tester.getTopLeft(find.text('Struktur program')).dy;
      await ketuk(tester, find.text('Selengkapnya'));
      expect(find.text('Sembunyikan'), findsOneWidget);
      await tester.ensureVisible(find.text('Struktur program'));
      await tester.pumpAndSettle();
      await ketuk(tester, find.text('Sembunyikan'));
      expect(find.text('Selengkapnya'), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Struktur program')).dy, closeTo(atasStruktur, 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('deskripsi pendek: tanpa Selengkapnya', (tester) async {
      await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programSemuaJenjang()));
      expect(find.text('Selengkapnya'), findsNothing);
    });

    testWidgets('ponsel, bimbel terbuka: Pilih peran di bilah bawah menggulir ke kartu peran', (tester) async {
      await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programSemuaJenjang(timpa: {'deskripsi': panjang})));
      final tombol = find.byKey(const ValueKey('aksi-bawah-pilih-peran'));
      expect(tombol, findsOneWidget);
      expect(tester.getRect(tombol).bottom, lessThanOrEqualTo(844));
      await tester.tap(tombol);
      await tester.pumpAndSettle();
      final judul = tester.getRect(find.text('Peran dan pendaftaran'));
      expect(judul.top, greaterThanOrEqualTo(0));
      expect(judul.bottom, lessThan(tester.getRect(tombol).top));
    });

    testWidgets('layar lebar atau tanpa aksi: tanpa bilah bawah', (tester) async {
      await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programSemuaJenjang()), lebar: 1280, tinggi: 800);
      expect(find.byKey(const ValueKey('aksi-bawah-pilih-peran')), findsNothing);
      await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programDaftar(timpa: {'status': 'selesai'})));
      expect(find.byKey(const ValueKey('aksi-bawah-pilih-peran')), findsNothing);
      await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programSemuaJenjang(), saya: pendaftarStatus('menunggu')));
      expect(find.byKey(const ValueKey('aksi-bawah-pilih-peran')), findsNothing);
    });

    testWidgets('ponsel, seminar terbuka: Daftar sekarang membuka formulir seminar', (tester) async {
      final s = seminarDaftar();
      final p = await pasangDaftar(tester, lokasi: '/program/${s.id}', repo: _repo(s));
      expect(find.text('Daftar seminar'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('aksi-bawah-daftar')));
      await tester.pumpAndSettle();
      expect(p.lokasi, '/program/${s.id}/daftar/peserta');
    });
  });

  group('ukuran layar dan skala teks', () {
    for (final (lebar, tinggi) in ukuranLayar) {
      for (final skala in skalaTeks) {
        testWidgets('${lebar.toInt()}x${tinggi.toInt()} skala $skala', (tester) async {
          await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programDaftar(), saya: pendaftarStatus('ditolak', catatan: 'Berkas belum lengkap.')), lebar: lebar, tinggi: tinggi, skala: skala);
          // Tiap keadaan ditelusuri bertahap dari kartu status sampai peran terakhir.
          final a = await telusuriSemua(tester);
          expect(a.teks, containsAll([
            'Bimbel UTBK Angkatan Contoh',
            'Tidak diterima',
            'Catatan panitia: Berkas belum lengkap.',
            'Struktur program',
            'Kelas A',
            'Penalaran Umum',
            'Penalaran Matematika',
            'Fase 3: 29 Maret 2027 sampai 11 April 2027',
            'Peran dan pendaftaran',
            'Panduan peserta',
            'Tentor',
            'Fasilitator',
            'Panduan fasilitator',
          ]));
          await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(programDaftar(), saya: pendaftarStatus('menunggu', peran: 'tentor')), lebar: lebar, tinggi: tinggi, skala: skala);
          final b = await telusuriSemua(tester);
          expect(b.teks, containsAll([
            'Menunggu verifikasi',
            'Pendaftaranmu sebagai tentor sudah masuk dan sedang ditinjau panitia.',
            'Ubah data',
            'Batalkan pendaftaran',
            'Struktur program',
            'Kelas A',
            'Penalaran Umum',
            'Penalaran Matematika',
            'Fase 3: 29 Maret 2027 sampai 11 April 2027',
            'Peran dan pendaftaran',
            'Panduan peserta',
            'Tentor',
            'Fasilitator',
            'Panduan fasilitator',
          ]));
          final s = seminarDaftar();
          await pasangDaftar(tester, lokasi: '/program/${s.id}', repo: _repo(s, saya: pendaftarStatus('menunggu')), lebar: lebar, tinggi: tinggi, skala: skala);
          final c = await telusuriSemua(tester);
          expect(c.teks, containsAll([
            'Seminar Contoh',
            'Menunggu verifikasi',
            'Ubah data',
            'Batalkan pendaftaran',
            'Aula Contoh',
            'Kuota 1000 orang, tersisa 997.',
          ]));
          await pasangDaftar(tester, lokasi: '/program/$_pid', repo: _repo(null), lebar: lebar, tinggi: tinggi, skala: skala);
          final d = await telusuriSemua(tester);
          expect(d.teks, containsAll([
            'Program tidak ditemukan',
            'Program ini tidak ada atau belum dibuka.',
            'Lihat program lain',
          ]));
        });
      }
    }
  });
}
