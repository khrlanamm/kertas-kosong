import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/model_presensi.dart';
import 'package:portal/halaman/bimbel/fasilitator/logika_kode.dart';

import 'bantu_fasilitator.dart';

KodeAbsen _kode(int sekarangMs, {int bukaKe = 1, int periode = 60}) =>
    KodeAbsen.dariMap(jawabanKode(sekarangMs: sekarangMs, bukaKe: bukaKe, periode: periode, absenSampaiMs: sekarangMs + 7200000));

void main() {
  // Selaras jendela 60 detik: 01.10.00 UTC.
  final dasar = DateTime.utc(2027, 3, 1, 1, 10).millisecondsSinceEpoch;

  test('kelompokkanKode membagi 3-3', () {
    expect(kelompokkanKode('123456'), '123 456');
    expect(kelompokkanKode('007890'), '007 890');
    expect(kelompokkanKode('12'), '12');
  });

  group('tampilanKode', () {
    test('kode jendela sekarang dan hitung mundur dari jam server', () {
      final kode = _kode(dasar + 10000);
      final t = tampilanKode(kode, dasar + 10000)!;
      expect(t.jendela.kode, '123456');
      expect(t.sisaDetik, 50);
      expect(t.berikutnyaSiap, isTrue);
      expect(t.kodeTerkelompok, '123 456');
      expect(t.kemajuan, closeTo(10 / 60, 0.001));
    });

    test('berganti tepat pada batas periode', () {
      final kode = _kode(dasar);
      expect(tampilanKode(kode, dasar + 59999)!.jendela.kode, '123456');
      expect(tampilanKode(kode, dasar + 59999)!.sisaDetik, 1);
      expect(tampilanKode(kode, dasar + 60000)!.jendela.kode, '123457');
      expect(tampilanKode(kode, dasar + 60000)!.sisaDetik, 60);
    });

    test('daftar terlewati memberi null', () {
      final kode = _kode(dasar);
      expect(tampilanKode(kode, dasar + 6 * 60000 + 60000), isNull);
    });

    test('jendela terakhir tidak punya kode berikutnya yang siap', () {
      final kode = _kode(dasar);
      expect(tampilanKode(kode, dasar + 5 * 60000 + 1)!.berikutnyaSiap, isFalse);
    });

    test('periode lain dihormati', () {
      final kode = _kode(dasar, periode: 30);
      expect(tampilanKode(kode, dasar + 31000)!.sisaDetik, 29);
    });

    test('kode terakhir yang menitnya sudah lewat: tanpa pengganti sampai masa berlakunya habis', () {
      final kode = _kode(dasar);
      expect(tampilanKode(kode, dasar + 6 * 60000 - 1)!.tanpaPengganti, isFalse);
      expect(tampilanKode(kode, dasar + 6 * 60000)!.tanpaPengganti, isTrue);
      expect(tampilanKode(kode, dasar + 7 * 60000 - 1)!.tanpaPengganti, isTrue);
      expect(tampilanKode(kode, dasar + 5 * 60000)!.tanpaPengganti, isFalse, reason: 'baru mulai, hitung mundurnya masih berjalan');
    });
  });

  test('kodeBerlakuSampai: akhir jendela terakhir, atau batas absen bila lebih dulu', () {
    KodeAbsen kode(int absenSampaiMs) => KodeAbsen.dariMap(jawabanKode(sekarangMs: dasar, absenSampaiMs: absenSampaiMs));
    expect(kodeBerlakuSampai(kode(dasar + 7200000)).millisecondsSinceEpoch, dasar + 7 * 60000);
    expect(kodeBerlakuSampai(kode(dasar + 90000)).millisecondsSinceEpoch, dasar + 90000);
  });

  group('alasanAmbilKode', () {
    test('belum pernah diambil', () {
      expect(alasanAmbilKode(kode: null, diambilMs: null, sekarangMs: dasar, bukaKePertemuan: 1), AlasanAmbilKode.belumAda);
    });

    test('daftar segar tidak perlu diambil ulang', () {
      final kode = _kode(dasar);
      expect(alasanAmbilKode(kode: kode, diambilMs: dasar, sekarangMs: dasar + 30000, bukaKePertemuan: 1), isNull);
      expect(alasanAmbilKode(kode: kode, diambilMs: dasar, sekarangMs: dasar + 2 * 60000 + 59000, bukaKePertemuan: 1), isNull);
    });

    test('bukaKe pertemuan lebih besar berarti rahasia diputar', () {
      final kode = _kode(dasar, bukaKe: 1);
      expect(alasanAmbilKode(kode: kode, diambilMs: dasar, sekarangMs: dasar + 1000, bukaKePertemuan: 2), AlasanAmbilKode.bukaKeBeda);
    });

    test('daftar yang lebih baru daripada stream pertemuan tidak memicu ambil ulang', () {
      final kode = _kode(dasar, bukaKe: 3);
      expect(alasanAmbilKode(kode: kode, diambilMs: dasar, sekarangMs: dasar + 1000, bukaKePertemuan: 2), isNull);
    });

    test('hampir habis: dua jendela terakhir', () {
      final kode = _kode(dasar);
      expect(alasanAmbilKode(kode: kode, diambilMs: dasar, sekarangMs: dasar + 4 * 60000 + 1000, bukaKePertemuan: 1, usiaMaks: const Duration(hours: 1)), AlasanAmbilKode.hampirHabis);
      expect(alasanAmbilKode(kode: kode, diambilMs: dasar, sekarangMs: dasar + 3 * 60000 + 1000, bukaKePertemuan: 1, usiaMaks: const Duration(hours: 1)), isNull);
    });

    test('jendela sekarang tidak ada di daftar', () {
      final kode = _kode(dasar);
      expect(alasanAmbilKode(kode: kode, diambilMs: dasar, sekarangMs: dasar + 20 * 60000, bukaKePertemuan: 1), AlasanAmbilKode.hampirHabis);
    });

    test('usang setelah tiga menit', () {
      final kode = _kode(dasar);
      expect(alasanAmbilKode(kode: kode, diambilMs: dasar, sekarangMs: dasar + 3 * 60000, bukaKePertemuan: 1), AlasanAmbilKode.usang);
    });
  });
}
