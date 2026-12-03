import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/siap.dart';

void main() {
  final terkirim = <String>[];
  late void Function(String) asli;

  setUp(() {
    asli = kirimEventLayarMuat;
    terkirim.clear();
    kirimEventLayarMuat = terkirim.add;
    aturUlangPortalSiap();
  });

  tearDown(() {
    kirimEventLayarMuat = asli;
    aturUlangPortalSiap();
  });

  test('portal-siap hanya dikirim sekali walau dipanggil berulang', () {
    beriTahuPortalSiap();
    beriTahuPortalSiap();
    beriTahuPortalSiap();

    expect(terkirim, ['portal-siap']);
  });

  test('muat-gagal dikirim ke layar muat', () {
    beriTahuPortalGagal();

    expect(terkirim, ['muat-gagal']);
  });

  test('di luar peramban pengirim bawaan tidak melempar galat', () {
    kirimEventLayarMuat = asli;

    expect(beriTahuPortalSiap, returnsNormally);
    expect(beriTahuPortalGagal, returnsNormally);
  });
}
