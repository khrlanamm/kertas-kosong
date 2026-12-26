import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:portal/data/bimbel/model_anggota.dart';
import 'package:portal/data/bimbel/model_kelas.dart';
import 'package:portal/data/bimbel/model_program.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_jadwal.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_peringkat.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_perpustakaan.dart';
import 'package:portal/halaman/bimbel/bersama/halaman_pertemuan.dart';
import 'package:portal/widget/bimbel/bersama/daftar_kehadiran.dart';
import 'package:portal/widget/bimbel/bersama/daftar_materi.dart';
import 'package:portal/widget/bimbel/bersama/komponen_umum.dart';
import 'package:portal/widget/bimbel/bersama/provider_bersama.dart';

import '../bantu/fixture_bimbel.dart';
import 'bantu_bersama.dart';

Pertemuan _p({DateTime? mulai, DateTime? selesai, bool absen = false, DateTime? absenSampai}) => Pertemuan(
  id: 'A_pu_1',
  kelas: 'A',
  mapel: 'pu',
  fase: 1,
  mulai: mulai,
  selesai: selesai,
  absenDibuka: absen,
  absenSampai: absenSampai,
);

final _mulai = DateTime.utc(2027, 3, 15, 5, 30);
final _selesai = DateTime.utc(2027, 3, 15, 7);
const _meet = Meet(id: 'A_pu_1', tautan: 'https://meet.google.com/abc-defg-hij');

