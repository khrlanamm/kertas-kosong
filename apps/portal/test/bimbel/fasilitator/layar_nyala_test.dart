import 'package:flutter_test/flutter_test.dart';
import 'package:portal/util/bimbel/layar_nyala.dart';

void main() {
  test('di luar browser wake lock tidak berbuat apa-apa dan tidak melempar', () async {
    final layar = buatLayarNyala();
    expect(await layar.nyalakan(), isFalse);
    expect(await layar.nyalakan(), isFalse);
    await layar.matikan();
    await layar.matikan();
  });
}
