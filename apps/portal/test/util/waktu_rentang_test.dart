import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:portal/util/waktu.dart';

// Rentang waktu ditulis dengan satu "WIB" di akhir, dan tanggal akhir hanya bila harinya berbeda menurut WIB.

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  final mulai = DateTime.utc(2027, 3, 1, 1); // Senin, 1 Maret 2027, 08.00 WIB
  final selesai = DateTime.utc(2027, 3, 1, 3);

  test('hari yang sama: tanggal sekali dan satu WIB', () {
    expect(formatRentang(mulai, selesai), 'Senin, 1 Maret 2027, 08.00 sampai 10.00\u00a0WIB');
    expect(formatRentangTanggal(mulai, selesai), '1 Maret 2027, 08.00 sampai 10.00\u00a0WIB');
    expect(formatRentangSingkat(mulai, selesai), '1 Mar 2027, 08.00 sampai 10.00\u00a0WIB');
  });

  test('beda hari: tanggal akhir ikut ditulis', () {
    expect(formatRentangSingkat(mulai, DateTime.utc(2027, 3, 14, 16, 59)), '1 Mar 2027, 08.00 sampai 14 Mar 2027, 23.59\u00a0WIB');
  });

  test('waktuCsv: tanggal dan jam WIB yang dibaca Excel sebagai tanggal, dan urut abjadnya sama dengan urut waktu', () {
    expect(waktuCsv(DateTime.utc(2026, 12, 31, 23, 30)), '2027-01-01 06:30');
    expect(waktuCsv(mulai), '2027-03-01 08:00');
    final urut = [mulai, DateTime.utc(2026, 12, 31, 23, 30), selesai, DateTime.utc(2027, 10, 2, 5)]..sort();
    expect([for (final w in urut) waktuCsv(w)], [for (final w in urut) waktuCsv(w)]..sort());
  });

  test('batas hari mengikuti WIB, bukan UTC', () {
    // 23.00 WIB 31 Desember sampai 01.00\u00a0WIB 1 Januari: di UTC masih hari yang sama.
    expect(
      formatRentangTanggal(DateTime.utc(2026, 12, 31, 16), DateTime.utc(2026, 12, 31, 18)),
      '31 Desember 2026, 23.00 sampai 1 Januari 2027, 01.00\u00a0WIB',
    );
    // 06.00 sampai 08.00\u00a0WIB: melewati tengah malam UTC, tetapi satu hari di WIB.
    expect(formatRentangTanggal(DateTime.utc(2026, 12, 31, 23), DateTime.utc(2027, 1, 1, 1)), '1 Januari 2027, 06.00 sampai 08.00\u00a0WIB');
  });
}