void main() {
  setUpAll(siapkanLokal);

  group('aksesMeet', () {
    final p = _p(mulai: _mulai, selesai: _selesai);

    test('belum dijadwalkan', () => expect(aksesMeet(_p(), _meet, _mulai), AksesMeet.tidakDijadwalkan));

    test('tautan kosong, hilang, atau tidak sah', () {
      expect(aksesMeet(p, null, _mulai), AksesMeet.tautanKosong);
      expect(aksesMeet(p, const Meet(id: 'A_pu_1'), _mulai), AksesMeet.tautanKosong);
      expect(aksesMeet(p, const Meet(id: 'A_pu_1', tautan: 'https://contoh.org/x'), _mulai), AksesMeet.tautanKosong);
      expect(aksesMeet(p, const Meet(id: 'A_pu_1', tautan: 'http://meet.google.com/x'), _mulai), AksesMeet.tautanKosong);
    });

    test('aktif tepat 15 menit sebelum mulai', () {
      expect(aksesMeet(p, _meet, _mulai.subtract(const Duration(minutes: 16))), AksesMeet.belumDibuka);
      expect(aksesMeet(p, _meet, _mulai.subtract(const Duration(minutes: 15, seconds: 1))), AksesMeet.belumDibuka);
      expect(aksesMeet(p, _meet, _mulai.subtract(const Duration(minutes: 15))), AksesMeet.aktif);
      expect(aksesMeet(p, _meet, _mulai), AksesMeet.aktif);
    });

    test('selesai: tidak ada tombol, juga bila absen dibuka lagi sesudah selesai (satu aturan dengan beranda peserta)', () {
      expect(aksesMeet(p, _meet, _selesai), AksesMeet.selesai);
      // Sebelumnya Meet tetap aktif selama absen terbuka, sedangkan beranda peserta mematikannya di jam selesai; sekarang
      // keduanya memakai jendela mulai - 15 menit sampai selesai (tabel lengkap di jendela_meet_test.dart).
      final terbuka = _p(mulai: _mulai, selesai: _selesai, absen: true, absenSampai: _selesai.add(const Duration(hours: 1)));
      expect(aksesMeet(terbuka, _meet, _selesai.add(const Duration(minutes: 5))), AksesMeet.selesai);
    });
  });

  group('statusTampil', () {
    test('lima keadaan', () {
      expect(statusTampil(_p(), _mulai), StatusTampil.belumDijadwalkan);
      final p = _p(mulai: _mulai, selesai: _selesai);
      expect(statusTampil(p, _mulai.subtract(const Duration(minutes: 1))), StatusTampil.terjadwal);
      expect(statusTampil(p, _mulai), StatusTampil.berlangsung);
      expect(statusTampil(p, _selesai), StatusTampil.selesai);
      final terbuka = _p(mulai: _mulai, selesai: _selesai, absen: true, absenSampai: _selesai);
      expect(statusTampil(terbuka, _mulai.add(const Duration(minutes: 1))), StatusTampil.absenTerbuka);
    });

    test('program yang sudah berakhir: absen yang masih terbuka tidak disebut terbuka (A-217)', () {
      final terbuka = _p(mulai: _mulai, selesai: _selesai, absen: true, absenSampai: _selesai.add(const Duration(hours: 1)));
      expect(statusTampil(terbuka, _mulai, programAktif: false), StatusTampil.berlangsung);
      expect(statusTampil(terbuka, _selesai, programAktif: false), StatusTampil.selesai);
      expect(statusTampil(terbuka, _mulai.subtract(const Duration(minutes: 1)), programAktif: false), StatusTampil.terjadwal);
      expect(statusTampil(_p(), _mulai, programAktif: false), StatusTampil.belumDijadwalkan);
    });

    test('setiap status punya label dan ikon berbeda (tidak hanya warna)', () {
      expect({for (final s in StatusTampil.values) s.label}, hasLength(StatusTampil.values.length));
      expect({for (final s in StatusTampil.values) s.ikon}, hasLength(StatusTampil.values.length));
    });

    test('pertemuanSelesai menurut jam', () {
      final p = _p(mulai: _mulai, selesai: _selesai);
      expect(pertemuanSelesai(p, _selesai.subtract(const Duration(seconds: 1))), isFalse);
      expect(pertemuanSelesai(p, _selesai), isTrue);
      expect(pertemuanSelesai(_p(), _selesai), isFalse);
    });
  });

  group('teks', () {
    test('platform rekaman dari host', () {
      expect(platformRekaman('https://youtu.be/x').nama, 'YouTube');
      expect(platformRekaman('https://www.youtube.com/watch?v=x').nama, 'YouTube');
      expect(platformRekaman('https://drive.google.com/file/d/x').nama, 'Google Drive');
      expect(platformRekaman('https://us02web.zoom.us/rec/share/x').nama, 'Zoom');
      expect(platformRekaman('https://contoh.org/x').nama, 'contoh.org');
      expect(platformRekaman('bukan tautan').nama, 'Tautan');
    });

    test('nama rapat dari host; yang belum terbaca disebut Google Meet (b1-06)', () {
      for (final u in ['https://zoom.us/j/1', 'https://us05web.zoom.us/j/1']) {
        expect(namaRapat(u), 'Zoom');
      }
      for (final u in ['https://meet.google.com/abc-defg-hij', 'https://evilzoom.us/j/1', '', null]) {
        expect(namaRapat(u), 'Google Meet');
      }
    });

    test('jalur materi sah hanya di folder pertemuan itu', () {
      expect(jalurMateriSah('materi/p1/A_pu_1/A_pu_1_2.pdf', 'p1', 'A_pu_1'), isTrue);
      expect(jalurMateriSah('materi/p1/A_pu_1/', 'p1', 'A_pu_1'), isFalse);
      expect(jalurMateriSah('materi/p2/A_pu_1/A_pu_1_2.pdf', 'p1', 'A_pu_1'), isFalse);
      expect(jalurMateriSah('materi/p1/B_pu_1/B_pu_1_2.pdf', 'p1', 'A_pu_1'), isFalse);
      expect(jalurMateriSah('materi/p1/A_pu_1/../../foto/x', 'p1', 'A_pu_1'), isFalse);
      expect(jalurMateriSah('', 'p1', 'A_pu_1'), isFalse);
    });

    test('ukuran berkas', () {
      expect(formatUkuranBerkas(512), '512 B');
      expect(formatUkuranBerkas(2048), '2 KB');
      expect(formatUkuranBerkas(1572864), '1,5 MB');
    });

    test('rentang fase dan jumlah hadir', () {
      expect(rentangFase(const Fase(no: 1, mulai: '2027-03-01', selesai: '2027-03-14')), '1 Maret 2027 sampai 14 Maret 2027');
      expect(rentangFase(const Fase(no: 1, mulai: 'salah', selesai: '2027-03-14')), '');
      expect(teksJumlahHadir(const []), 'Belum ada yang hadir');
      expect(teksJumlahHadir([absenUji('A_pu_1', 'a')]), '1 hadir');
      expect(teksJumlahHadir([absenUji('A_pu_1', 'a'), absenUji('A_pu_1', 'b', lintas: true)]), '2 hadir, 1 lintas kelas');
    });

    test('judul pertemuan: judul bila ada, selain itu mapel dan kelas', () {
      final program = programUji();
      expect(judulPertemuan(program, _p()), 'Penalaran Umum - Kelas A');
      expect(judulPertemuan(program, pertemuanUji('A', 'pu', 1, judul: 'Logika')), 'Logika');
    });
  });

  group('TampilProgram', () {
    TampilProgram t({Keanggotaan? anggota, bool admin = false, ProgramBimbel? program}) =>
        TampilProgram(program: program ?? programUji(), uid: 'u', admin: admin, anggota: anggota);
    final sekarang = DateTime.utc(2027, 3, 15, 5);

    test('peserta diterima: kelas dan Meet', () {
      final x = t(anggota: anggotaUji(PeranProgram.peserta, kelas: 'B'));
      expect(x.peserta, isTrue);
      expect(x.kelas, 'B');
      expect(x.bolehMeetPada(sekarang), isTrue);
      expect(x.staf, isFalse);
    });

    test('menunggu: tanpa peran dan tanpa Meet', () {
      final x = t(anggota: anggotaUji(PeranProgram.peserta, diterima: false));
      expect(x.peran, isNull);
      expect(x.peserta, isFalse);
      expect(x.kelas, isNull);
      expect(x.bolehMeetPada(sekarang), isFalse);
    });

    test('staf dan admin', () {
      expect(t(anggota: anggotaUji(PeranProgram.tentor)).staf, isTrue);
      expect(t(anggota: anggotaUji(PeranProgram.fasilitator)).fasilitator, isTrue);
      expect(t(admin: true).bolehMeetPada(sekarang), isTrue);
      expect(t().bolehMeetPada(sekarang), isFalse);
    });

    test('program selesai atau lewat tanggal berakhir: tanpa Meet, juga untuk admin (A-222)', () {
      final anggota = anggotaUji(PeranProgram.peserta);
      final ditutup = programUji(status: StatusProgram.selesai);
      final berakhir = programUji(berakhir: sekarang);
      for (final program in [ditutup, berakhir]) {
        expect(t(anggota: anggota, program: program).bolehMeetPada(sekarang), isFalse);
        expect(t(admin: true, program: program).bolehMeetPada(sekarang), isFalse);
      }
      expect(t(anggota: anggota, program: berakhir).bolehMeetPada(sekarang.subtract(const Duration(minutes: 1))), isTrue);
    });
  });

  group('aksesibilitas', () {
    final halaman = <String, Widget Function()>{
      'jadwal': () => const HalamanJadwalProgram(),
      'perpustakaan': () => const HalamanPerpustakaan(),
      'peringkat': () => const HalamanPeringkat(),
    };

    for (final e in halaman.entries) {
      testWidgets('${e.key}: sasaran sentuh dan label tombol', (tester) async {
        final handle = tester.ensureSemantics();
        await pasangHalaman(
          tester,
          e.value(),
          anggota: anggotaUji(PeranProgram.peserta),
          pertemuan: pertemuanLengkap(),
          meet: const [Meet(id: 'A_pu_2', tautan: tautanMeet)],
          sekarang: DateTime.utc(2027, 3, 15, 5, 20),
          siapkan: (r) {
            r.isiPeringkat(idProgramContoh, [skorUji('u1', 'Andi Satu', 100), skorUji(uidPesertaContoh, 'Rani Contoh', 60)]);
            r.isiAbsenSaya(idProgramContoh, uidPesertaContoh, const []);
            r.isiAbstrakSaya(idProgramContoh, uidPesertaContoh, const []);
          },
        );
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });
    }

    testWidgets('pertemuan: sasaran sentuh dan label tombol', (tester) async {
      final handle = tester.ensureSemantics();
      await pasangPertemuan(
        tester,
        (pid, id) => HalamanPertemuan(programId: pid, pertemuanId: id),
        anggota: anggotaUji(PeranProgram.peserta),
        siapkan: isiDasarPertemuan(
          'A_pu_1',
          materi: [materiUji('A_pu_1', 1, JenisMateri.tautan, judul: 'Latihan', url: 'https://contoh.org/soal'), materiUji('A_pu_1', 2, JenisMateri.berkas, judul: 'Slide', path: 'materi/$idProgramContoh/A_pu_1/A_pu_1_2.pdf')],
        ),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });
}
