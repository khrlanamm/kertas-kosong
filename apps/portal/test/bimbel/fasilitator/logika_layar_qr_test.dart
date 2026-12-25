import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/kontrak.dart';
import 'package:portal/halaman/bimbel/fasilitator/daftar_hadir.dart' show alasanKehadiranTertahan;
import 'package:portal/halaman/bimbel/fasilitator/dialog_tambah_hadir.dart' show kueriNamaSingkat;
import 'package:portal/halaman/bimbel/fasilitator/halaman_qr_absen.dart' show alasanTertahan;

import '../bantu/fixture_bimbel.dart' show programContoh;
import 'bantu_fasilitator.dart';

// Fungsi murni layar QR absen: mengapa membuka absen atau mengubah kehadiran sedang tertahan bagi fasilitator, tepat di kedua ujung
// jendelanya (kontrak 8.6; kedua ujung termasuk), dan nama singkat untuk pencarian kedua di Tambah hadir manual.

const Duration _detik = Duration(seconds: 1);

void main() {
  setUpAll(siapkanLokal);

  final p = buatPertemuan();
  final bukaAwal = mulaiUji.subtract(const Duration(minutes: Kontrak.batasBukaAbsenSebelumMenit));
  final bukaAkhir = selesaiUji.add(const Duration(minutes: Kontrak.batasBukaAbsenSesudahMenit));
  final manualAkhir = selesaiUji.add(Duration(days: programContoh().poin.abstrakHari));

  group('alasanTertahan', () {
    String? alasan(DateTime sekarang, {bool admin = false}) => alasanTertahan(programContoh(), p, sekarang, admin: admin);

    test('boleh dari 60 menit sebelum mulai sampai 180 menit sesudah selesai', () {
      expect(alasan(bukaAwal.subtract(_detik)), 'Absen bisa dibuka mulai 1 Mar 2027, 07.00 WIB.');
      expect(alasan(bukaAwal), isNull);
      expect(alasan(bukaAkhir), isNull);
      expect(alasan(bukaAkhir.add(_detik)), contains('"Tambah hadir manual" sampai 15 Mar 2027, 10.00 WIB.'));
    });

    test('hadir manual disebut sampai batasnya, sesudah itu panitia', () {
      expect(alasan(manualAkhir), contains('masih bisa kamu tambahkan'));
      expect(alasan(manualAkhir.add(_detik)), endsWith('Hubungi panitia bila ada yang perlu dibetulkan.'));
    });

    test('admin tidak dibatasi, dan pertemuan tanpa jadwal tidak diberi alasan', () {
      for (final t in [bukaAwal.subtract(_detik), bukaAkhir.add(_detik), manualAkhir.add(_detik)]) {
        expect(alasan(t, admin: true), isNull, reason: '$t');
        expect(alasanTertahan(programContoh(), buatPertemuan(jadwal: false), t, admin: false), isNull, reason: '$t');
      }
    });
  });

  group('alasanKehadiranTertahan', () {
    String? alasan(DateTime sekarang, {bool admin = false}) => alasanKehadiranTertahan(programContoh(), p, sekarang, admin: admin);

    test('boleh dari mulai sampai abstrakHari hari sesudah selesai', () {
      expect(alasan(mulaiUji.subtract(_detik)), 'Hadir manual, bonus, dan hapus hadir bisa dipakai mulai 1 Mar 2027, 08.00 WIB.');
      expect(alasan(mulaiUji), isNull);
      expect(alasan(manualAkhir), isNull);
      expect(alasan(manualAkhir.add(_detik)), startsWith('Batas waktu mengubah kehadiran pertemuan ini sudah lewat.'));
    });

    test('admin tidak dibatasi, dan pertemuan tanpa jadwal tidak diberi alasan', () {
      for (final t in [mulaiUji.subtract(_detik), manualAkhir.add(_detik)]) {
        expect(alasan(t, admin: true), isNull, reason: '$t');
        expect(alasanKehadiranTertahan(programContoh(), buatPertemuan(jadwal: false), t, admin: false), isNull, reason: '$t');
      }
    });
  });

  test('kueriNamaSingkat: nama depan dan huruf pertama nama kedua, null bila sudah sesingkat itu', () {
    for (final (kueri, harapan) in [
      ('Siti Aminah', 'Siti A'),
      ('Siti Aminah Putri', 'Siti A'),
      ('  Siti   Aminah ', 'Siti A'),
      ('siti aminah', 'siti a'),
      ('M. Rizky Pratama', 'M. R'),
      ('Siti Éka', 'Siti É'),
      // Titik di akhir hanya cocok bila nama tampilnya memang singkat.
      ('Siti A.', 'Siti A'),
      ('Siti', null),
      ('Siti A', null),
      ('siti  a', null),
      ('', null),
      ('   ', null),
    ]) {
      expect(kueriNamaSingkat(kueri), harapan, reason: '"$kueri"');
    }
  });
}
