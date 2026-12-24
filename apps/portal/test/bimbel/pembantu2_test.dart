import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/util/bimbel/jadwal_grid.dart';
import 'package:portal/util/bimbel/kesiapan_ui.dart';
import 'package:portal/util/bimbel/penempatan.dart';

FaseJadwal fase(int no, String mulai, String selesai) => (no: no, nama: 'Fase $no', mulai: mulai, selesai: selesai);

/// Waktu WIB: tanggal `YYYY-MM-DD`, jam, menit.
DateTime wib(String tanggal, int jam, [int menit = 0]) {
  final b = tanggal.split('-').map(int.parse).toList();
  return DateTime.utc(b[0], b[1], b[2], jam, menit).subtract(const Duration(hours: 7));
}

String teksBentrok(PeringatanBentrok b) => '${b.jenis}|${b.ids.join('+')}|${b.uid ?? ''}';

JadwalPertemuan jp(String id, DateTime? mulai, DateTime? selesai) => (pertemuanId: id, mulai: mulai, selesai: selesai);

void main() {
  group('batasFase', () {
    test('tepat 00:00 WIB hari mulai dan 00:00 WIB sehari setelah hari selesai', () {
      final r = batasFase(fase(1, '2027-01-01', '2027-01-07'));
      expect(r.awal, DateTime.utc(2026, 12, 31, 17));
      expect(r.akhirEksklusif, DateTime.utc(2027, 1, 7, 17));
      expect(r.awal.isUtc, isTrue);
    });

    test('tahun kabisat: 29 Februari ada, 1 Maret menyusul', () {
      final kabisat = batasFase(fase(1, '2028-02-27', '2028-02-29'));
      expect(kabisat.akhirEksklusif, DateTime.utc(2028, 2, 29, 17));
      final biasa = batasFase(fase(1, '2027-02-27', '2027-02-28'));
      expect(biasa.akhirEksklusif, DateTime.utc(2027, 2, 28, 17));
      expect(geserTanggal('2028-02-28', 1), '2028-02-29');
      expect(geserTanggal('2027-02-28', 1), '2027-03-01');
      expect(geserTanggal('2027-01-01', -1), '2026-12-31');
      expect(geserTanggal('2027-12-31', 1), '2028-01-01');
    });

    test('tanggal tidak sah ditolak', () {
      expect(tanggalWibValid('2027-02-29'), isFalse);
      expect(tanggalWibValid('2028-02-29'), isTrue);
      expect(tanggalWibValid('2027-13-01'), isFalse);
      expect(tanggalWibValid('2027-1-1'), isFalse);
      expect(() => batasFase(fase(1, '2027-02-29', '2027-03-05')), throwsArgumentError);
    });
  });

  group('periksaWaktu', () {
    final f = fase(2, '2027-01-01', '2027-01-07');

    test('mulai tepat 00:00 WIB hari pertama sah, 1 ms sebelumnya di luar rentang', () {
      expect(periksaWaktu(f, wib('2027-01-01', 0), wib('2027-01-01', 2)), isNull);
      final sebelum = wib('2027-01-01', 0).subtract(const Duration(milliseconds: 1));
      expect(periksaWaktu(f, sebelum, wib('2027-01-01', 2)), 'Waktu di luar rentang Fase 2.');
    });

    test('selesai tepat 00:00 WIB sehari setelah hari terakhir sah, 1 ms sesudahnya di luar', () {
      expect(periksaWaktu(f, wib('2027-01-07', 18), wib('2027-01-08', 0)), isNull);
      final sesudah = wib('2027-01-08', 0).add(const Duration(milliseconds: 1));
      expect(periksaWaktu(f, wib('2027-01-07', 18), sesudah), 'Waktu di luar rentang Fase 2.');
      expect(periksaWaktu(f, wib('2027-01-08', 9), wib('2027-01-08', 11)), 'Waktu di luar rentang Fase 2.');
    });

    test('selesai harus setelah mulai (sama dan terbalik)', () {
      expect(periksaWaktu(f, wib('2027-01-03', 9), wib('2027-01-03', 9)), 'Jam selesai harus setelah jam mulai.');
      expect(periksaWaktu(f, wib('2027-01-03', 10), wib('2027-01-03', 9)), 'Jam selesai harus setelah jam mulai.');
    });

    test('durasi 15 menit sampai 6 jam, kedua batas ikut', () {
      expect(periksaWaktu(f, wib('2027-01-03', 9), wib('2027-01-03', 9, 14)), 'Durasi pertemuan harus 15 menit sampai 6 jam.');
      expect(periksaWaktu(f, wib('2027-01-03', 9), wib('2027-01-03', 9, 15)), isNull);
      expect(periksaWaktu(f, wib('2027-01-03', 9), wib('2027-01-03', 15)), isNull);
      expect(periksaWaktu(f, wib('2027-01-03', 9), wib('2027-01-03', 15, 1)), 'Durasi pertemuan harus 15 menit sampai 6 jam.');
    });

    test('pesan di luar rentang menyebut nama fase', () {
      final lain = (no: 3, nama: 'Tryout Akhir', mulai: '2027-02-01', selesai: '2027-02-02');
      expect(periksaWaktu(lain, wib('2027-03-01', 9), wib('2027-03-01', 10)), 'Waktu di luar rentang Tryout Akhir.');
    });

    test('fase kabisat: 29 Februari penuh sah, 1 Maret pukul 00.00 hanya sebagai batas selesai', () {
      final k = fase(1, '2028-02-28', '2028-02-29');
      expect(periksaWaktu(k, wib('2028-02-29', 20), wib('2028-03-01', 0)), isNull);
      expect(periksaWaktu(k, wib('2028-03-01', 0), wib('2028-03-01', 1)), 'Waktu di luar rentang Fase 1.');
      final biasa = fase(1, '2027-02-27', '2027-02-28');
      expect(periksaWaktu(biasa, wib('2027-02-28', 20), wib('2027-03-01', 0)), isNull);
    });
  });

  test('diLuarFase: tepat di kedua batas masih di dalam, 1 ms sebelum atau sesudahnya di luar (A-207)', () {
    final f = fase(1, '2027-01-04', '2027-01-10');
    final (awal, akhir) = (wib('2027-01-04', 0), wib('2027-01-11', 0));
    const satuMs = Duration(milliseconds: 1);
    const satuJam = Duration(hours: 1);
    expect(diLuarFase(f, awal, awal.add(satuJam)), isFalse);
    expect(diLuarFase(f, akhir.subtract(satuJam), akhir), isFalse);
    expect(diLuarFase(f, awal.subtract(satuMs), awal.add(satuJam)), isTrue);
    expect(diLuarFase(f, akhir.subtract(satuJam), akhir.add(satuMs)), isTrue);
  });

  test('selesaiMengikuti: lama pertemuan tetap saat jam mulainya dipindah (A-207)', () {
    const duaJam = Duration(hours: 2);
    ({TimeOfDay jam, bool hariBerikut}) jam(int j, [int m = 0]) => (jam: TimeOfDay(hour: j, minute: m), hariBerikut: false);
    expect(selesaiMengikuti(mulai: const TimeOfDay(hour: 10, minute: 0), lama: duaJam), jam(12));
    expect(selesaiMengikuti(mulai: const TimeOfDay(hour: 19, minute: 0), lama: duaJam), jam(21), reason: 'semula 22.00 sampai 00.00');
    expect(selesaiMengikuti(mulai: const TimeOfDay(hour: 0, minute: 0), lama: duaJam), jam(2));
    expect(selesaiMengikuti(mulai: const TimeOfDay(hour: 8, minute: 45), lama: const Duration(minutes: 100)), jam(10, 25));
    expect(
      selesaiMengikuti(mulai: const TimeOfDay(hour: 22, minute: 0), lama: duaJam),
      (jam: const TimeOfDay(hour: 0, minute: 0), hariBerikut: true),
      reason: 'selesai tepat tengah malam',
    );
    expect(selesaiMengikuti(mulai: const TimeOfDay(hour: 23, minute: 0), lama: duaJam), isNull, reason: 'melewati tengah malam');
  });

  group('usulanBerurutan', () {
    const jam = TimeOfDay(hour: 19, minute: 0);

    test('satu mapel per hari, kelas A lalu B, id memakai nomor fase', () {
      final f = fase(1, '2027-01-04', '2027-01-10');
      final h = usulanBerurutan(
        fase: f,
        mapelUrut: ['pu', 'pk', 'lbi'],
        kelasUrut: ['A', 'B'],
        tanggalAwal: '2027-01-04',
        jamMulai: jam,
        durasiMenit: 90,
      );
      expect(h.diLuarRentang, isEmpty);
      expect(h.usulan.map((u) => u.pertemuanId), ['A_pu_1', 'B_pu_1', 'A_pk_1', 'B_pk_1', 'A_lbi_1', 'B_lbi_1']);
      expect(h.usulan[0].mulai, wib('2027-01-04', 19));
      expect(h.usulan[0].selesai, wib('2027-01-04', 20, 30));
      expect(h.usulan[1].mulai, wib('2027-01-04', 20, 30));
      expect(h.usulan[1].selesai, wib('2027-01-04', 22));
      expect(h.usulan[2].mulai, wib('2027-01-05', 19));
      expect(h.usulan[4].mulai, wib('2027-01-06', 19));
    });

    test('hari libur dilewati, termasuk libur beruntun dan libur di tanggal awal', () {
      final h = usulanBerurutan(
        fase: fase(1, '2027-01-04', '2027-01-20'),
        mapelUrut: ['pu', 'pk', 'lbi'],
        kelasUrut: ['A'],
        tanggalAwal: '2027-01-04',
        jamMulai: jam,
        durasiMenit: 60,
        hariLibur: ['2027-01-04', '2027-01-05', '2027-01-07'],
      );
      expect(h.usulan.map((u) => u.mulai), [wib('2027-01-06', 19), wib('2027-01-08', 19), wib('2027-01-09', 19)]);
    });

    test('pertemuan yang keluar rentang fase ditandai terpisah, tidak hilang', () {
      // Fase 3 hari, 5 mapel x 2 kelas: 3 hari muat, 2 mapel (4 pertemuan) keluar.
      final h = usulanBerurutan(
        fase: fase(1, '2027-01-04', '2027-01-06'),
        mapelUrut: ['pu', 'ppu', 'pbm', 'pk', 'lbi'],
        kelasUrut: ['A', 'B'],
        tanggalAwal: '2027-01-04',
        jamMulai: jam,
        durasiMenit: 60,
      );
      expect(h.usulan.length, 6);
      expect(h.diLuarRentang.map((u) => u.pertemuanId), ['A_pk_1', 'B_pk_1', 'A_lbi_1', 'B_lbi_1']);
      expect(h.diLuarRentang.first.mulai, wib('2027-01-07', 19));
    });

    test('hari libur bisa mendorong mapel keluar rentang', () {
      final h = usulanBerurutan(
        fase: fase(1, '2027-01-04', '2027-01-05'),
        mapelUrut: ['pu', 'pk'],
        kelasUrut: ['A'],
        tanggalAwal: '2027-01-04',
        jamMulai: jam,
        durasiMenit: 60,
        hariLibur: ['2027-01-05'],
      );
      expect(h.usulan.map((u) => u.pertemuanId), ['A_pu_1']);
      expect(h.diLuarRentang.map((u) => u.pertemuanId), ['A_pk_1']);
    });

    test('semua kelas selesai di hari yang sama; tepat 24.00 masih boleh, lewat tengah malam ditolak (A-207)', () {
      HasilUsulan buat(TimeOfDay jamMulai, List<String> kelas, {int durasi = 90}) => usulanBerurutan(
        fase: fase(1, '2027-01-04', '2027-01-10'),
        mapelUrut: ['pu', 'pk'],
        kelasUrut: kelas,
        tanggalAwal: '2027-01-04',
        jamMulai: jamMulai,
        durasiMenit: durasi,
        hariLibur: ['2027-01-05'],
      );
      Matcher ditolak(String pesan) => throwsA(isA<FormatException>().having((e) => e.message, 'message', pesan));

      final pas = buat(const TimeOfDay(hour: 21, minute: 0), ['A', 'B']);
      expect(pas.diLuarRentang, isEmpty);
      expect(pas.usulan.map((u) => u.pertemuanId), ['A_pu_1', 'B_pu_1', 'A_pk_1', 'B_pk_1']);
      expect(pas.usulan[1].selesai, wib('2027-01-05', 0));
      expect(
        () => buat(const TimeOfDay(hour: 21, minute: 0), ['A', 'B', 'C']),
        ditolak('3 kelas x 90 menit mulai 21.00 selesai lewat tengah malam. Majukan jam mulai atau kurangi durasinya.'),
      );
      // Tanpa pemeriksaan ini kelas B jatuh 00.30 pada 5 Januari, yang ditandai libur.
      expect(
        () => buat(const TimeOfDay(hour: 22, minute: 30), ['A', 'B'], durasi: 120),
        ditolak('2 kelas x 120 menit mulai 22.30 selesai lewat tengah malam. Majukan jam mulai atau kurangi durasinya.'),
      );
    });

    test('tanggal awal sebelum fase ditandai di luar rentang', () {
      final h = usulanBerurutan(
        fase: fase(1, '2027-01-04', '2027-01-10'),
        mapelUrut: ['pu'],
        kelasUrut: ['A'],
        tanggalAwal: '2027-01-03',
        jamMulai: jam,
        durasiMenit: 60,
      );
      expect(h.usulan, isEmpty);
      expect(h.diLuarRentang.single.pertemuanId, 'A_pu_1');
    });

    test('durasi di luar 15..360 menit dan tanggal tidak sah ditolak', () {
      FaseJadwal f() => fase(1, '2027-01-04', '2027-01-10');
      HasilUsulan buat(int durasi, [String tanggal = '2027-01-04']) => usulanBerurutan(
            fase: f(),
            mapelUrut: ['pu'],
            kelasUrut: ['A'],
            tanggalAwal: tanggal,
            jamMulai: const TimeOfDay(hour: 8, minute: 0),
            durasiMenit: durasi,
          );
      expect(() => buat(14), throwsArgumentError);
      expect(() => buat(361), throwsArgumentError);
      expect(buat(15).usulan.length, 1);
      expect(buat(360).usulan.length, 1);
      expect(() => buat(60, '2027-02-30'), throwsArgumentError);
    });

    test('rencana penuh 42 pertemuan: 3 fase x 7 mapel x 2 kelas, lengkap dan tanpa bentrok', () {
      const mapel = ['pu', 'ppu', 'pbm', 'pk', 'lbi', 'lbe', 'pm'];
      final fases = [
        fase(1, '2027-01-04', '2027-01-10'),
        fase(2, '2027-01-18', '2027-01-24'),
        fase(3, '2027-02-01', '2027-02-07'),
      ];
      final jadwal = <JadwalPertemuan>[];
      for (final f in fases) {
        final h = usulanBerurutan(
          fase: f,
          mapelUrut: mapel,
          kelasUrut: ['A', 'B'],
          tanggalAwal: f.mulai,
          jamMulai: jam,
          durasiMenit: 90,
        );
        expect(h.diLuarRentang, isEmpty);
        expect(h.usulan.length, 14);
        jadwal.addAll(h.usulan.map((u) => jp(u.pertemuanId, u.mulai, u.selesai)));
      }
      expect(jadwal.length, 42);
      expect(jadwal.map((j) => j.pertemuanId).toSet().length, 42);
      expect(ringkasanKelengkapan(jadwal), (terisi: 42, total: 42));
      final orang = {
        for (final m in mapel) ...{'A_$m': ['tentor-$m-a', 'fas-$m'], 'B_$m': ['tentor-$m-b', 'fas-$m']},
      };
      expect(peringatanBentrok(jadwal: jadwal, orangPerSlot: orang), isEmpty);
    });
  });

  group('usulanSalinDariFase', () {
    final f1 = fase(1, '2027-01-04', '2027-01-10');
    final f2 = fase(2, '2027-01-18', '2027-01-24');

    test('geser sesuai selisih tanggal mulai, jam WIB tetap, id pindah ke fase tujuan', () {
      final sumber = [
        jp('A_pu_1', wib('2027-01-04', 19), wib('2027-01-04', 20, 30)),
        jp('B_pu_1', wib('2027-01-04', 20, 30), wib('2027-01-04', 22)),
        jp('A_pk_1', wib('2027-01-05', 19), wib('2027-01-05', 20, 30)),
      ];
      expect(selisihHariFase(f1, f2), 14);
      final h = usulanSalinDariFase(jadwalSumber: sumber, faseSumber: f1, faseTujuan: f2);
      expect(h.diLuarRentang, isEmpty);
      expect(h.usulan.map((u) => u.pertemuanId), ['A_pu_2', 'B_pu_2', 'A_pk_2']);
      expect(h.usulan[0].mulai, wib('2027-01-18', 19));
      expect(h.usulan[1].selesai, wib('2027-01-18', 22));
      expect(h.usulan[2].mulai, wib('2027-01-19', 19));
    });

    test('yang belum berjadwal dan milik fase lain dilewati', () {
      final sumber = [
        jp('A_pu_1', null, null),
        jp('A_pk_1', wib('2027-01-05', 19), null),
        jp('A_lbi_2', wib('2027-01-18', 19), wib('2027-01-18', 20)),
        jp('rusak', wib('2027-01-05', 19), wib('2027-01-05', 20)),
      ];
      final h = usulanSalinDariFase(jadwalSumber: sumber, faseSumber: f1, faseTujuan: f2);
      expect(h.usulan, isEmpty);
      expect(h.diLuarRentang, isEmpty);
    });

    test('geserHari eksplisit yang membuat jadwal keluar rentang tujuan ditandai terpisah', () {
      final sumber = [
        jp('A_pu_1', wib('2027-01-04', 19), wib('2027-01-04', 20)),
        jp('A_pk_1', wib('2027-01-10', 19), wib('2027-01-10', 20)),
      ];
      final h = usulanSalinDariFase(jadwalSumber: sumber, faseSumber: f1, faseTujuan: f2, geserHari: 15);
      // 10 Januari + 15 hari = 25 Januari, sehari setelah fase tujuan berakhir (24 Januari).
      expect(h.usulan.map((u) => u.pertemuanId), ['A_pu_2']);
      expect(h.diLuarRentang.map((u) => u.pertemuanId), ['A_pk_2']);
      final pendek = usulanSalinDariFase(
        jadwalSumber: sumber,
        faseSumber: f1,
        faseTujuan: fase(2, '2027-01-18', '2027-01-20'),
        geserHari: 14,
      );
      expect(pendek.usulan.map((u) => u.pertemuanId), ['A_pu_2']);
      expect(pendek.diLuarRentang.map((u) => u.pertemuanId), ['A_pk_2']);
    });

    test('geser melewati 29 Februari kabisat dengan benar', () {
      final f = fase(1, '2028-02-26', '2028-03-03');
      final tujuan = fase(2, '2028-03-04', '2028-03-10');
      final h = usulanSalinDariFase(
        jadwalSumber: [jp('A_pu_1', wib('2028-02-28', 19), wib('2028-02-28', 20))],
        faseSumber: f,
        faseTujuan: tujuan,
      );
      expect(selisihHariFase(f, tujuan), 7);
      expect(h.usulan.single.mulai, wib('2028-03-06', 19));
    });
  });

  group('usulanSamakan', () {
    final jadwalA = [
      jp('A_pu_1', wib('2027-01-04', 19), wib('2027-01-04', 20, 30)),
      jp('A_pk_1', wib('2027-01-05', 19), wib('2027-01-05', 20, 30)),
      jp('A_pm_1', null, null),
      jp('B_pu_1', wib('2027-01-04', 21), wib('2027-01-04', 22)),
    ];

    test('selisih menit: kelas B tepat setelah A', () {
      final h = usulanSamakan(jadwalKelasA: jadwalA, selisihMenit: 90);
      expect(h.usulan.map((u) => u.pertemuanId), ['B_pu_1', 'B_pk_1']);
      expect(h.usulan[0].mulai, wib('2027-01-04', 20, 30));
      expect(h.usulan[0].selesai, wib('2027-01-04', 22));
    });

    test('selisih hari dan nol (jam sama)', () {
      final hari = usulanSamakan(jadwalKelasA: jadwalA, selisihHari: 1);
      expect(hari.usulan[0].mulai, wib('2027-01-05', 19));
      final nol = usulanSamakan(jadwalKelasA: jadwalA);
      expect(nol.usulan[1].mulai, wib('2027-01-05', 19));
    });

    test('rentang fase diperiksa bila fase diberikan', () {
      final f = fase(1, '2027-01-04', '2027-01-05');
      final h = usulanSamakan(jadwalKelasA: jadwalA, selisihHari: 1, fase: [f]);
      expect(h.usulan.map((u) => u.pertemuanId), ['B_pu_1']);
      expect(h.diLuarRentang.map((u) => u.pertemuanId), ['B_pk_1']);
      expect(h.diLuarRentang.single.mulai, wib('2027-01-06', 19));
    });

    test('kelas sumber dan tujuan bisa diganti', () {
      final h = usulanSamakan(jadwalKelasA: jadwalA, kelasSumber: 'B', kelasTujuan: 'C', selisihMenit: 60);
      expect(h.usulan.single.pertemuanId, 'C_pu_1');
    });
  });

  group('peringatanBentrok', () {
    test('kelas yang sama beririsan; bersentuhan tidak dihitung', () {
      final jadwal = [
        jp('A_pu_1', wib('2027-01-04', 19), wib('2027-01-04', 21)),
        jp('A_pk_1', wib('2027-01-04', 20), wib('2027-01-04', 22)),
        jp('A_lbi_1', wib('2027-01-04', 22), wib('2027-01-04', 23)),
      ];
      final w = peringatanBentrok(jadwal: jadwal);
      expect(w.map(teksBentrok), ['kelas|A_pk_1+A_pu_1|']);
    });

    test('kelas berbeda di jam yang sama tanpa orang bersama tidak bentrok', () {
      final jadwal = [
        jp('A_pu_1', wib('2027-01-04', 19), wib('2027-01-04', 21)),
        jp('B_pk_1', wib('2027-01-04', 19), wib('2027-01-04', 21)),
      ];
      expect(peringatanBentrok(jadwal: jadwal, orangPerSlot: {'A_pu': ['t1', 'f1'], 'B_pk': ['t2', 'f2']}), isEmpty);
    });

    test('fasilitator satu mapel di dua kelas yang berjalan bersamaan: bentrok orang lintas kelas', () {
      final jadwal = [
        jp('A_pu_1', wib('2027-01-04', 19), wib('2027-01-04', 21)),
        jp('B_pu_1', wib('2027-01-04', 20), wib('2027-01-04', 22)),
      ];
      final w = peringatanBentrok(jadwal: jadwal, orangPerSlot: {
        'A_pu': ['tentor-a', 'fas-pu'],
        'B_pu': ['tentor-b', 'fas-pu'],
      });
      expect(w.map(teksBentrok), ['orang|A_pu_1+B_pu_1|fas-pu']);
    });

    test('tentor dua kelas dan kelas sama sekaligus menghasilkan dua jenis, kelas lebih dulu', () {
      final jadwal = [
        jp('A_pu_1', wib('2027-01-04', 19), wib('2027-01-04', 21)),
        jp('A_pk_1', wib('2027-01-04', 19), wib('2027-01-04', 21)),
      ];
      final w = peringatanBentrok(jadwal: jadwal, orangPerSlot: {
        'A_pu': ['t1', 'f1'],
        'A_pk': ['t1', 'f1'],
      });
      expect(w.map((e) => (e.jenis, e.uid)), [('kelas', null), ('orang', 'f1'), ('orang', 't1')]);
      expect(w.every((e) => e.ids.length == 2 && e.ids[0].compareTo(e.ids[1]) < 0), isTrue);
    });

    test('pertemuan belum berjadwal, selesai <= mulai, dan id rusak diabaikan; pasangan tidak ganda', () {
      final jadwal = [
        jp('A_pu_1', null, null),
        jp('A_pk_1', wib('2027-01-04', 19), null),
        jp('A_lbi_1', wib('2027-01-04', 21), wib('2027-01-04', 19)),
        jp('rusak', wib('2027-01-04', 19), wib('2027-01-04', 21)),
        jp('A_pm_1', wib('2027-01-04', 19), wib('2027-01-04', 21)),
      ];
      expect(peringatanBentrok(jadwal: jadwal), isEmpty);
    });

    test('keluaran terurut dan stabil untuk tiga pertemuan saling tumpuk', () {
      final jadwal = [
        jp('A_pu_1', wib('2027-01-04', 19), wib('2027-01-04', 21)),
        jp('A_pk_1', wib('2027-01-04', 19), wib('2027-01-04', 21)),
        jp('A_lbi_1', wib('2027-01-04', 19), wib('2027-01-04', 21)),
      ];
      final w = peringatanBentrok(jadwal: jadwal);
      expect(w.map((e) => e.ids.join('+')), ['A_lbi_1+A_pk_1', 'A_lbi_1+A_pu_1', 'A_pk_1+A_pu_1']);
    });
  });

  group('ringkasanKelengkapan', () {
    test('terisi hanya bila mulai dan selesai ada; kosong', () {
      expect(ringkasanKelengkapan(const []), (terisi: 0, total: 0));
      final j = [
        jp('A_pu_1', wib('2027-01-04', 19), wib('2027-01-04', 20)),
        jp('A_pk_1', wib('2027-01-04', 19), null),
        jp('A_lbi_1', null, wib('2027-01-04', 19)),
        jp('A_pm_1', null, null),
      ];
      expect(ringkasanKelengkapan(j), (terisi: 1, total: 4));
    });
  });

  group('uraiPertemuan', () {
    test('mengikuti aturan id server', () {
      expect(uraiPertemuan('A_pu_1'), (kelas: 'A', mapel: 'pu', fase: 1));
      expect(uraiPertemuan('B_lbi_12'), (kelas: 'B', mapel: 'lbi', fase: 12));
      expect(uraiPertemuan('A_pu_0'), isNull);
      expect(uraiPertemuan('A_pu_13'), isNull);
      expect(uraiPertemuan('A_pu_01'), isNull);
      expect(uraiPertemuan('A_pu'), isNull);
      expect(uraiPertemuan('A_PU_1'), isNull);
    });
  });

  group('penempatan', () {
    KandidatPenempatan k(String uid, String peran, List<String> pilihan, {String status = 'diterima'}) =>
        (uid: uid, nama: 'Nama $uid', peran: peran, status: status, pilihanMapel: pilihan);
    SlotPenempatan s(String kelas, String mapel, List<String> tentor, List<String> fasilitator) =>
        (id: '${kelas}_$mapel', kelas: kelas, mapel: mapel, tentor: tentor, fasilitator: fasilitator);
    String teksSel(SelMatriks e) => '${e.jenis}|${e.kelas ?? ''}|${e.slotIds.join(',')}|${e.uid.join(',')}|${e.seragam}';
    Set<String> jenis(HasilPenempatan h) => h.peringatan.map((p) => p.jenis).toSet();

    final kandidat = [
      k('t1', 'tentor', ['pu']),
      k('t2', 'tentor', ['pk']),
      k('t3', 'tentor', ['pu', 'pk']),
      k('f1', 'fasilitator', ['pu']),
      k('f2', 'fasilitator', ['pk']),
      k('f3', 'fasilitator', ['pu', 'pk'], status: 'menunggu'),
    ];

    test('hitungan uid berbeda; tentor di dua slot hanya peringatan lunak', () {
      final h = periksaPenempatan(
        slot: [
          s('A', 'pu', ['t1'], ['f1']),
          s('B', 'pu', ['t3'], ['f1']),
          s('A', 'pk', ['t2'], ['f2']),
          s('B', 'pk', ['t2'], ['f2']),
        ],
        kandidat: kandidat,
        targetTentor: 3,
        targetFasilitator: 2,
      );
      // t2 memegang dua slot -> hanya peringatan lunak tentorLebihDariSatuSlot.
      expect(h.hitungTentor, 3);
      expect(h.hitungFasilitator, 2);
      expect(jenis(h), {JenisPeringatanPenempatan.tentorLebihDariSatuSlot});
      expect(h.peringatan.single.lunak, isTrue);
      expect(h.peringatan.single.uid, 't2');
    });

    test('tanpa peringatan sama sekali', () {
      final h = periksaPenempatan(
        slot: [s('A', 'pu', ['t1'], ['f1']), s('B', 'pu', ['t3'], ['f1'])],
        kandidat: kandidat,
        targetTentor: 2,
        targetFasilitator: 1,
      );
      expect(h.peringatan, isEmpty);
      expect(h.hitungTentor, 2);
      expect(h.hitungFasilitator, 1);
    });

    test('slot kosong: tanpa tentor dan tanpa fasilitator dilaporkan terpisah per slot', () {
      final h = periksaPenempatan(
        slot: [s('A', 'pu', [], ['f1']), s('B', 'pu', ['t1'], []), s('A', 'pk', [], [])],
        kandidat: kandidat,
      );
      expect(
        h.peringatan.map((p) => '${p.jenis}:${p.slotId}'),
        [
          'slotTanpaTentor:A_pu',
          'slotTanpaFasilitator:B_pu',
          'slotTanpaTentor:A_pk',
          'slotTanpaFasilitator:A_pk',
        ],
      );
      expect(h.peringatan.every((p) => p.lunak), isTrue);
    });

    test('fasilitator memegang lebih dari satu mapel (bukan lunak); dua kelas satu mapel boleh', () {
      final ok = periksaPenempatan(
        slot: [s('A', 'pu', ['t1'], ['f1']), s('B', 'pu', ['t3'], ['f1'])],
        kandidat: kandidat,
      );
      expect(jenis(ok), isEmpty);
      final h = periksaPenempatan(
        slot: [s('A', 'pu', ['t1'], ['f1']), s('A', 'pk', ['t2'], ['f1'])],
        kandidat: kandidat,
      );
      final p = h.peringatan.singleWhere((e) => e.jenis == JenisPeringatanPenempatan.fasilitatorLebihDariSatuMapel);
      expect(p.uid, 'f1');
      expect(p.lunak, isTrue);
      expect(p.pesan, contains('pu, pk'));
    });

    test('orang belum diterima, atau peran tidak cocok, atau tidak dikenal: peringatan keras', () {
      final h = periksaPenempatan(
        slot: [
          s('A', 'pu', ['t1', 'f1'], ['f3']),
          s('B', 'pu', ['hantu'], ['f1']),
        ],
        kandidat: [...kandidat, k('t4', 'tentor', ['pu'], status: 'ditolak')],
      );
      final belum = h.peringatan.where((p) => p.jenis == JenisPeringatanPenempatan.belumDiterima).toList();
      // f1 di sisi tentor (peran salah), f3 menunggu, hantu tidak dikenal.
      expect(belum.map((p) => p.uid), ['f1', 'f3', 'hantu']);
      expect(belum.every((p) => !p.lunak), isTrue);
      final tolak = periksaPenempatan(
        slot: [s('A', 'pu', ['t4'], ['f1'])],
        kandidat: [...kandidat, k('t4', 'tentor', ['pu'], status: 'ditolak')],
      );
      expect(jenis(tolak), {JenisPeringatanPenempatan.belumDiterima});
      // Orang yang belum diterima tidak ikut diperiksa preferensinya.
      expect(jenis(h).contains(JenisPeringatanPenempatan.tidakCocokPreferensi), isFalse);
    });

    test('yang ditolak atau tidak terdaftar lagi diminta dihapus; yang menunggu disebut belum diterima', () {
      final h = periksaPenempatan(
        slot: [s('A', 'pu', ['t5'], ['f3']), s('B', 'pu', ['t4'], ['f4'])],
        kandidat: [
          ...kandidat,
          k('t4', 'tentor', ['pu'], status: 'ditolak'),
          k('t5', 'tentor', [], status: 'tidakAda'),
          k('f4', 'fasilitator', [], status: 'tidakAda'),
        ],
      );
      expect(jenis(h), {JenisPeringatanPenempatan.belumDiterima});
      expect(h.peringatan.every((p) => !p.lunak), isTrue);
      expect(h.peringatan.map((p) => p.pesan), [
        'Nama t5 tidak lagi diterima sebagai tentor. Hapus dari slot A_pu.',
        'Nama f3 belum diterima sebagai fasilitator, jadi belum bisa ditempatkan di slot A_pu.',
        'Nama t4 tidak lagi diterima sebagai tentor. Hapus dari slot B_pu.',
        'Nama f4 tidak lagi diterima sebagai fasilitator. Hapus dari slot B_pu.',
      ]);
    });

    test('tidak cocok preferensi bersifat lunak', () {
      final h = periksaPenempatan(slot: [s('A', 'pk', ['t1'], ['f1'])], kandidat: kandidat);
      final p = h.peringatan.where((e) => e.jenis == JenisPeringatanPenempatan.tidakCocokPreferensi).toList();
      expect(p.map((e) => e.uid), ['t1', 'f1']);
      expect(p.every((e) => e.lunak && e.slotId == 'A_pk'), isTrue);
    });

    test('jumlah tidak sesuai target; null berarti tidak diperiksa', () {
      final slot = [s('A', 'pu', ['t1'], ['f1']), s('B', 'pu', ['t3'], ['f1'])];
      final h = periksaPenempatan(slot: slot, kandidat: kandidat, targetTentor: 14, targetFasilitator: 7);
      expect(jenis(h), {JenisPeringatanPenempatan.jumlahTentorTidakSesuai, JenisPeringatanPenempatan.jumlahFasilitatorTidakSesuai});
      expect(h.peringatan.first.pesan, 'Tentor ditempatkan 2 orang, target 14.');
      expect(periksaPenempatan(slot: slot, kandidat: kandidat).peringatan, isEmpty);
      expect(periksaPenempatan(slot: slot, kandidat: kandidat, targetTentor: 2).peringatan, isEmpty);
    });

    test('duplikat uid di satu slot dilaporkan sekali dan dihitung satu kali', () {
      final h = periksaPenempatan(slot: [s('A', 'pu', ['t1', 't1'], ['f1'])], kandidat: kandidat);
      expect(h.peringatan.where((p) => p.jenis == JenisPeringatanPenempatan.duplikatDiSlot).length, 1);
      expect(h.hitungTentor, 1);
    });

    test('tentor di tiga slot dilaporkan sekali', () {
      final h = periksaPenempatan(
        slot: [s('A', 'pu', ['t3'], ['f1']), s('B', 'pu', ['t3'], ['f1']), s('A', 'pk', ['t3'], ['f2'])],
        kandidat: kandidat,
      );
      final p = h.peringatan.where((e) => e.jenis == JenisPeringatanPenempatan.tentorLebihDariSatuSlot).toList();
      expect(p.length, 1);
      expect(p.single.pesan, contains('3 slot'));
    });

    test('masukan kosong', () {
      final h = periksaPenempatan(slot: const [], kandidat: const [], targetTentor: 0, targetFasilitator: 0);
      expect(h.hitungTentor, 0);
      expect(h.peringatan, isEmpty);
      expect(matriks(const []), isEmpty);
    });

    test('matriks: baris per mapel, tentor tiap kelas lalu fasilitator gabungan', () {
      final slot = [
        s('A', 'pu', ['t1'], ['f1']),
        s('B', 'pu', ['t3'], ['f1']),
        s('A', 'pk', ['t2'], ['f2']),
        s('B', 'pk', [], ['f2', 'f3']),
      ];
      final m = matriks(slot);
      expect(m.map((b) => b.mapel), ['pu', 'pk']);
      final pu = m[0].sel;
      expect(pu.length, 3);
      expect(teksSel(pu[0]), 'tentor|A|A_pu|t1|true');
      expect(teksSel(pu[1]), 'tentor|B|B_pu|t3|true');
      expect(teksSel(pu[2]), 'fasilitator||A_pu,B_pu|f1|true');
      final pk = m[1].sel;
      expect(pk[1].uid, isEmpty);
      expect(pk[2].uid, ['f2', 'f3']);
      expect(pk[2].seragam, isFalse);
    });

    test('matriks mengikuti urutan eksplisit dan menampilkan sel tanpa slot sebagai kosong', () {
      final m = matriks([s('A', 'pu', ['t1'], ['f1'])], kelasUrut: ['A', 'B'], mapelUrut: ['pk', 'pu']);
      expect(m.map((b) => b.mapel), ['pk', 'pu']);
      expect(m[0].sel[0].slotIds, isEmpty);
      expect(m[1].sel[0].uid, ['t1']);
      expect(m[1].sel[1].slotIds, isEmpty);
    });

    test('kandidatTersedia tentor: belum ditempatkan atau menempati sel itu, cocok preferensi dulu', () {
      final slot = [s('A', 'pu', ['t1'], ['f1']), s('B', 'pu', [], []), s('A', 'pk', ['t2'], [])];
      final ke = kandidatTersedia(slot, kandidat, (slotId: 'B_pu', peran: 'tentor'));
      // t1 dan t2 sudah ditempatkan di slot lain; hanya t3 yang bebas.
      expect(ke.map((e) => e.uid), ['t3']);
      final sendiri = kandidatTersedia(slot, kandidat, (slotId: 'A_pu', peran: 'tentor'));
      expect(sendiri.map((e) => e.uid), ['t1', 't3']);
    });

    test('kandidatTersedia mengurutkan cocok preferensi sebelum yang tidak, lalu nama', () {
      final banyak = [
        k('x1', 'tentor', ['pk']),
        k('x2', 'tentor', ['pu']),
        k('x3', 'tentor', ['pu']),
      ];
      final slot = [s('A', 'pu', [], [])];
      final h = kandidatTersedia(slot, banyak, (slotId: 'A_pu', peran: 'tentor'));
      expect(h.map((e) => e.uid), ['x2', 'x3', 'x1']);
    });

    test('kandidatTersedia mengurutkan menurut nomor pilihan mapel slot: pilihan 1 sebelum pilihan 2', () {
      final banyak = [
        k('x1', 'tentor', ['pk', 'pu']),
        k('x2', 'tentor', ['pu', 'pk']),
        k('x3', 'tentor', ['pm']),
        k('x4', 'tentor', ['pm', 'pk', 'pu']),
      ];
      final slot = [s('A', 'pu', [], [])];
      final h = kandidatTersedia(slot, banyak, (slotId: 'A_pu', peran: 'tentor'));
      expect(h.map((e) => e.uid), ['x2', 'x1', 'x4', 'x3']);
    });

    test('nomorPilihan, teksPreferensi, dan teksPilihanMapel', () {
      final x = k('x', 'tentor', ['pk', 'pu', 'pm']);
      expect(nomorPilihan(x, 'pk'), 1);
      expect(nomorPilihan(x, 'pm'), 3);
      expect(nomorPilihan(x, 'lbe'), isNull);
      expect(teksPreferensi(2), 'Pilihan 2');
      expect(teksPreferensi(null), 'Bukan pilihan mapel ini');
      expect(teksPilihanMapel(['pk', 'pu', 'pm'], (m) => m.toUpperCase()), '1. PK, 2. PU, 3. PM');
      expect(teksPilihanMapel(['pk'], (m) => m.toUpperCase()), 'PK');
      expect(teksPilihanMapel(const [], (m) => m), '');
    });

    test('kandidatTersedia fasilitator: kelas lain di mapel sama tidak menghalangi, mapel lain menghalangi', () {
      final slot = [s('A', 'pu', ['t1'], ['f1']), s('B', 'pu', [], []), s('A', 'pk', ['t2'], ['f2'])];
      final extra = [...kandidat, k('f4', 'fasilitator', ['pu'])];
      final ke = kandidatTersedia(slot, extra, (slotId: 'B_pu', peran: 'fasilitator'));
      // f1 sudah memegang pu di A (boleh), f2 memegang pk (tidak), f3 belum diterima (tidak), f4 bebas.
      expect(ke.map((e) => e.uid), ['f1', 'f4']);
    });

    test('kandidatSudahDitempatkan: pemegang sel lain beserta slotnya, kecuali yang sudah ada di sel itu', () {
      final orang = [
        k('x1', 'tentor', ['pm']),
        k('x2', 'tentor', ['pk', 'pu']),
        k('x3', 'tentor', ['pu']),
        k('x4', 'tentor', ['pu']),
        k('x5', 'tentor', ['pu'], status: 'menunggu'),
        k('g1', 'fasilitator', ['pu']),
        k('g2', 'fasilitator', ['pk']),
      ];
      final slot = [s('A', 'pu', ['x3'], ['g1']), s('B', 'pu', ['x1'], []), s('A', 'pk', ['x1', 'x2', 'x3', 'x5'], ['g2']), s('A', 'pm', [], ['g1'])];
      List<String> isi(String slotId, String peran) => [
        for (final t in kandidatSudahDitempatkan(slot, orang, (slotId: slotId, peran: peran))) '${t.kandidat.uid}: ${t.slot.map((s) => s.id).join(', ')}',
      ];
      // x3 sudah di sel itu, x4 belum ditempatkan, x5 belum diterima. Pilihan 2 (x2) sebelum yang bukan pilihannya (x1).
      expect(isi('A_pu', 'tentor'), ['x2: A_pk', 'x1: B_pu, A_pk']);
      expect(isi('B_pu', 'tentor'), ['x3: A_pu, A_pk', 'x2: A_pk']);
      // Satu sel fasilitator mencakup semua kelas mapelnya: g1 di kelas A sudah memegang sel PU.
      expect(isi('B_pu', 'fasilitator'), ['g2: A_pk']);
      expect(isi('A_pk', 'fasilitator'), ['g1: A_pu, A_pm']);
      expect(isi('Z_pu', 'tentor'), isEmpty);
    });

    test('kandidatTersedia: peran salah, belum diterima, dan slot tidak ada tidak muncul', () {
      final slot = [s('A', 'pu', [], [])];
      expect(kandidatTersedia(slot, kandidat, (slotId: 'A_pu', peran: 'fasilitator')).map((e) => e.uid), ['f1', 'f2']);
      expect(kandidatTersedia(slot, kandidat, (slotId: 'Z_pu', peran: 'tentor')), isEmpty);
    });
  });

  group('kesiapan_ui', () {
    ButirKesiapan b(String kode, String langkah, [String? pesan]) => (kode: kode, pesan: pesan ?? 'Pesan $kode', langkah: langkah);

    test('semua siap: tujuh langkah berurutan, tanpa tombol', () {
      final t = terjemahkanKesiapan((tahap: 'terbit', blokir: const [], peringatan: const []));
      expect(t.langkah.map((l) => l.langkah), langkahEditor);
      expect(langkahEditor, ['info', 'struktur', 'pendaftaran', 'pendaftar', 'penempatan', 'jadwal', 'poin']);
      expect(t.langkah.every((l) => l.status == StatusLangkah.siap), isTrue);
      expect(t.siap, isTrue);
      expect(t.jumlahPerluPerhatian, 0);
      expect(t.tombol, isEmpty);
      expect(t.judulTahap, 'Siap diterbitkan');
    });

    test('blokir mengalahkan peringatan pada langkah yang sama; status per langkah', () {
      final t = terjemahkanKesiapan((
        tahap: 'terbit',
        blokir: [b('tanpaKelas', 'struktur'), b('berakhirSalah', 'info')],
        peringatan: [b('panduanKosong', 'pendaftaran'), b('slotKosong', 'struktur'), b('tanpaMeet', 'jadwal')],
      ));
      expect(t.untukLangkah('info')!.status, StatusLangkah.terblokir);
      expect(t.untukLangkah('struktur')!.status, StatusLangkah.terblokir);
      expect(t.untukLangkah('struktur')!.jumlah, 2);
      expect(t.untukLangkah('pendaftaran')!.status, StatusLangkah.perhatian);
      expect(t.untukLangkah('jadwal')!.status, StatusLangkah.perhatian);
      expect(t.untukLangkah('pendaftar')!.status, StatusLangkah.siap);
      expect(t.untukLangkah('poin')!.status, StatusLangkah.siap);
      expect(t.jumlahBlokir, 2);
      expect(t.jumlahPeringatan, 3);
      expect(t.jumlahPerluPerhatian, 5);
      expect(t.adaBlokir, isTrue);
      expect(t.siap, isFalse);
    });

    test('tombol perbaiki: blokir dulu, lalu menurut urutan langkah editor, dengan label', () {
      final t = terjemahkanKesiapan((
        tahap: 'mulaiKelas',
        blokir: [b('b2', 'jadwal'), b('b1', 'info')],
        peringatan: [b('p3', 'poin'), b('p1', 'pendaftar'), b('p2', 'penempatan')],
      ));
      expect(t.tombol.map((e) => e.kode), ['b1', 'b2', 'p1', 'p2', 'p3']);
      expect(t.tombol.map((e) => e.langkah), ['info', 'jadwal', 'pendaftar', 'penempatan', 'poin']);
      expect(t.tombol.map((e) => e.blokir), [true, true, false, false, false]);
      expect(t.tombol.first.label, 'Perbaiki: Info');
      expect(t.tombol[3].label, 'Perbaiki: Penempatan');
      expect(t.judulTahap, 'Siap memulai kelas');
    });

    test('butir kembar dihitung sekali, kode sama dengan pesan beda tetap dua', () {
      final t = terjemahkanKesiapan((
        tahap: 'mulaiKelas',
        blokir: const [],
        peringatan: [b('slotKosong', 'penempatan', 'A_pu'), b('slotKosong', 'penempatan', 'A_pu'), b('slotKosong', 'penempatan', 'B_pu')],
      ));
      expect(t.jumlahPerluPerhatian, 2);
      expect(t.untukLangkah('penempatan')!.butir.map((e) => e.pesan), ['A_pu', 'B_pu']);
    });

    test('langkah tidak dikenal dialihkan ke info agar tombol tetap bisa dibuka', () {
      final t = terjemahkanKesiapan((tahap: 'terbit', blokir: [b('x', 'langkahBaru')], peringatan: const []));
      expect(t.tombol.single.langkah, 'info');
      expect(t.untukLangkah('info')!.status, StatusLangkah.terblokir);
    });

    test('bagian: peran butir Pendaftaran dari akhiran kode server atau kode jenjang; langkah lain tanpa bagian', () {
      TombolPerbaiki t(String kode, [String langkah = 'pendaftaran']) => TombolPerbaiki(kode: kode, pesan: '', langkah: langkah, blokir: false);
      expect(t('waktuDaftarTentor').bagian, 'tentor');
      expect(t('panduanFasilitator').bagian, 'fasilitator');
      expect(t('kuotaPeserta').bagian, 'peserta');
      expect(t('jenjang_tentor').bagian, 'tentor');
      expect(t('jenjang_peserta').bagian, 'peserta');
      expect(t('pertanyaanRusak').bagian, isNull);
      expect(t('waktuDaftarTentor', 'jadwal').bagian, isNull);
      // Butir jenjang buatan portal juga membawa perannya.
      final j = tambahButirJenjang(terjemahkanKesiapan((tahap: 'terbit', blokir: const [], peringatan: const [])), ['fasilitator']);
      expect(j.tombol.single.bagian, 'fasilitator');
      expect(labelBagian('tentor'), 'Tentor');
      expect(labelBagian('lain'), 'lain');
      expect(labelLangkah('penempatan'), 'Penempatan');
      expect(labelLangkah('baru'), 'baru');
    });

    test('tahap tidak dikenal memakai namanya sendiri; ikon per status berbeda', () {
      final t = terjemahkanKesiapan((tahap: 'baru', blokir: const [], peringatan: const []));
      expect(t.judulTahap, 'baru');
      expect({ikonStatus(StatusLangkah.siap), ikonStatus(StatusLangkah.perhatian), ikonStatus(StatusLangkah.terblokir)}.length, 3);
      expect(t.langkah.first.ikon, ikonStatus(StatusLangkah.siap));
    });

    test('hasilKesiapanDariPeta membaca peta callable dan bertahan pada bentuk salah', () {
      final h = hasilKesiapanDariPeta({
        'tahap': 'bukaPendaftaran',
        'blokir': [
          {'kode': 'a', 'pesan': 'Pesan a', 'langkah': 'struktur'},
        ],
        'peringatan': [
          {'kode': 'b', 'pesan': 'Pesan b'},
          'rusak',
        ],
      });
      expect(h.tahap, 'bukaPendaftaran');
      expect(h.blokir.single, (kode: 'a', pesan: 'Pesan a', langkah: 'struktur'));
      expect(h.peringatan.single, (kode: 'b', pesan: 'Pesan b', langkah: 'info'));
      final kosong = hasilKesiapanDariPeta(null);
      expect(kosong.tahap, Kontrak.tahapKesiapanTerbit);
      expect(kosong.blokir, isEmpty);
      expect(hasilKesiapanDariPeta({'blokir': 'bukan daftar'}).blokir, isEmpty);
    });
  });
}
