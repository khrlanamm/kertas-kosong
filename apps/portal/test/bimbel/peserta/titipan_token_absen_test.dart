import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/bimbel/titipan_token_absen.dart';

void main() {
  group('TitipanTokenAbsen', () {
    test('token yang dititip diambil sekali saja', () {
      final t = TitipanTokenAbsen()..titip(programId: 'prog-1', pertemuanId: 'A_pu_1', token: 'AbCdEfGh12345678');
      expect(t.ambil('prog-1', 'A_pu_1'), 'AbCdEfGh12345678');
      expect(t.ambil('prog-1', 'A_pu_1'), isNull, reason: 'sekali pakai: kiriman ulang tidak boleh memakai token lama');
    });

    test('titipan milik pertemuan atau program lain tidak diambil dan tetap tersimpan', () {
      final t = TitipanTokenAbsen()..titip(programId: 'prog-1', pertemuanId: 'A_pu_1', token: 'AbCdEfGh12345678');
      expect(t.ambil('prog-2', 'A_pu_1'), isNull);
      expect(t.ambil('prog-1', 'B_pu_1'), isNull);
      expect(t.ambil(null, null), isNull);
      expect(t.ambil('prog-1', 'A_pu_1'), 'AbCdEfGh12345678');
    });

    test('titipan baru menimpa yang lama dan bersihkan membuangnya', () {
      final t = TitipanTokenAbsen()
        ..titip(programId: 'prog-1', pertemuanId: 'A_pu_1', token: 'AAAAAAAAAAAAAAAA')
        ..titip(programId: 'prog-1', pertemuanId: 'A_pu_1', token: 'BBBBBBBBBBBBBBBB');
      expect(t.ambil('prog-1', 'A_pu_1'), 'BBBBBBBBBBBBBBBB');
      t
        ..titip(programId: 'prog-1', pertemuanId: 'A_pu_1', token: 'CCCCCCCCCCCCCCCC')
        ..bersihkan();
      expect(t.ambil('prog-1', 'A_pu_1'), isNull);
    });

    test('titipan seminar (tanpa pertemuan) hanya cocok dengan pertemuan null', () {
      final t = TitipanTokenAbsen()..titip(programId: 'seminar-1', token: 'AbCdEfGh12345678');
      expect(t.ambil('seminar-1', 'A_pu_1'), isNull, reason: 'titipan seminar tidak boleh terkirim ke pertemuan bimbel');
      expect(t.ambil('prog-1', null), isNull);
      expect(t.ambil('seminar-1', null), 'AbCdEfGh12345678');
      expect(t.ambil('seminar-1', null), isNull);

      t.titip(programId: 'seminar-1', pertemuanId: 'A_pu_1', token: 'AbCdEfGh12345678');
      expect(t.ambil('seminar-1', null), isNull, reason: 'titipan bimbel tidak boleh terkirim ke absen seminar');
    });

    test('tanda setelahDaftar ikut terbawa dan bawaannya false', () {
      final t = TitipanTokenAbsen()..titip(programId: 'seminar-1', token: 'AbCdEfGh12345678', setelahDaftar: true);
      expect(t.ambilLengkap('seminar-1', null), (token: 'AbCdEfGh12345678', setelahDaftar: true));
      expect(t.ambilLengkap('seminar-1', null), isNull, reason: 'sekali pakai');
      t.titip(programId: 'seminar-1', token: 'AbCdEfGh12345678');
      expect(t.ambilLengkap('seminar-1', null)?.setelahDaftar, isFalse);
    });

    test('tanpa titipan tidak ada yang diambil', () {
      expect(TitipanTokenAbsen().ambil('prog-1', 'A_pu_1'), isNull);
    });
  });
}
