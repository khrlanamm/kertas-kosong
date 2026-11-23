import 'package:flutter_test/flutter_test.dart';
import 'package:portal/data/bimbel/model_program.dart';

void main() {
  test('keMapStaf: kuota 0 (belum diatur) dikirim null, kuota sah dikirim apa adanya', () {
    expect(const AturanPeran().keMapStaf()['kuota'], isNull);
    expect(const AturanPeran(kuota: -3).keMapStaf()['kuota'], isNull);
    expect(const AturanPeran(kuota: 14).keMapStaf()['kuota'], 14);
  });
}
